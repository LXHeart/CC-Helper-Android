package com.cchelper.app

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import javax.net.ssl.HttpsURLConnection

internal object LocalNative {
    val ready = try {
        System.loadLibrary("cc_local")
        true
    } catch (_: LinkageError) { false }

    var receiver: ((ByteArray) -> Unit)? = null
    @androidx.annotation.Keep fun piece(bytes: ByteArray) { receiver?.invoke(bytes) }
    external fun chat(path: String, projector: String, prompt: ByteArray, images: Array<ByteArray>, id: Long): ByteArray?
    external fun cancel(id: Long)
    external fun release()
    external fun workers(count: Int)
    external fun embed(path: String, ids: IntArray): FloatArray?
    external fun plan(path: String, prompt: ByteArray, grammar: String, id: Long): String?
}

private data class Artifact(val name: String, val bytes: Long, val sha: String, val source: String)
private const val BGE = "lyf219/bge-small-zh-v1.5-onnx/resolve/master/"
private val bundles = mapOf(
    "bge" to listOf(
        Artifact("bge.onnx", 94835369, "e256a606233996478f0eb6c99c9814e3797043d4a5563b4646b10929546196e5",
            BGE + "bge-small-zh-v1.5.onnx"),
        Artifact("vocab.txt", 109540, "45bbac6b341c319adc98a532532882e91a9cefc0329aa57bac9ae761c27b291c",
            BGE + "vocab.txt")
    ),
    "vl" to listOf(
        Artifact("model.gguf", 1107409952, "089d75c52f4b7ffc56ba998ffc50aae89fcafc755f9e7208aacca281dca6c2ae",
            "Qwen/Qwen3-VL-2B-Instruct-GGUF/resolve/master/Qwen3VL-2B-Instruct-Q4_K_M.gguf"),
        Artifact("mmproj.gguf", 445053216, "f9a68fabba69c3b81e153367b2c7521030b0fa8bb0de400c9599c8e6725f9c82",
            "Qwen/Qwen3-VL-2B-Instruct-GGUF/resolve/master/mmproj-Qwen3VL-2B-Instruct-Q8_0.gguf")
    ),
    "asr" to listOf(
        Artifact("conv_frontend.onnx", 44148281, "d22dc4423e0940e49884e903d2ea2f7e5567c14fc1aed97e4e26d6b8f208ef9e",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/model_0.6B/conv_frontend.onnx"),
        Artifact("decoder.int8.onnx", 755914231, "4f6885be5959ae26af3089d38ee7972c5fafbeeb1cf8d5e76eab6d8b61ca5771",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/model_0.6B/decoder.int8.onnx"),
        Artifact("encoder.int8.onnx", 182491662, "60748d3e6744a57c9c91e1b17424a6c2990567e8adceb0783940c03ed98fa9d9",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/model_0.6B/encoder.int8.onnx"),
        Artifact("chat_template.json", 1161, "75a8cfca24f00de72d796fbfed6858fc9614ef3dabd8696684cc3bc03a9c58ff",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/tokenizer/chat_template.json"),
        Artifact("config.json", 6193, "76d3ae4601ce939830b2517f4a6cadb86cc51316c3900af6b020b051c21a478c",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/tokenizer/config.json"),
        Artifact("merges.txt", 1671853, "8831e4f1a044471340f7c0a83d7bd71306a5b867e95fd870f74d0c5308a904d5",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/tokenizer/merges.txt"),
        Artifact("preprocessor_config.json", 330, "45e120a4eda2c20c5d7f2ea9354e63536bf35e27aa573fb7cdf78017b378770d",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/tokenizer/preprocessor_config.json"),
        Artifact("tokenizer_config.json", 12487, "4942d005604266809309cabc9f4e9cb89ce855d59b14681fdc0e1cc62ea26c4c",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/tokenizer/tokenizer_config.json"),
        Artifact("vocab.json", 2776833, "ca10d7e9fb3ed18575dd1e277a2579c16d108e32f27439684afa0e10b1440910",
            "zengshuishui/Qwen3-ASR-onnx/resolve/master/tokenizer/vocab.json")
    )
)

private class ModelFailure(val code: String): Exception()

/** Only pinned data files can enter the private directory. No user text in downloads or errors. */
internal class LocalModels(private val context: Context, messenger: BinaryMessenger) {
    companion object {
        private val worker = Executors.newSingleThreadExecutor()
        private val generation = AtomicLong()
        private val main = Handler(Looper.getMainLooper())
        @Volatile private var loaded = false
    }

    private val channel = MethodChannel(messenger, "cc/local_models")
    private val root = File(context.noBackupFilesDir, "local-v1")
    // Worker only. A new process, replacement or change of model file forces revalidation.
    private val verified = mutableMapOf<Artifact, Long>()
    // Synthetic benchmark builds only. Never alter the download catalog or user preferences.
    private var benchmark: Map<String, Artifact> = emptyMap()
    private var benchmarkThreads: Int? = null
    private val idle = Runnable { cancel() }
    private var closed = false

    init { channel.setMethodCallHandler(::handle) }

    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        cancel()
    }

    fun cancel(release: Boolean = true) {
        main.removeCallbacks(idle)
        val id = generation.incrementAndGet()
        if (loaded) {
            LocalNative.cancel(id)
            if (release) worker.execute { LocalNative.release() }
            else main.postDelayed(idle, 30000)
        }
    }

    private fun checkActive(id: Long) {
        if (id != generation.get()) throw ModelFailure("cancelled")
        if (Build.VERSION.SDK_INT >= 29 &&
            context.getSystemService(PowerManager::class.java).currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE)
            throw ModelFailure("hot")
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "cancel" || call.method == "release") {
            cancel(release = call.method == "release")
            result.success(null)
            return
        }
        main.removeCallbacks(idle)
        val id = generation.get()
        worker.execute {
            try {
                if (!LocalNative.ready) throw ModelFailure("abi")
                loaded = true
                if (id != generation.get()) throw ModelFailure("cancelled")
                LocalNative.cancel(id)
                val answer = run(call, id)
                main.post {
                    if (!closed) {
                        if (id != generation.get()) result.error("cancelled", null, null)
                        else result.success(answer)
                        if (id == generation.get()) {
                            main.removeCallbacks(idle)
                            main.postDelayed(idle, 30000)
                        }
                    }
                }
            } catch (e: Throwable) {
                val stale = id != generation.get()
                if (loaded && !stale) LocalNative.release()
                val code = if (stale) "cancelled" else (e as? ModelFailure)?.code
                    ?: if (call.method == "install") "download" else "runtime"
                main.post { if (!closed) result.error(code, null, null) }
            }
        }
    }

    private fun run(call: MethodCall, id: Long): Any? {
        root.mkdirs()
        if (call.method == "benchmark") {
            require(context.packageName == "com.cchelper.app.localbench")
            val threads = requireNotNull(call.argument<Int>("threads"))
            require(threads in listOf(1, 2, 4))
            checkActive(id)
            val artifact = when(call.argument<String>("variant")) {
                "int8" -> "bge" to Artifact("int8.onnx", 23994678,
                    "2c95684623dacdbee15b99fc7e0c04c28758623eb998f621af69325410b4228c", "")
                "default" -> null
                else -> throw ModelFailure("unsupported")
            }
            LocalNative.release()
            benchmarkThreads = threads
            benchmark = if (artifact == null) emptyMap() else mapOf(artifact)
            return null
        }
        if (call.method == "storage") {
            val info = mutableMapOf("free" to root.usableSpace)
            for ((key, files) in bundles) {
                info[key] = files.sumOf { it.bytes }
                info["partial_$key"] = files.sumOf {
                    File(File(root, "$key.tmp"), it.name).length().coerceAtMost(it.bytes)
                }
            }
            info["used"] = root.walkTopDown().filter { it.isFile }.sumOf { it.length() }
            return info
        }
        if (call.method == "status") {
            return bundles.mapValues { (key, files) ->
                files.all { File(File(root, key), it.name).length() == it.bytes }
            } + mapOf("legacy" to listOf("qwen", "qwen.tmp").any { File(root, it).exists() })
        }
        val key = requireNotNull(call.argument<String>("key"))
        if (key == "legacy" && call.method == "delete") {
            for (name in listOf("qwen", "qwen.tmp")) {
                if (!File(root, name).deleteRecursively()) throw ModelFailure("delete")
            }
            return null
        }
        val defaults = bundles.getValue(key)
        val files = benchmark[key]?.let { listOf(it) + defaults.drop(1) } ?: defaults
        require(benchmark.isEmpty() || call.method in listOf("vocab","embed","plan"))
        val dir = File(root, key)
        val path = File(dir, files.first().name).absolutePath
        if (call.method == "discard") {
            if (!File(root, "$key.tmp").deleteRecursively()) throw ModelFailure("delete")
            return null
        }
        if (call.method == "delete") {
            LocalNative.release()
            files.forEach { verified.remove(it) }
            if (!dir.deleteRecursively() || !File(root, "$key.tmp").deleteRecursively()) throw ModelFailure("delete")
            return null
        }
        checkActive(id)
        if (call.method == "install") {
            if (dir.exists()) {
                if (files.all { File(dir, it.name).length() == it.bytes }) throw ModelFailure("exists")
                LocalNative.release()
                if (!dir.deleteRecursively()) throw ModelFailure("delete")
            }
            files.forEach { verified.remove(it) }
            val stage = File(root, "$key.tmp")
            stage.mkdirs()
            val total = files.sumOf { it.bytes }
            fun received() = files.sumOf { File(stage, it.name).length() }
            if (root.usableSpace < total - received() + 64L * 1024 * 1024) throw ModelFailure("space")
            LocalNative.release()
            try {
                for (file in files) download(file, stage, id) {
                    val progress = received().toDouble() / total
                    main.post { if (!closed && id == generation.get()) channel.invokeMethod("progress", progress) }
                }
                val test = File(stage, files.first().name).absolutePath
                checkActive(id)
                if (key == "bge") {
                    check(LocalNative.embed(test, intArrayOf(101, 2769, 102))?.size == 512)
                    check(File(stage, "vocab.txt").readLines()[101] == "[CLS]")
                } else if (key == "vl") {
                    check(LocalNative.plan(test, "test".toByteArray(), "root ::= \"ok\"", id) == "ok")
                }
                checkActive(id)
                check(stage.renameTo(dir))
                for (file in files) verified[file] = File(dir, file.name).lastModified()
            } finally {
                LocalNative.release()
            }
            return null
        }
        if (!files.all { File(dir, it.name).length() == it.bytes }) throw ModelFailure("missing")
        for (file in files) {
            val current = File(dir, file.name)
            val modified = current.lastModified()
            if (verified[file] == modified) continue
            LocalNative.release()
            val digest = MessageDigest.getInstance("SHA-256")
            current.inputStream().use { input ->
                val buffer = ByteArray(256 * 1024)
                while (true) {
                    checkActive(id)
                    val count = input.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            if (digest.hex() != file.sha || modified != current.lastModified())
                throw ModelFailure("integrity")
            verified[file] = modified
        }
        checkActive(id)
        if (call.method in listOf("embed", "plan", "chat")) {
            LocalNative.workers(benchmarkThreads ?: workerCount(call.method))
        }
        return when (call.method) {
            "vocab" -> { require(key == "bge"); File(dir, "vocab.txt").readLines() }
            "embed" -> {
                require(key == "bge")
                val ids = requireNotNull(call.argument<IntArray>("ids"))
                require(ids.size in 2..512 && ids.all { it in 0..21127 })
                LocalNative.embed(path, ids) ?: throw ModelFailure("runtime")
            }
            "asr" -> {
                require(key == "asr")
                LocalNative.release()
                dir.absolutePath
            }
            "chat" -> {
                require(key == "vl")
                val prompt = requireNotNull(call.argument<String>("prompt")).toByteArray()
                val images = requireNotNull(call.argument<List<ByteArray>>("images"))
                val request = requireNotNull(call.argument<Int>("request"))
                require(prompt.size <= 32768 && images.size <= 6 && images.sumOf { it.size.toLong() } <= 8388608)
                LocalNative.receiver = { chunk ->
                    main.post {
                        if (!closed && id == generation.get()) channel.invokeMethod("piece", listOf(request, chunk))
                    }
                }
                try {
                    LocalNative.chat(path, File(dir, "mmproj.gguf").absolutePath,
                        prompt, images.toTypedArray(), id) ?: throw ModelFailure("runtime")
                } finally { LocalNative.receiver = null }
            }
            "plan" -> {
                require(key == "vl")
                val prompt = requireNotNull(call.argument<String>("prompt")).toByteArray()
                val grammar = requireNotNull(call.argument<String>("grammar"))
                require(prompt.size < 4096 && grammar.matches(Regex("root ::= [a-z. \"|_]+")))
                LocalNative.plan(path, prompt, grammar, id) ?: throw ModelFailure("runtime")
            }
            else -> throw ModelFailure("unknown")
        }
    }

    // Keep unmeasured devices on the original two-thread configuration.
    private fun workerCount(method: String): Int {
        val power = context.getSystemService(PowerManager::class.java)
        if (power.isPowerSaveMode || (Build.VERSION.SDK_INT >= 29 &&
                power.currentThermalStatus >= PowerManager.THERMAL_STATUS_MODERATE)) return 1
        return if (method in listOf("plan","chat") && Build.MODEL == "M2007J1SC" && Build.DEVICE == "cas" &&
                Build.VERSION.SDK_INT >= 29 && power.currentThermalStatus == PowerManager.THERMAL_STATUS_NONE) 4
            else 2
    }

    private fun MessageDigest.hex() = digest().joinToString("") { "%02x".format(it) }

    private fun download(file: Artifact, stage: File, id: Long, progress: () -> Unit) {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        fun wifi() {
            checkActive(id)
            if (connectivity.getNetworkCapabilities(connectivity.activeNetwork)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) != true) throw ModelFailure("wifi")
        }
        wifi()
        val digest = MessageDigest.getInstance("SHA-256")
        val part = File(stage, file.name)
        if (part.length() > file.bytes) check(part.delete())
        var total = part.length()
        progress()
        if (total < file.bytes) {
            val network = connectivity.activeNetwork ?: throw ModelFailure("wifi")
            if (connectivity.getNetworkCapabilities(network)
                    ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) != true) throw ModelFailure("wifi")
            val conn = network.openConnection(URL("https://modelscope.cn/models/" + file.source)) as HttpsURLConnection
            conn.connectTimeout = 15000
            conn.readTimeout = 20000
            conn.useCaches = false
            conn.setRequestProperty("Accept-Encoding", "identity")
            if (total > 0) conn.setRequestProperty("Range", "bytes=$total-")
            try {
                val code = conn.responseCode
                check(conn.url.protocol == "https")
                if (code == 200) total = 0
                else check(code == 206 && conn.getHeaderField("Content-Range") ==
                    "bytes $total-${file.bytes - 1}/${file.bytes}")
                conn.inputStream.buffered().use { input ->
                    FileOutputStream(part, total > 0).use { output ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            checkActive(id)
                            val n = input.read(buffer)
                            if (n < 0) break
                            total += n
                            if (total > file.bytes) throw ModelFailure("integrity")
                            output.write(buffer, 0, n)
                            if (total / 1048576 != (total-n) / 1048576) { wifi(); progress() }
                        }
                        output.fd.sync()
                    }
                }
            } finally { conn.disconnect() }
        }
        if (total < file.bytes) throw ModelFailure("download")
        part.inputStream().use { input ->
            val buffer = ByteArray(256 * 1024)
            while (true) {
                checkActive(id)
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        if (digest.hex() != file.sha) {
            part.delete()
            throw ModelFailure("integrity")
        }
        progress()
    }
}
