package bd.adhyay.adhyay

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val pdfWorker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Renders one page of a local PDF to PNG with the platform PdfRenderer
        // (`adhyay/pdf` → `renderPage`). Only the requested page is rasterised.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "adhyay/pdf")
            .setMethodCallHandler { call, result ->
                if (call.method != "renderPage") return@setMethodCallHandler result.notImplemented()
                val path = call.argument<String>("path")
                val index = call.argument<Int>("pageIndex")
                val width = call.argument<Int>("widthPx")
                if (path == null || index == null || width == null || width <= 0) {
                    return@setMethodCallHandler result.error("bad_arguments", null, null)
                }
                pdfWorker.execute {
                    val reply = try {
                        render(File(path), index, minOf(width, MAX_WIDTH_PX))
                    } catch (e: Exception) {
                        null
                    }
                    main.post {
                        when (reply) {
                            null -> result.error("invalid_pdf", null, null)
                            "out_of_range" -> result.error("page_out_of_range", null, null)
                            else -> result.success(reply)
                        }
                    }
                }
            }
    }

    private fun render(file: File, index: Int, width: Int): Any {
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { renderer ->
                if (index < 0 || index >= renderer.pageCount) return "out_of_range"
                renderer.openPage(index).use { page ->
                    val height = Math.round(width.toFloat() * page.height / page.width)
                    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val png = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, png)
                        return mapOf(
                            "png" to png.toByteArray(),
                            "width" to width,
                            "height" to height,
                            "pageCount" to renderer.pageCount,
                        )
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        pdfWorker.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val MAX_WIDTH_PX = 2400
    }
}
