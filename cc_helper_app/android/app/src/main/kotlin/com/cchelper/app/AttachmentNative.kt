package com.cchelper.app

import android.app.Activity
import android.app.Application
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import android.util.Xml
import androidx.core.content.FileProvider
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserException
import java.io.DataInputStream
import java.io.File
import java.io.FilterInputStream
import java.io.IOException
import java.io.InputStream
import java.lang.ref.WeakReference
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import java.util.zip.ZipException
import java.util.zip.ZipInputStream

/**
 * 拍照与单文件附件的原生通道（契约：第二层 · 拍照与单文件附件 · 用户 2026-12-04 选定方案 A）。
 *
 * 【通道】`cc_helper/attachment`（Dart 侧由后续任务的 `lib/chat/attachment_channel.dart` 对接同名同方法）
 *   · `takePhoto`（无参）→ 系统相机拍一张；`pickFile`（无参）→ 系统文件选择器选一个。
 *   · 成功返回 Map；**用户取消返回 `null`（不是错误）**。
 *   · 同一时刻只允许一个在途调用：在途时再次调用立即回 error，code = `busy`。
 *   · 请求码 `0x5AF2` / `0x5AF3`，与 MainActivity 的 `REQUEST_CREATE_DOCUMENT`（`0x5AF1`）错开。
 *
 * 【返回字段】
 *   · 通用：`kind`（image / pdf / text / docx）、`name`（显示名）、`bytes`（源文件大小）。
 *   · image：`path`、`width`、`height`；pdf：`pages`（每项含 `path`、`width`、`height`）与 `totalPages`；
 *     text / docx：`path`（提取出的 UTF-8 文本文件）。
 *   · 所有 `path` 都在 `cacheDir/attachments/` 下，文件名由本文件生成（时间戳加序号），不拼入外部文件名。
 *
 * 【错误码】（`FlutterError` 的 code，message 为一句中文）
 *   · `busy`、`no_camera`、`unsupported_type`、`too_large`、`decode_failed`、
 *     `pdf_encrypted`、`pdf_damaged`、`io_failed`。
 *
 * 【纪律】
 *   · 零新增依赖：FileProvider 来自 androidx.core，ExifInterface 来自 androidx.exifinterface，
 *     均由 Flutter embedding 传递提供；PDF 用系统 `PdfRenderer`；docx 用 `ZipInputStream`。
 *   · `onActivityResult` 只做轻量分发，查询 / 复制 / 解码 / 渲染全部在单线程后台执行器上跑，
 *     结果经 `activity.runOnUiThread` 回主线程后才回调；每个在途调用只回调一次，回调前先清在途状态。
 *   · 页面被系统回收：在途期间登记 Activity 生命周期监听，Activity 销毁即清在途状态（不让重建后的
 *     新实例一直 busy），后台任务在检查点发现状态已清就自行清掉中间文件与产物。
 *   · 不声明 CAMERA 权限（`ACTION_IMAGE_CAPTURE` 自带授权，写的是本应用缓存目录里的文件）。
 */
object AttachmentNative {

    const val CHANNEL = "cc_helper/attachment"
    const val METHOD_TAKE_PHOTO = "takePhoto"
    const val METHOD_PICK_FILE = "pickFile"

    private const val TAG = "AttachmentNative"

    /** 清单里 FileProvider 的 authorities（见 AndroidManifest.xml 的 provider 节点）。 */
    private const val FILE_PROVIDER_AUTHORITY = "com.cchelper.app.fileprovider"

    /** 附件工作目录（cacheDir 下；res/xml/attach_paths.xml 只暴露这一个目录）。 */
    private const val ATTACHMENT_DIR = "attachments"

    /** 中间文件前缀（相机输出 / 选中文件的落地副本），后接进程号：别的进程留下的孤儿文件可据此清理。 */
    private const val INCOMING_PREFIX = "incoming-"

    /** 请求码：避开 `REQUEST_CREATE_DOCUMENT`（0x5AF1）与插件请求码区间（Flutter 插件从 0 递增）。 */
    private const val REQUEST_TAKE_PHOTO = 0x5AF2
    private const val REQUEST_PICK_FILE = 0x5AF3

    /** 源文件上限 20MB（在把内容读进内存之前生效）。 */
    private const val MAX_SOURCE_BYTES = 20L * 1024 * 1024

    /** 图片输出长边上限。 */
    private const val IMAGE_LONG_EDGE = 1568

    /** PDF 每页输出长边上限与页数上限。 */
    private const val PDF_PAGE_LONG_EDGE = 1280
    private const val MAX_PDF_PAGES = 8

    /** PDF 小页面最多放大的倍数（放到长边 1280 为止，保证文字可读）。 */
    private const val PDF_PAGE_MAX_UPSCALE = 2.0

    private const val JPEG_QUALITY = 85

    private const val COPY_BUFFER_BYTES = 64 * 1024

    /** docx 里 word/document.xml 解压出的内容上限；其余条目只跳过，但解压总量同样设上限（防压缩炸弹）。 */
    private const val DOCX_PART = "word/document.xml"
    private const val MAX_DOCX_SKIP_BYTES = 256L * 1024 * 1024

    /** 文本里除制表 / 换行 / 回车 / 换页外的控制字符占比超过它即视为二进制；出现 NUL 直接视为二进制。 */
    private const val BINARY_CONTROL_RATIO = 0.10

    private const val MAX_NAME_LENGTH = 200

    /** 个别相机先回结果、后落盘：短暂等输出文件非空。 */
    private const val CONTENT_WAIT_MS = 2_000L

    private const val KIND_IMAGE = "image"
    private const val KIND_PDF = "pdf"
    private const val KIND_TEXT = "text"
    private const val KIND_DOCX = "docx"

    private const val ERROR_BUSY = "busy"
    private const val ERROR_NO_CAMERA = "no_camera"
    private const val ERROR_UNSUPPORTED_TYPE = "unsupported_type"
    private const val ERROR_TOO_LARGE = "too_large"
    private const val ERROR_DECODE_FAILED = "decode_failed"
    private const val ERROR_PDF_ENCRYPTED = "pdf_encrypted"
    private const val ERROR_PDF_DAMAGED = "pdf_damaged"
    private const val ERROR_IO_FAILED = "io_failed"

    private const val DOCX_MIME = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    private const val DOCX_MIME_PREFIX = "application/vnd.openxmlformats-officedocument.wordprocessingml."

    private val IMAGE_EXTENSIONS = setOf("jpg", "jpeg", "png", "webp", "heic", "heif", "gif", "bmp")
    private val TEXT_EXTENSIONS = setOf("txt", "md", "csv", "json")
    private val ARCHIVE_EXTENSIONS =
        setOf("zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst", "cab", "jar", "apk")

    /** 文件选择器的 MIME 过滤集合：图片、application/pdf、文本（text 通配）、application/json、docx。 */
    private val PICKABLE_MIME_TYPES =
        arrayOf("image/*", "application/pdf", "text/*", "application/json", DOCX_MIME)

    private val WORD_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    private val WORD_NS_STRICT = "http://purl.oclc.org/ooxml/wordprocessingml/main"

    /** 后台重活（查询 / 复制 / 解码 / 渲染）串行跑在这一个线程上。 */
    private val EXECUTOR = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "cc-helper-attachment")
    }

    private val MAIN_HANDLER = Handler(Looper.getMainLooper())

    private val PHOTO_NAME_FORMAT = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US)

    /** 输出文件名的序号：与时间戳一起构成文件名。 */
    private val SEQUENCE = AtomicLong(0L)

    /** 在途调用（同一时刻最多一个）。只在主线程写，后台线程只读（用于检查自己是否已被结掉）。 */
    @Volatile
    private var inFlight: Pending? = null

    /** 最近一次 attach 时的应用级 Context（只在收到无人接收的拍照结果时用来清孤儿文件）。 */
    @Volatile
    private var attachedContext: Context? = null

    /** 只盯一件事：发起调用的 Activity 被销毁。在途期间登记，结掉即注销，本身不持有 Activity。 */
    private val LIFECYCLE = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
        }

        override fun onActivityStarted(activity: Activity) {
        }

        override fun onActivityResumed(activity: Activity) {
        }

        override fun onActivityPaused(activity: Activity) {
        }

        override fun onActivityStopped(activity: Activity) {
        }

        override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {
        }

        override fun onActivityDestroyed(activity: Activity) {
            onOwnerDestroyed(activity)
        }
    }

    /** 一次在途调用。 */
    private class Pending(
        activity: Activity,
        val app: Application,
        val result: MethodChannel.Result,
        val requestCode: Int
    ) {
        /** 弱引用：后台线程处理期间不拖住已销毁的 Activity。 */
        val owner = WeakReference(activity)

        /** 中间文件（相机输出 / 选中文件的落地副本）：后台线程写、主线程读。 */
        @Volatile
        var source: File? = null

        /** true = 系统结果已到、后台正在处理（此时中间文件与产物由后台任务和 deliver 负责清理）。 */
        @Volatile
        var processing: Boolean = false

        /** 是否已登记生命周期监听（登记与注销成对）。 */
        var lifecycleRegistered: Boolean = false

        /** 处理过程中产出的文件（只给后台线程写）：失败或结果无人接收时整批删除。 */
        val outputs: MutableList<File> = ArrayList<File>()
    }

    /** 后台处理结果：成功带 payload，失败带错误码与一句中文。 */
    private class Outcome(
        val payload: Map<String, Any>?,
        val code: String?,
        val message: String?
    )

    /** 后台处理里主动中止用的信号（带错误码）；是 IOException 的子类，方便在流式读取中直接抛出。 */
    private class Fail(val code: String, message: String) : IOException(message)

    /** 解压量超过上限的信号，与普通 IOException 区分开（回 too_large）。 */
    private class InflateLimitSignal : IOException()

    // ------------------------------------------------------------------
    // 入口：MainActivity 只调这两个方法
    // ------------------------------------------------------------------

    /** 在前台引擎上挂 `cc_helper/attachment` 处理器（MainActivity.configureFlutterEngine 调）。 */
    fun attach(activity: Activity, messenger: BinaryMessenger) {
        attachedContext = activity.applicationContext
        // 上一个 Activity 实例若带着在途调用被回收（结果已无人接收）→ 先结掉，不让新实例一直 busy。
        reapIfStale()
        if (inFlight == null) {
            // 进程被系统回收后再回来：上一次拍照预建的输出文件成了孤儿 → 清掉别的进程留下的中间文件。
            val context = activity.applicationContext
            EXECUTOR.execute { sweepForeignIncoming(context) }
        }
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                METHOD_TAKE_PHOTO -> start(activity, result, true)
                METHOD_PICK_FILE -> start(activity, result, false)
                else -> result.notImplemented()
            }
        }
    }

    /**
     * 系统界面的结果回调（MainActivity.onActivityResult 在 super 之后调）。
     *
     * @return `true` = 是本通道的请求码，MainActivity 不必再处理；`false` = 与本通道无关。
     */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_TAKE_PHOTO && requestCode != REQUEST_PICK_FILE) return false
        val pending = inFlight
        // 本通道的请求码但没有在途调用（进程被系统回收后重建）→ 结果无人接收，丢弃即可，不崩。
        if (pending == null || pending.requestCode != requestCode || pending.processing) {
            // 拍照结果无人接收时，相机刚写进预建文件的照片也没人要了 → 顺手清掉，不留孤儿文件。
            if (pending == null && requestCode == REQUEST_TAKE_PHOTO) discardOrphanPhotoOutputs()
            return true
        }
        val owner = pending.owner.get()
        if (owner == null) {
            abandon(pending, ERROR_IO_FAILED, "页面已关闭，附件处理被中断")
            return true
        }
        if (resultCode != Activity.RESULT_OK) {
            // 用户取消 → 回 null（不是错误），并清掉拍照预建的输出文件。
            if (settle(pending) { it.success(null) }) deleteAsync(pending.source)
            return true
        }
        val picked = if (requestCode == REQUEST_PICK_FILE) {
            val uri = data?.data
            if (uri == null) {
                abandon(pending, ERROR_IO_FAILED, "没有拿到所选文件，请重新选择")
                return true
            }
            uri
        } else {
            null
        }
        // 只做分发：查询、复制、解码、渲染全部挪到后台线程，结果经 runOnUiThread 回主线程再回调。
        pending.processing = true
        val appContext = owner.applicationContext
        try {
            EXECUTOR.execute { runProcessing(pending, appContext, picked) }
        } catch (error: Exception) {
            Log.w(TAG, "executor rejected: ${error.javaClass.simpleName}")
            pending.processing = false
            abandon(pending, ERROR_IO_FAILED, "附件处理任务无法启动，请重试")
        }
        return true
    }

    // ------------------------------------------------------------------
    // 在途状态机（以下方法只在主线程跑）
    // ------------------------------------------------------------------

    private fun start(activity: Activity, result: MethodChannel.Result, photo: Boolean) {
        reapIfStale()
        if (inFlight != null) {
            // 已有在途调用 → 不排队，立即如实回 busy。
            reply(result) { it.error(ERROR_BUSY, "上一个附件还没处理完，请稍候再试", null) }
            return
        }
        val requestCode = if (photo) REQUEST_TAKE_PHOTO else REQUEST_PICK_FILE
        val pending = Pending(activity, activity.application, result, requestCode)
        inFlight = pending
        registerLifecycle(pending)
        if (photo) {
            launchCamera(activity, pending)
        } else {
            launchPicker(activity, pending)
        }
    }

    private fun launchCamera(activity: Activity, pending: Pending) {
        try {
            val directory = attachmentDirectory(activity)
                ?: throw IOException("attachment directory unavailable")
            val target = newIncomingFile(directory, "jpg")
            if (!target.createNewFile() && !target.isFile) {
                throw IOException("camera output unavailable")
            }
            pending.source = target
            val uri = FileProvider.getUriForFile(activity, FILE_PROVIDER_AUTHORITY, target)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                // Lollipop+ 靠 ClipData 把同一个 Uri 的读写授权带给相机。
                clipData = ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            }
            activity.startActivityForResult(intent, pending.requestCode)
        } catch (error: ActivityNotFoundException) {
            // 设备没有能处理 ACTION_IMAGE_CAPTURE 的相机应用 → 如实回 no_camera。
            abandon(pending, ERROR_NO_CAMERA, "没有可用的相机应用")
        } catch (error: Exception) {
            Log.w(TAG, "camera launch failed: ${error.javaClass.simpleName}")
            abandon(pending, ERROR_IO_FAILED, "无法调起相机，请重试")
        }
    }

    private fun launchPicker(activity: Activity, pending: Pending) {
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_MIME_TYPES, PICKABLE_MIME_TYPES)
            }
            activity.startActivityForResult(intent, pending.requestCode)
        } catch (error: ActivityNotFoundException) {
            abandon(pending, ERROR_IO_FAILED, "没有可用的文件选择器")
        } catch (error: Exception) {
            Log.w(TAG, "picker launch failed: ${error.javaClass.simpleName}")
            abandon(pending, ERROR_IO_FAILED, "无法打开文件选择器，请重试")
        }
    }

    /** 回调一次（引擎已断开时 reply 会抛 → 吞掉不崩，结果本来就没人收）。 */
    private fun reply(result: MethodChannel.Result, block: (MethodChannel.Result) -> Unit) {
        try {
            block(result)
        } catch (error: Exception) {
            Log.w(TAG, "reply dropped: ${error.javaClass.simpleName}")
        }
    }

    /**
     * 结掉一个在途调用：只有它仍是当前在途调用时才生效（保证每个在途调用只回调一次）；
     * 顺序固定为「清在途状态 → 注销监听 → 回调」。
     */
    private fun settle(pending: Pending, block: (MethodChannel.Result) -> Unit): Boolean {
        if (inFlight !== pending) return false
        inFlight = null
        unregisterLifecycle(pending)
        reply(pending.result, block)
        return true
    }

    /** 以错误结掉在途调用，并清掉等待结果阶段的中间文件（后台处理阶段的文件由后台任务自己清）。 */
    private fun abandon(pending: Pending, code: String, message: String) {
        if (settle(pending) { it.error(code, message, null) } && !pending.processing) {
            deleteAsync(pending.source)
        }
    }

    /** 在途调用所属的 Activity 已销毁 / 正在关闭 → 结果无人接收，结掉它。 */
    private fun reapIfStale() {
        val pending = inFlight ?: return
        val owner = pending.owner.get()
        if (owner != null && !owner.isDestroyed && !owner.isFinishing) return
        abandon(pending, ERROR_IO_FAILED, "页面已关闭，附件处理被中断")
    }

    private fun onOwnerDestroyed(activity: Activity) {
        val pending = inFlight ?: return
        if (pending.owner.get() !== activity) return
        // 页面没了 → 清掉在途状态（防重建后的新实例一直 busy），尽力回一次错误；
        // 后台仍在跑的任务会在下一个检查点发现状态已清，自行清掉中间文件与产物。
        abandon(pending, ERROR_IO_FAILED, "页面已关闭，附件处理被中断")
    }

    private fun registerLifecycle(pending: Pending) {
        try {
            pending.app.registerActivityLifecycleCallbacks(LIFECYCLE)
            pending.lifecycleRegistered = true
        } catch (error: Exception) {
            Log.w(TAG, "lifecycle register failed: ${error.javaClass.simpleName}")
        }
    }

    private fun unregisterLifecycle(pending: Pending) {
        if (!pending.lifecycleRegistered) return
        pending.lifecycleRegistered = false
        try {
            pending.app.unregisterActivityLifecycleCallbacks(LIFECYCLE)
        } catch (error: Exception) {
            Log.w(TAG, "lifecycle unregister failed: ${error.javaClass.simpleName}")
        }
    }

    /** 主线程：把后台结果交给 Dart（在途状态仍在才回调；已被销毁路径结掉则只清产物）。 */
    private fun deliver(pending: Pending, outcome: Outcome) {
        if (inFlight !== pending) {
            discardAsync(pending)
            return
        }
        val code = outcome.code
        val message = outcome.message
        val settled = settle(pending) { result ->
            if (code == null) {
                result.success(outcome.payload)
            } else {
                result.error(code, message, null)
            }
        }
        if (settled) {
            // 成功：产物交给 Dart，只删中间文件；失败：产物连同中间文件一起删。
            if (code == null) deleteAsync(pending.source) else discardAsync(pending)
        }
    }

    /** 产物没人接收（失败 / 页面已关闭）→ 连同中间文件一起删掉。 */
    private fun discardAsync(pending: Pending) {
        val files = ArrayList<File>(pending.outputs.size + 1)
        files.addAll(pending.outputs)
        pending.source?.let { files.add(it) }
        deleteAsync(*files.toTypedArray())
    }

    private fun deleteAsync(vararg files: File?) {
        val targets = files.filterNotNull()
        if (targets.isEmpty()) return
        EXECUTOR.execute {
            targets.forEach { it.delete() }
        }
    }

    // ------------------------------------------------------------------
    // 后台处理（以下方法只在后台线程跑，不碰 Activity）
    // ------------------------------------------------------------------

    private fun runProcessing(pending: Pending, appContext: Context, picked: Uri?) {
        val outcome = try {
            val directory = attachmentDirectory(appContext)
            if (directory == null) {
                failure(ERROR_IO_FAILED, "附件缓存目录不可用，请重试")
            } else if (picked != null) {
                processPicked(appContext, pending, directory, picked)
            } else {
                processPhoto(pending, directory)
            }
        } catch (error: Throwable) {
            // 任务边界兜底：后台无论抛什么都要有人收尾，否则在途状态清不掉。
            Log.w(TAG, "attachment processing failed: ${error.javaClass.name}")
            failure(ERROR_IO_FAILED, "附件处理失败，请重试")
        }
        val owner = pending.owner.get()
        if (owner == null) {
            // Activity 已被回收 → 没人接收结果，直接清掉产物（状态正常情况下生命周期回调已先清掉）。
            discardAsync(pending)
            MAIN_HANDLER.post {
                settle(pending) { it.error(ERROR_IO_FAILED, "页面已关闭，附件处理被中断", null) }
            }
            return
        }
        owner.runOnUiThread { deliver(pending, outcome) }
    }

    private fun isStale(pending: Pending): Boolean = inFlight !== pending

    private fun failure(code: String, message: String): Outcome = Outcome(null, code, message)

    /** 选中的文件：判类型 → 落地 → 按类型处理（拍照没有这一步，直接走图片处理）。 */
    private fun processPicked(
        appContext: Context,
        pending: Pending,
        directory: File,
        uri: Uri
    ): Outcome {
        val resolver = appContext.contentResolver
        val mime = try {
            resolver.getType(uri)
        } catch (error: Exception) {
            null
        }
        val name = displayName(resolver, uri)
        // 大小上限先于一切内容读取：提供方报了大小就直接判；报不准的由落地时边复制边计字节兜底。
        if (reportedSize(resolver, uri) > MAX_SOURCE_BYTES) {
            return failure(ERROR_TOO_LARGE, "文件超过 20MB，无法添加")
        }
        val kind = kindOf(name, mime) ?: return unsupported(name)
        if (isStale(pending)) return failure(ERROR_IO_FAILED, "页面已关闭，附件处理被中断")
        val landed = landSource(appContext, pending, directory, uri)
        if (landed != null) {
            return when (landed) {
                ERROR_TOO_LARGE -> failure(ERROR_TOO_LARGE, "文件超过 20MB，无法添加")
                else -> failure(ERROR_IO_FAILED, "文件读取失败，请重试")
            }
        }
        val source = pending.source ?: return failure(ERROR_IO_FAILED, "文件读取失败，请重试")
        val bytes = source.length()
        val shownName = displayNameWithKind(name, mime, kind)
        return when (kind) {
            KIND_IMAGE -> processImage(directory, pending, source, shownName, bytes)
            KIND_PDF -> processPdf(directory, pending, source, shownName, bytes)
            KIND_TEXT -> processText(directory, pending, source, shownName, bytes)
            else -> processDocx(directory, pending, source, shownName, bytes)
        }
    }

    private fun processPhoto(pending: Pending, directory: File): Outcome {
        val source = pending.source ?: return failure(ERROR_IO_FAILED, "拍照结果丢失，请重拍")
        // 个别相机先回结果、后落盘：短暂等文件非空，避免把还没写完的文件当成解码失败。
        waitForContent(source)
        val bytes = source.length()
        if (bytes > MAX_SOURCE_BYTES) return failure(ERROR_TOO_LARGE, "照片超过 20MB，无法添加")
        val name = "拍照-" + PHOTO_NAME_FORMAT.format(Date()) + ".jpg"
        return processImage(directory, pending, source, name, bytes)
    }

    /**
     * 图片（拍照与相册同一条路径）：输入是已落地的本地文件；
     * 算采样率解码 → 按 EXIF 方向旋转 → 长边缩到 ≤ 1568 → JPEG 质量 85 写出新文件 → 删除原文件。
     */
    private fun processImage(
        directory: File,
        pending: Pending,
        source: File,
        name: String,
        bytes: Long
    ): Outcome {
        var decoded: Bitmap? = null
        var transformed: Bitmap? = null
        var flattened: Bitmap? = null
        try {
            // 先只读尺寸算 inSampleSize，再按采样率解码（避免整图进内存）。
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(source.path, bounds)
            val width = bounds.outWidth
            val height = bounds.outHeight
            if (width <= 0 || height <= 0) {
                return failure(ERROR_DECODE_FAILED, "图片解码失败，请换一张图片再试")
            }
            var sampleSize = 1
            while (maxOf(width, height) / (sampleSize * 2) >= IMAGE_LONG_EDGE) sampleSize *= 2
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            val bitmap = BitmapFactory.decodeFile(source.path, options)
                ?: return failure(ERROR_DECODE_FAILED, "图片解码失败，请换一张图片再试")
            decoded = bitmap
            val matrix = orientationMatrix(source, bitmap.width, bitmap.height)
            val rotated = if (matrix == null) {
                bitmap
            } else {
                Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            }
            if (rotated !== bitmap) transformed = rotated
            // JPEG 没有透明通道：带 alpha 的图先铺白底，免得透明处的黑色内容整片消失。
            val result = if (rotated.hasAlpha()) flattenOnWhite(rotated) else rotated
            if (result !== rotated) flattened = result
            val target = newOutputFile(pending, directory, "jpg")
            target.outputStream().use { sink ->
                val encoded = result.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, sink)
                sink.flush()
                if (!encoded) return failure(ERROR_DECODE_FAILED, "图片编码失败，请换一张图片再试")
            }
            // 已按长边 ≤ 1568、质量 85 写出 JPEG → 原文件用完即删。
            source.delete()
            val payload: Map<String, Any> = mapOf(
                "kind" to KIND_IMAGE,
                "name" to name,
                "bytes" to bytes,
                "path" to target.path,
                "width" to result.width,
                "height" to result.height
            )
            return Outcome(payload, null, null)
        } catch (error: OutOfMemoryError) {
            return failure(ERROR_DECODE_FAILED, "内存不足，图片解码失败，请换一张小一点的图片")
        } catch (error: Exception) {
            Log.w(TAG, "image decode failed: ${error.javaClass.simpleName}")
            return failure(ERROR_DECODE_FAILED, "图片解码失败，请换一张图片再试")
        } finally {
            flattened?.recycle()
            transformed?.recycle()
            decoded?.recycle()
        }
    }

    /**
     * 按 EXIF 方向与长边缩放合成一个矩阵（什么都不用做 → null）。
     *
     * HEIC / HEIF / AVIF 这类 ISO 基础媒体文件的方向在解码时已由系统应用，这里不再二次旋转。
     */
    private fun orientationMatrix(source: File, width: Int, height: Int): Matrix? {
        val orientation = if (isIsoBaseMedia(source)) ExifInterface.ORIENTATION_NORMAL else exifOrientation(source)
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.setRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.setRotate(-90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(-90f)
            else -> Unit
        }
        val scale = minOf(1f, IMAGE_LONG_EDGE.toFloat() / maxOf(width, height))
        if (scale < 1f) matrix.postScale(scale, scale)
        // 不用 Matrix.isIdentity()：该方法 API 31 才公开，低版本设备上会 NoSuchMethodError；按 API 1 的 getValues 自行判断。
        val values = FloatArray(9)
        matrix.getValues(values)
        val identity = values[0] == 1f && values[1] == 0f && values[2] == 0f &&
            values[3] == 0f && values[4] == 1f && values[5] == 0f &&
            values[6] == 0f && values[7] == 0f && values[8] == 1f
        return if (identity) null else matrix
    }

    private fun exifOrientation(source: File): Int {
        return try {
            ExifInterface(source.path)
                .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (error: Exception) {
            // 读不到 EXIF（格式不支持 / 文件损坏）→ 按不旋转处理。
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    /** 是否 ISO 基础媒体文件（`ftyp` 盒：HEIC / HEIF / AVIF）。 */
    private fun isIsoBaseMedia(source: File): Boolean {
        return try {
            DataInputStream(source.inputStream()).use { input ->
                val header = ByteArray(12)
                input.readFully(header)
                String(header, 4, 4, Charsets.US_ASCII) == "ftyp"
            }
        } catch (error: Exception) {
            false
        }
    }

    private fun flattenOnWhite(source: Bitmap): Bitmap {
        val canvasBitmap = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(canvasBitmap)
        canvas.drawColor(Color.WHITE)
        canvas.drawBitmap(source, 0f, 0f, null)
        return canvasBitmap
    }

    /**
     * PDF：落地为本地文件后用 ParcelFileDescriptor.open 加系统 PdfRenderer 逐页渲染，
     * 每页长边 ≤ 1280、JPEG 质量 85、最多 8 页；Page、PdfRenderer、描述符在正常与异常路径上都关闭。
     */
    private fun processPdf(
        directory: File,
        pending: Pending,
        source: File,
        name: String,
        bytes: Long
    ): Outcome {
        var descriptor: ParcelFileDescriptor? = null
        var renderer: PdfRenderer? = null
        var page: PdfRenderer.Page? = null
        try {
            val openedDescriptor = ParcelFileDescriptor.open(source, ParcelFileDescriptor.MODE_READ_ONLY)
            descriptor = openedDescriptor
            val openedRenderer = PdfRenderer(openedDescriptor)
            renderer = openedRenderer
            val totalPages = openedRenderer.pageCount
            val renderedCount = minOf(totalPages, MAX_PDF_PAGES)
            val pages = ArrayList<Map<String, Any>>(renderedCount)
            for (index in 0 until renderedCount) {
                if (isStale(pending)) return failure(ERROR_IO_FAILED, "页面已关闭，PDF 处理被中断")
                val opened = openedRenderer.openPage(index)
                page = opened
                val bitmap = renderPdfPage(opened)
                try {
                    val target = newOutputFile(pending, directory, "jpg")
                    target.outputStream().use { sink ->
                        if (!bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, sink)) {
                            throw IOException("pdf page compress failed")
                        }
                        sink.flush()
                    }
                    val pagePayload: Map<String, Any> = mapOf(
                        "path" to target.path,
                        "width" to bitmap.width,
                        "height" to bitmap.height
                    )
                    pages.add(pagePayload)
                } finally {
                    bitmap.recycle()
                }
                opened.close()
                page = null
            }
            val payload: Map<String, Any> = mapOf(
                "kind" to KIND_PDF,
                "name" to name,
                "bytes" to bytes,
                "pages" to pages,
                "totalPages" to totalPages
            )
            return Outcome(payload, null, null)
        } catch (error: SecurityException) {
            // 打开或渲染抛 SecurityException = 需要密码或密码不对。
            return failure(ERROR_PDF_ENCRYPTED, "PDF 已加密，请先解除密码后再选择")
        } catch (error: IOException) {
            return failure(ERROR_PDF_DAMAGED, "PDF 文件已损坏或不是有效的 PDF")
        } catch (error: OutOfMemoryError) {
            return failure(ERROR_IO_FAILED, "内存不足，PDF 渲染失败")
        } catch (error: Exception) {
            Log.w(TAG, "pdf render failed: ${error.javaClass.simpleName}")
            return failure(ERROR_PDF_DAMAGED, "PDF 文件已损坏或无法读取")
        } finally {
            try {
                page?.close()
            } catch (ignored: Exception) {
                // 关闭失败已无能为力，忽略。
            }
            try {
                renderer?.close()
            } catch (ignored: Exception) {
                // 同上。
            }
            try {
                descriptor?.close()
            } catch (ignored: Exception) {
                // 同上。
            }
        }
    }

    /** 渲染一页：输出长边不超过 1280px（大页面缩小；小页面放大到长边 1280 为止，保证文字可读）。 */
    private fun renderPdfPage(page: PdfRenderer.Page): Bitmap {
        val scale = minOf(PDF_PAGE_MAX_UPSCALE, PDF_PAGE_LONG_EDGE.toDouble() / maxOf(page.width, page.height))
        val width = maxOf(1, (page.width * scale).roundToInt())
        val height = maxOf(1, (page.height * scale).roundToInt())
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            // 先铺白底：PdfRenderer 不画页面底色，新位图是透明的，直接压成 JPEG（无 alpha）会整页发黑。
            bitmap.eraseColor(Color.WHITE)
            // transform 把页面内容映射到目标位图坐标（页面坐标 → 位图坐标）。
            val transform = Matrix().apply { setScale(scale.toFloat(), scale.toFloat()) }
            page.render(bitmap, null, transform, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        } catch (error: Throwable) {
            bitmap.recycle()
            throw error
        }
        return bitmap
    }

    /** 文本：落地后识别 BOM → 严格解码 → 二进制检查 → 统一写出 UTF-8 文本文件。 */
    private fun processText(
        directory: File,
        pending: Pending,
        source: File,
        name: String,
        bytes: Long
    ): Outcome {
        val raw = try {
            source.readBytes()
        } catch (error: Exception) {
            return failure(ERROR_IO_FAILED, "文件读取失败，请重试")
        }
        val text = decodeText(raw)
            ?: return failure(ERROR_UNSUPPORTED_TYPE, "文件不是 UTF-8 或 UTF-16 编码的文本，暂不支持")
        if (looksBinary(text)) {
            return failure(ERROR_UNSUPPORTED_TYPE, "文件内容看起来是二进制数据，不是文本")
        }
        return writeTextFile(directory, pending, KIND_TEXT, name, bytes, text)
    }

    /** docx：抽出 word/document.xml 的正文 → 写出 UTF-8 文本文件。 */
    private fun processDocx(
        directory: File,
        pending: Pending,
        source: File,
        name: String,
        bytes: Long
    ): Outcome {
        val text = try {
            extractDocxText(source, pending)
        } catch (error: Fail) {
            return failure(error.code, error.message ?: "")
        }
        return writeTextFile(directory, pending, KIND_DOCX, name, bytes, text)
    }

    private fun writeTextFile(
        directory: File,
        pending: Pending,
        kind: String,
        name: String,
        bytes: Long,
        text: String
    ): Outcome {
        val target = newOutputFile(pending, directory, "txt")
        try {
            target.writeText(text, Charsets.UTF_8)
        } catch (error: Exception) {
            return failure(ERROR_IO_FAILED, "文本写入失败，请重试")
        }
        val payload: Map<String, Any> = mapOf(
            "kind" to kind,
            "name" to name,
            "bytes" to bytes,
            "path" to target.path
        )
        return Outcome(payload, null, null)
    }

    /**
     * 用 ZipInputStream 流式读 docx 的 word/document.xml（找到即停，其余条目只跳过）。
     * 主动中止一律抛 [Fail]（带错误码）；没有 word/document.xml 同样回 unsupported_type。
     */
    private fun extractDocxText(source: File, pending: Pending): String {
        try {
            ZipInputStream(source.inputStream().buffered(COPY_BUFFER_BYTES)).use { zip ->
                var skipped = 0L
                val buffer = ByteArray(COPY_BUFFER_BYTES)
                while (true) {
                    if (isStale(pending)) throw Fail(ERROR_IO_FAILED, "页面已关闭，附件处理被中断")
                    val entry = zip.nextEntry ?: break
                    if (entry.name == DOCX_PART) {
                        // 解压出的内容超过 20MB 即中止（不读进内存）。
                        return parseDocumentXml(BoundedInputStream(zip, MAX_SOURCE_BYTES))
                    }
                    // 图片、字体等其他条目不解压进内存，只累计解压量；总量设上限，防压缩炸弹。
                    while (true) {
                        val read = zip.read(buffer)
                        if (read < 0) break
                        skipped += read
                        if (skipped > MAX_DOCX_SKIP_BYTES) {
                            throw Fail(ERROR_TOO_LARGE, "文档解压后的内容过大，无法读取")
                        }
                    }
                    zip.closeEntry()
                }
            }
        } catch (error: InflateLimitSignal) {
            throw Fail(ERROR_TOO_LARGE, "文档解压后的内容过大，无法读取")
        } catch (error: Fail) {
            throw error
        } catch (error: XmlPullParserException) {
            throw Fail(ERROR_UNSUPPORTED_TYPE, "docx 文件已损坏，无法读取正文")
        } catch (error: ZipException) {
            throw Fail(ERROR_UNSUPPORTED_TYPE, "文件不是有效的 Word（docx）文档")
        } catch (error: IOException) {
            throw Fail(ERROR_IO_FAILED, "文档读取失败，请重试")
        }
        // 没有 word/document.xml（不是 docx，或只是改了扩展名的压缩包）→ 不收。
        throw Fail(ERROR_UNSUPPORTED_TYPE, "文件不是有效的 Word（docx）文档")
    }

    /**
     * 解析 word/document.xml：按 w:p 转行、w:t 拼正文、w:tab 转制表符、w:br（w:cr）转换行，XML 实体由解析器还原。
     * 只认 run（w:r）里的内容，段落属性（w:pPr 里的制表位定义也叫 w:tab）与 run 属性一律跳过。
     */
    private fun parseDocumentXml(input: InputStream): String {
        val parser = Xml.newPullParser()
        try {
            parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, true)
        } catch (error: XmlPullParserException) {
            // 解析器不支持命名空间时退化为只看本地名。
        }
        parser.setInput(input, null)
        val text = StringBuilder()
        var runDepth = 0
        var propsDepth = 0
        var inText = false
        var event = parser.eventType
        while (event != XmlPullParser.END_DOCUMENT) {
            if (event == XmlPullParser.START_TAG && isWordElement(parser)) {
                val inRun = runDepth > 0 && propsDepth == 0
                when (parser.name) {
                    "r" -> if (propsDepth == 0) runDepth++
                    "pPr", "rPr" -> propsDepth++
                    "t" -> if (inRun) inText = true
                    "tab" -> if (inRun) text.append('\t')
                    "br", "cr" -> if (inRun) text.append('\n')
                }
            } else if (event == XmlPullParser.TEXT || event == XmlPullParser.CDSECT) {
                if (inText) text.append(parser.text)
            } else if (event == XmlPullParser.END_TAG && isWordElement(parser)) {
                when (parser.name) {
                    "t" -> inText = false
                    "p" -> if (propsDepth == 0) text.append('\n')
                    "r" -> if (propsDepth == 0 && runDepth > 0) runDepth--
                    "pPr", "rPr" -> if (propsDepth > 0) propsDepth--
                }
            }
            event = parser.next()
        }
        return text.toString().trimEnd()
    }

    private fun isWordElement(parser: XmlPullParser): Boolean {
        val namespace = parser.namespace
        return namespace.isEmpty() || namespace == WORD_NS || namespace == WORD_NS_STRICT
    }

    /** 识别 BOM（UTF-8 / UTF-16LE / UTF-16BE），否则按 UTF-8；严格解码，解不出返回 null。 */
    private fun decodeText(raw: ByteArray): String? {
        var offset = 0
        var charset = Charsets.UTF_8
        if (raw.size >= 3 && raw[0] == 0xEF.toByte() && raw[1] == 0xBB.toByte() && raw[2] == 0xBF.toByte()) {
            offset = 3
        } else if (raw.size >= 2 && raw[0] == 0xFF.toByte() && raw[1] == 0xFE.toByte()) {
            offset = 2
            charset = Charsets.UTF_16LE
        } else if (raw.size >= 2 && raw[0] == 0xFE.toByte() && raw[1] == 0xFF.toByte()) {
            offset = 2
            charset = Charsets.UTF_16BE
        }
        if (raw.size - offset <= 0) return ""
        return try {
            charset.newDecoder()
                .onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(raw, offset, raw.size - offset))
                .toString()
        } catch (error: CharacterCodingException) {
            null
        }
    }

    /** 含 NUL，或控制字符（制表 / 换行 / 回车 / 换页以外）占比过高 → 视为二进制。 */
    private fun looksBinary(text: String): Boolean {
        var controls = 0
        for (char in text) {
            if (char == '\u0000') return true
            val allowed = char == '\t' || char == '\n' || char == '\r' || char == '\u000C'
            if (!allowed && (char <= '\u001F' || char in '\u007F'..'\u009F')) controls++
        }
        return controls.toDouble() > text.length * BINARY_CONTROL_RATIO
    }

    /** 把 Uri 的内容复制到 cacheDir/attachments/（边复制边计字节，超过 20MB 立即中止）。成功返回 null，失败返回错误码。 */
    private fun landSource(appContext: Context, pending: Pending, directory: File, uri: Uri): String? {
        val target = newIncomingFile(directory, null)
        // 先登记再写：中途失败（含超限中止）时清理路径能找到这个半成品文件。
        pending.source = target
        return try {
            val input = appContext.contentResolver.openInputStream(uri) ?: return ERROR_IO_FAILED
            input.use { stream ->
                target.outputStream().use { sink ->
                    val buffer = ByteArray(COPY_BUFFER_BYTES)
                    var total = 0L
                    while (true) {
                        val read = stream.read(buffer)
                        if (read < 0) break
                        total += read
                        if (total > MAX_SOURCE_BYTES) return ERROR_TOO_LARGE
                        sink.write(buffer, 0, read)
                    }
                    sink.flush()
                }
            }
            null
        } catch (error: Exception) {
            Log.w(TAG, "land source failed: ${error.javaClass.simpleName}")
            ERROR_IO_FAILED
        }
    }

    /** 向提供方问文件大小（取不到或出错 → -1，表示未知，交给落地时边复制边计字节兜底）。 */
    private fun reportedSize(resolver: ContentResolver, uri: Uri): Long {
        return try {
            resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val column = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (column >= 0 && !cursor.isNull(column)) cursor.getLong(column) else -1L
                } else {
                    -1L
                }
            } ?: -1L
        } catch (error: Exception) {
            -1L
        }
    }

    /** 显示名：取 OpenableColumns.DISPLAY_NAME，取不到用 Uri 末段；都没有返回空串。 */
    private fun displayName(resolver: ContentResolver, uri: Uri): String {
        val raw = try {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (column >= 0 && !cursor.isNull(column)) cursor.getString(column) else null
                } else {
                    null
                }
            }
        } catch (error: Exception) {
            null
        }
        return cleanName(raw) ?: cleanName(uri.lastPathSegment) ?: ""
    }

    /** 外部来的显示名只当标签用：去掉路径成分与控制字符、限制长度并尽量保住扩展名。 */
    private fun cleanName(raw: String?): String? {
        if (raw == null) return null
        val base = raw.substringAfterLast('/').substringAfterLast('\\')
        val cleaned = base.filterNot { Character.isISOControl(it) }.trim()
        if (cleaned.isEmpty()) return null
        if (cleaned.length <= MAX_NAME_LENGTH) return cleaned
        val dot = cleaned.lastIndexOf('.')
        val tail = if (dot > 0 && cleaned.length - dot <= 16) cleaned.substring(dot) else ""
        return cleaned.take(MAX_NAME_LENGTH - tail.length) + tail
    }

    /** 类型判定：按扩展名（转小写）；扩展名缺失时按 MIME 前缀；其余一律不收。 */
    private fun kindOf(name: String, mime: String?): String? {
        val extension = extensionOf(name)
        if (extension != null) {
            return when (extension) {
                in IMAGE_EXTENSIONS -> KIND_IMAGE
                "pdf" -> KIND_PDF
                in TEXT_EXTENSIONS -> KIND_TEXT
                "docx" -> KIND_DOCX
                else -> null
            }
        }
        val type = mime?.lowercase(Locale.ROOT) ?: return null
        return when {
            type.startsWith("image/") -> KIND_IMAGE
            type == "application/pdf" -> KIND_PDF
            type.startsWith("text/") || type == "application/json" -> KIND_TEXT
            type.startsWith(DOCX_MIME_PREFIX) -> KIND_DOCX
            else -> null
        }
    }

    private fun extensionOf(name: String): String? {
        val dot = name.lastIndexOf('.')
        if (dot <= 0 || dot == name.length - 1) return null
        return name.substring(dot + 1).lowercase(Locale.ROOT)
    }

    /** 扩展名缺失、靠 MIME 判定通过时，给显示名补上与 MIME 对应的白名单扩展名（如 document → document.pdf）。 */
    private fun displayNameWithKind(name: String, mime: String?, kind: String): String {
        if (name.isEmpty()) {
            return when (kind) {
                KIND_IMAGE -> "图片.jpg"
                KIND_PDF -> "文档.pdf"
                KIND_DOCX -> "文档.docx"
                else -> "文本.txt"
            }
        }
        if (extensionOf(name) != null) return name
        val extension = canonicalExtension(mime)
        return if (extension == null) name else name + extension
    }

    private fun canonicalExtension(mime: String?): String? {
        val type = mime?.lowercase(Locale.ROOT) ?: return null
        val subtype = type.substringAfter('/')
        return when {
            type.startsWith("image/") -> when (subtype) {
                "jpg", "jpeg", "pjpeg" -> ".jpg"
                "png", "x-png" -> ".png"
                "webp" -> ".webp"
                "heic" -> ".heic"
                "heif" -> ".heif"
                "gif" -> ".gif"
                "bmp", "x-ms-bmp", "x-bmp" -> ".bmp"
                else -> null
            }
            type == "application/pdf" -> ".pdf"
            type == "application/json" -> ".json"
            type.startsWith(DOCX_MIME_PREFIX) -> ".docx"
            type.startsWith("text/") -> when (subtype) {
                "plain" -> ".txt"
                "markdown", "x-markdown" -> ".md"
                "csv" -> ".csv"
                else -> null
            }
            else -> null
        }
    }

    private fun unsupported(name: String): Outcome {
        val extension = extensionOf(name)
        val isArchive = extension != null && extension in ARCHIVE_EXTENSIONS
        val message = if (isArchive) {
            "暂不支持压缩包，请解压后再选择里面的文件"
        } else {
            "不支持的文件类型，目前可以选择图片、PDF、文本（txt/md/csv/json）和 Word（docx）文档"
        }
        return failure(ERROR_UNSUPPORTED_TYPE, message)
    }

    /**
     * 清掉本进程预建的拍照输出文件（incoming-进程号-….jpg）。
     * 只在没有在途调用时调（此刻这些文件一定是孤儿）；在主线程先拍快照再交给后台删，
     * 之后新发起的拍照不会被误删。
     */
    private fun discardOrphanPhotoOutputs() {
        val context = attachedContext ?: return
        val ownPrefix = INCOMING_PREFIX + android.os.Process.myPid() + "-"
        val orphans = try {
            attachmentDirectory(context)?.listFiles()?.filter { file ->
                file.isFile && file.name.startsWith(ownPrefix) && file.name.endsWith(".jpg")
            }
        } catch (error: Exception) {
            null
        }
        if (orphans != null && orphans.isNotEmpty()) deleteAsync(*orphans.toTypedArray())
    }

    /** 清掉别的进程留下的中间文件（进程被系统回收后重建时调用；本进程的在途文件不动）。 */
    private fun sweepForeignIncoming(appContext: Context) {
        val ownPrefix = INCOMING_PREFIX + android.os.Process.myPid() + "-"
        try {
            attachmentDirectory(appContext)?.listFiles()?.forEach { file ->
                val name = file.name
                if (file.isFile && name.startsWith(INCOMING_PREFIX) && !name.startsWith(ownPrefix)) {
                    file.delete()
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "sweep failed: ${error.javaClass.simpleName}")
        }
    }

    private fun attachmentDirectory(context: Context): File? {
        val cache = context.cacheDir ?: return null
        val directory = File(cache, ATTACHMENT_DIR)
        return if (directory.isDirectory || directory.mkdirs()) directory else null
    }

    /** 中间文件：incoming-进程号-时间戳-序号[.扩展名]。 */
    private fun newIncomingFile(directory: File, extension: String?): File {
        val stamp = android.os.Process.myPid().toString() + "-" +
            System.currentTimeMillis() + "-" + SEQUENCE.incrementAndGet()
        val suffix = if (extension == null) "" else ".$extension"
        return File(directory, INCOMING_PREFIX + stamp + suffix)
    }

    /** 产出文件：时间戳-序号.扩展名（不拼入任何外部文件名），并登记到在途调用便于失败时清理。 */
    private fun newOutputFile(pending: Pending, directory: File, extension: String): File {
        val file = File(directory, System.currentTimeMillis().toString() + "-" +
            SEQUENCE.incrementAndGet() + "." + extension)
        pending.outputs.add(file)
        return file
    }

    private fun waitForContent(file: File) {
        val deadline = SystemClock.uptimeMillis() + CONTENT_WAIT_MS
        while (file.length() <= 0L && SystemClock.uptimeMillis() < deadline) {
            try {
                Thread.sleep(50L)
            } catch (interrupted: InterruptedException) {
                Thread.currentThread().interrupt()
                return
            }
        }
    }

    /** 解压量计数闸：超过上限即抛 [InflateLimitSignal]（超限内容不读进内存）。 */
    private class BoundedInputStream(input: InputStream, private val limit: Long) : FilterInputStream(input) {
        private var served = 0L

        override fun read(): Int {
            val value = `in`.read()
            if (value >= 0) count(1L)
            return value
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            val read = `in`.read(buffer, offset, length)
            if (read > 0) count(read.toLong())
            return read
        }

        private fun count(bytes: Long) {
            served += bytes
            if (served > limit) throw InflateLimitSignal()
        }
    }
}
