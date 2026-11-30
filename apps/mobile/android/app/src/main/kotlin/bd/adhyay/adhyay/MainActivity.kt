package bd.adhyay.adhyay

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.os.Build
import android.os.Bundle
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

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // App-switcher privacy: on Android 13 and later, Recents shows no snapshot of this
        // app's screen. Screenshots stay possible (that would be FLAG_SECURE, not used).
        // Earlier versions rely on the in-app privacy cover drawn when the app is inactive.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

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
                // Optional [left, top, right, bottom] fractions of the page: render only
                // that part, `widthPx` wide (a sharp detail tile for a zoomed view).
                val r = call.argument<List<Double>>("region") ?: listOf(0.0, 0.0, 1.0, 1.0)
                if (r.size != 4 || r[0] < 0 || r[1] < 0 || r[2] > 1 || r[3] > 1 ||
                    r[2] - r[0] < 0.01 || r[3] - r[1] < 0.01
                ) {
                    return@setMethodCallHandler result.error("bad_arguments", null, null)
                }
                pdfWorker.execute {
                    val reply = try {
                        render(File(path), index, minOf(width, MAX_WIDTH_PX), r)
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

    private fun render(file: File, index: Int, width: Int, region: List<Double>): Any {
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { renderer ->
                if (index < 0 || index >= renderer.pageCount) return "out_of_range"
                renderer.openPage(index).use { page ->
                    // The whole page at the scale that makes the region `width` px wide.
                    val fullWidth = minOf(width / (region[2] - region[0]), MAX_VIRTUAL_WIDTH_PX)
                    val fullHeight = fullWidth * page.height / page.width
                    val tileWidth = Math.round(fullWidth * (region[2] - region[0])).toInt()
                    val height = Math.round(fullHeight * (region[3] - region[1])).toInt()
                    val bitmap = Bitmap.createBitmap(tileWidth, height, Bitmap.Config.ARGB_8888)
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        val transform = Matrix().apply {
                            setScale(
                                (fullWidth / page.width).toFloat(),
                                (fullHeight / page.height).toFloat(),
                            )
                            postTranslate(
                                (-region[0] * fullWidth).toFloat(),
                                (-region[1] * fullHeight).toFloat(),
                            )
                        }
                        page.render(
                            bitmap, null, transform, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY,
                        )
                        val png = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, png)
                        return mapOf(
                            "png" to png.toByteArray(),
                            "width" to tileWidth,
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
        // The whole page a tile is cut from is never wider than this.
        const val MAX_VIRTUAL_WIDTH_PX = 24000.0
    }
}
