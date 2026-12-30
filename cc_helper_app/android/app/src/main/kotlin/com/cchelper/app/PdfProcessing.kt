package com.cchelper.app

/** PDF 已打开后的渲染、缓存故障不应误报为文件损坏或加密。 */
internal enum class PdfStep(val code: String, val hint: String) {
    OPEN("pdf_damaged", "PDF 文件已损坏或无法读取"),
    RENDER("pdf_render_failed", "无法渲染 PDF 页面，请稍后重试"),
    SAVE("pdf_save_failed", "无法保存 PDF 页面，请检查存储空间后重试"),
    ENCRYPTED("pdf_encrypted", "PDF 已加密，请先解除密码后再选择");

    inline fun <T> runStep(task: () -> T): T = try {
        task()
    } catch (error: Exception) {
        throw PdfFailure(if (this == OPEN && error is SecurityException) ENCRYPTED else this)
    } catch (_: OutOfMemoryError) {
        throw PdfFailure(if (this == SAVE) SAVE else RENDER)
    }
}

internal class PdfFailure(val step: PdfStep) : Exception(step.hint)
