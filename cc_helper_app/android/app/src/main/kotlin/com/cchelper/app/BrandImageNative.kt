package com.cchelper.app

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.exifinterface.media.ExifInterface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.math.min

/**
 * System image selection for personal appearance, independent of attachments.
 * The returned PNG lives in filesDir/brand_images, not a cache or external URI.
 * Preview cancellation and replacement can discard only generated files here.
 * MainActivity forwards activity results and calls dispose on destruction.
 */
class BrandImageNative(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val appContext = activity.applicationContext
    private val channel = MethodChannel(messenger, "cc_helper/brand_image")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var disposed = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pickImage" -> pickImage(result)
                "discardImage" -> result.success(discardImage(call.argument<String>("path")))
                else -> result.notImplemented()
            }
        }
    }

    private fun pickImage(result: MethodChannel.Result) {
        if (disposed) {
            result.error("unavailable", "图片选择暂不可用，请重新打开页面。", null)
            return
        }
        if (pending != null) {
            result.error("busy", "正在处理上一张图片，请稍候。", null)
            return
        }
        pending = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            activity.startActivityForResult(intent, REQUEST_PICK_IMAGE)
        } catch (error: Exception) {
            pending = null
            result.error("unavailable", "没有打开图片选择器，请稍后重试。", null)
        }
    }

    /** Returns true only for this importer's reserved request code. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK_IMAGE) return false
        val result = pending ?: return true
        if (resultCode != Activity.RESULT_OK) {
            pending = null
            result.success(null)
            return true
        }
        val uri = data?.data
        if (uri == null) {
            pending = null
            result.error("missing_image", "没有读取到图片，请重新选择。", null)
            return true
        }
        worker.execute {
            var output: File? = null
            var failure: String? = null
            try {
                output = normalize(uri)
            } catch (error: SourceTooLarge) {
                failure = "图片太大，请选择不超过 20 MB 的图片。"
            } catch (error: OutOfMemoryError) {
                failure = "图片尺寸太大，请换一张较小的图片。"
            } catch (error: Exception) {
                failure = "图片无法读取或保存，请重新选择。"
            }
            val completedFile = output
            val message = failure
            main.post {
                if (disposed || pending !== result) {
                    completedFile?.delete()
                } else {
                    pending = null
                    if (completedFile != null) {
                        result.success(mapOf("path" to completedFile.absolutePath))
                    } else {
                        result.error("import_failed", message, null)
                    }
                }
            }
        }
        return true
    }

    /** Settles an in-flight picker and prevents late background delivery. */
    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        val result = pending
        pending = null
        try {
            result?.error("cancelled", "图片选择已结束，请重新选择。", null)
        } catch (error: Exception) {
            // The Flutter engine may already be detached.
        }
        // Let any normalization finish its finally cleanup; no new work enters.
        worker.shutdown()
    }

    private fun imageDirectory(): File = File(appContext.filesDir, "brand_images")

    private fun discardImage(path: String?): Boolean {
        if (path == null) return false
        return try {
            val file = File(path)
            val root = imageDirectory().canonicalFile
            if (!file.name.matches(Regex("[a-f0-9-]+\\.png")) ||
                file.canonicalFile.parentFile != root) {
                false
            } else {
                !file.exists() || file.delete()
            }
        } catch (error: Exception) {
            false
        }
    }

    private class SourceTooLarge : IOException()

    private fun normalize(uri: Uri): File {
        val incoming = File.createTempFile("cc-brand-", ".source", appContext.cacheDir)
        val root = imageDirectory()
        if (!root.isDirectory && !root.mkdirs()) {
            incoming.delete()
            throw IOException("Cannot create image directory")
        }
        val identifier = UUID.randomUUID().toString()
        val destination = File(root, "$identifier.png")
        val temporary = File(root, "$identifier.pending")
        val bitmaps = mutableSetOf<Bitmap>()
        var committed = false
        try {
            val input = appContext.contentResolver.openInputStream(uri)
                ?: throw IOException("No readable image")
            input.use { source ->
                FileOutputStream(incoming).use { sink ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val count = source.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > MAX_SOURCE_BYTES) throw SourceTooLarge()
                        sink.write(buffer, 0, count)
                    }
                    if (total == 0L) throw IOException("Empty image")
                }
            }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(incoming.absolutePath, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                throw IOException("Not a supported image")
            }
            var sample = 1
            while (bounds.outWidth / sample > MAX_DECODE_EDGE ||
                bounds.outHeight / sample > MAX_DECODE_EDGE) {
                sample *= 2
            }
            val decoded = BitmapFactory.decodeFile(
                incoming.absolutePath,
                BitmapFactory.Options().apply {
                    inSampleSize = sample
                    inPreferredConfig = Bitmap.Config.ARGB_8888
                },
            ) ?: throw IOException("Image could not be decoded")
            bitmaps.add(decoded)
            val orientation = ExifInterface(incoming).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL,
            )
            val matrix = Matrix().apply {
                when (orientation) {
                    ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> setScale(-1f, 1f)
                    ExifInterface.ORIENTATION_ROTATE_180 -> setRotate(180f)
                    ExifInterface.ORIENTATION_FLIP_VERTICAL -> setScale(1f, -1f)
                    ExifInterface.ORIENTATION_TRANSPOSE -> {
                        setRotate(90f)
                        postScale(-1f, 1f)
                    }
                    ExifInterface.ORIENTATION_ROTATE_90 -> setRotate(90f)
                    ExifInterface.ORIENTATION_TRANSVERSE -> {
                        setRotate(-90f)
                        postScale(-1f, 1f)
                    }
                    ExifInterface.ORIENTATION_ROTATE_270 -> setRotate(-90f)
                }
            }
            val oriented = Bitmap.createBitmap(
                decoded, 0, 0, decoded.width, decoded.height, matrix, true,
            )
            bitmaps.add(oriented)
            val edge = min(oriented.width, oriented.height)
            val square = Bitmap.createBitmap(
                oriented, (oriented.width - edge) / 2, (oriented.height - edge) / 2,
                edge, edge,
            )
            bitmaps.add(square)
            val outputEdge = min(edge, OUTPUT_EDGE)
            val normalized = Bitmap.createScaledBitmap(square, outputEdge, outputEdge, true)
            bitmaps.add(normalized)
            FileOutputStream(temporary).use { stream ->
                if (!normalized.compress(Bitmap.CompressFormat.PNG, 100, stream)) {
                    throw IOException("Could not encode image")
                }
                stream.fd.sync()
            }
            if (!temporary.renameTo(destination)) throw IOException("Could not commit image")
            committed = true
            return destination
        } finally {
            for (bitmap in bitmaps) if (!bitmap.isRecycled) bitmap.recycle()
            incoming.delete()
            temporary.delete()
            if (!committed) destination.delete()
        }
    }

    private companion object {
        const val REQUEST_PICK_IMAGE = 0x5AF4
        const val MAX_SOURCE_BYTES = 20L * 1024 * 1024
        const val MAX_DECODE_EDGE = 1536
        const val OUTPUT_EDGE = 768
    }
}
