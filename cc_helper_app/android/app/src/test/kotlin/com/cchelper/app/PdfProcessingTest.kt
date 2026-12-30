package com.cchelper.app

import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class PdfProcessingTest {
    private fun process(failAt: PdfStep, error: Throwable): String {
        val failure = assertThrows(PdfFailure::class.java) {
            val source = PdfStep.OPEN.runStep {
                if (failAt == PdfStep.OPEN) throw error
                "source"
            }
            val page = PdfStep.RENDER.runStep {
                assertEquals("source", source)
                if (failAt == PdfStep.RENDER) throw error
                "bitmap"
            }
            PdfStep.SAVE.runStep {
                assertEquals("bitmap", page)
                if (failAt == PdfStep.SAVE) throw error
            }
        }
        return failure.step.code
    }

    @Test fun sameIoErrorReportsDifferentStages() {
        assertEquals("pdf_damaged", process(PdfStep.OPEN, IOException()))
        assertEquals("pdf_render_failed", process(PdfStep.RENDER, IOException()))
        assertEquals("pdf_save_failed", process(PdfStep.SAVE, IOException()))
    }

    @Test fun onlyOpeningCanReportEncryption() {
        assertEquals("pdf_encrypted", process(PdfStep.OPEN, SecurityException()))
        assertEquals("pdf_save_failed", process(PdfStep.SAVE, SecurityException()))
        assertEquals("pdf_render_failed", process(PdfStep.RENDER, OutOfMemoryError()))
    }
}
