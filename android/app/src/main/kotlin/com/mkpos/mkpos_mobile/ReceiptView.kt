package com.mkpos.mkpos_mobile

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.print.PrintAttributes
import android.print.PrintJob
import android.print.PrintManager
import android.view.View
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.MethodCall
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.Closeable
import kotlin.math.ceil
import kotlin.math.roundToInt

// Each preview or print owns a single isolated WebView. No JS bridge or remote resources.
internal class ReceiptView(
    private val activity: Activity,
    private val profile: PrintProfile,
    private val preview: Boolean,
    private val complete: (Any?, String?) -> Unit
) : Closeable {
    private val main = Handler(Looper.getMainLooper())
    private var browser: WebView? = null
    private var job: PrintJob? = null
    private var done = false
    private var title = "Receipt"
    private val density = activity.resources.displayMetrics.density
    private val width = (profile.width * 96f / 25.4f * density).roundToInt()

    private fun finish(value: Any? = null, error: String? = null) {
        if (done) return
        done = true
        main.removeCallbacksAndMessages(null)
        browser?.let {
            it.stopLoading()
            (it.parent as? ViewGroup)?.removeView(it)
            it.destroy()
        }
        browser = null
        complete(value, error)
    }

    @SuppressLint("SetJavaScriptEnabled")
    fun start(call: MethodCall) {
        try {
            val html = call.argument<String>("html") ?: ""
            require(html.startsWith("<!doctype html><html><head>") && html.toByteArray().size <= 4000000)
            title = call.argument<String>("title") ?: title
            val v = WebView(activity)
            browser = v
            v.settings.apply {
                javaScriptEnabled = true // Only native readiness checks. CSP blocks document scripts.
                allowFileAccess = false
                allowContentAccess = false
                blockNetworkLoads = true
                textZoom = 100
            }
            v.setBackgroundColor(Color.WHITE)
            v.setInitialScale((100 * density).roundToInt())
            v.setLayerType(View.LAYER_TYPE_SOFTWARE, null)
            v.isHorizontalScrollBarEnabled = false
            v.isVerticalScrollBarEnabled = false
            v.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
            v.translationX = -100000f
            activity.findViewById<ViewGroup>(android.R.id.content).addView(v, ViewGroup.LayoutParams(width, 1))
            size(v, 1)
            v.webViewClient = object : WebViewClient() {
                private var started = false
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true
                override fun onPageFinished(view: WebView, url: String) {
                    if (!started && !done) {
                        started = true
                        measure(view)
                    }
                }
            }
            v.loadDataWithBaseURL("https://mkpos-print.invalid/", html, "text/html", "UTF-8", null)
            main.postDelayed({ if (job == null) finish(error = "Preparing receipt timed out. No data was sent.") }, 20000)
        } catch (_: Exception) {
            finish(error = "Could not open this receipt. Check its contents and size (maximum 4 MB).")
        }
    }

    private fun size(v: WebView, height: Int) {
        v.layoutParams.height = height
        v.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY))
        v.layout(0, 0, width, height)
    }

    private fun measure(v: WebView) {
        if (done) return
        v.evaluateJavascript("({ready:document.fonts.status==='loaded'&&Array.from(document.images).every(i=>i.complete),width:innerWidth,height:Math.ceil(document.body.getBoundingClientRect().height)})") { json ->
            if (done) return@evaluateJavascript
            try {
                val metrics = JSONObject(json)
                if (!metrics.getBoolean("ready")) {
                    main.postDelayed({ measure(v) }, 100)
                    return@evaluateJavascript
                }
                val cssHeight = metrics.getInt("height")
                if (!preview && profile.connection == "system") {
                    systemPrint(v, cssHeight)
                    return@evaluateJavascript
                }
                val ratio = cssHeight.toDouble() / metrics.getInt("width")
                val dots = profile.dots
                val height = ceil(ratio * dots).toInt()
                if (height !in 1..16000 || (preview && height * dots > 6000000)) {
                    finish(error = "Receipt too long for this output. Use Android system printing.")
                    return@evaluateJavascript
                }
                size(v, ceil(ratio * width).toInt())
                v.postVisualStateCallback(0, object : WebView.VisualStateCallback() {
                    override fun onComplete(requestId: Long) {
                        if (!done) raster(v, dots, height)
                    }
                })
            } catch (_: Exception) {
                finish(error = "Cannot prepare the receipt. No data was sent.")
            }
        }
    }

    private fun raster(v: WebView, dots: Int, height: Int) {
        try {
            val frames = mutableListOf(byteArrayOf(27, 64))
            val stride = if (preview) height else profile.policy.bandRows
            val scale = dots.toFloat() / width
            for (top in 0 until height step stride) {
                val rows = minOf(stride, height - top)
                val bitmap = Bitmap.createBitmap(dots, rows, Bitmap.Config.ARGB_8888)
                try {
                    val canvas = Canvas(bitmap)
                    canvas.drawColor(Color.WHITE)
                    canvas.translate(0f, -top.toFloat())
                    canvas.scale(scale, scale)
                    v.draw(canvas)
                    if (preview) {
                        val bytes = ByteArrayOutputStream()
                        check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, bytes))
                        finish(bytes.toByteArray())
                        return
                    }
                    val pixels = IntArray(dots * rows)
                    bitmap.getPixels(pixels, 0, dots, 0, 0, dots, rows)
                    frames.add(EscPosEncoder.stripe(pixels, dots, rows))
                } finally {
                    bitmap.recycle()
                }
            }
            frames.add(if (profile.cut) byteArrayOf(27,100,3,29,86,0) else byteArrayOf(27,100,3))
            finish(frames)
        } catch (_: Exception) {
            finish(error = "Could not render the receipt. No data was sent.")
        }
    }

    private fun systemPrint(v: WebView, cssHeight: Int) {
        val manager = activity.getSystemService(PrintManager::class.java)
        val attrs = PrintAttributes.Builder()
        if (profile.documentPaper) {
            val sheet = if (profile.paper == "a5") PrintAttributes.MediaSize.ISO_A5
                else PrintAttributes.MediaSize.ISO_A4
            attrs.setMediaSize(if (profile.landscape) sheet.asLandscape() else sheet)
        } else {
            val length = (cssHeight * 25.4 / 96).coerceIn(30.0, 1000.0)
            attrs.setMediaSize(PrintAttributes.MediaSize("MKPOS_RECEIPT", "MKPOS ${profile.width} mm",
                (profile.width * 1000 / 25.4).roundToInt(), ceil(length * 1000 / 25.4).toInt()))
            attrs.setMinMargins(PrintAttributes.Margins.NO_MARGINS)
        }
        attrs.setColorMode(if (profile.color) PrintAttributes.COLOR_MODE_COLOR else PrintAttributes.COLOR_MODE_MONOCHROME)
        job = checkNotNull(manager?.print(title, v.createPrintDocumentAdapter(title), attrs.build()))
        poll(SystemClock.elapsedRealtime())
    }

    private fun poll(start: Long) {
        val current = job ?: return
        when {
            current.isCancelled -> finish("cancelled")
            current.isCompleted -> finish("completed")
            current.isFailed -> finish(error = "Android printing failed. Check the print queue before retrying.")
            SystemClock.elapsedRealtime() - start > 300000 -> {
                current.cancel()
                finish(error = "Print status timed out. Check the print queue before retrying.")
            }
            else -> main.postDelayed({ if (!done) poll(start) }, 500)
        }
    }

    override fun close() {
        if (done) return
        job?.cancel()
        finish(error = "Print job interrupted.")
    }
}
