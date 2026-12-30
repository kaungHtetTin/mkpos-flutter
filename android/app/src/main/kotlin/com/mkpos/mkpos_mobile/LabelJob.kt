package com.mkpos.mkpos_mobile

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import io.flutter.plugin.common.MethodCall

/** Lazily rasterize one product at a time on the transfer worker. Only bitmap
 * data enters the printer language, never product text or raw barcode values. */
internal class LabelJob(call: MethodCall, private val bandRows: Int) : Iterable<ByteArray> {
    private val protocol = requireNotNull(call.argument<String>("protocol"))
    private val width = requireNotNull(call.argument<Int>("widthDots"))
    private val height = requireNotNull(call.argument<Int>("heightDots"))
    private val scale = requireNotNull(call.argument<Int>("dotsPerMm"))
    private val copies = requireNotNull(call.argument<Int>("labelCopies"))
    private val labels = requireNotNull(call.argument<List<Map<String, Any>>>("labels"))
    private val stride = (width + 7) / 8

    init {
        require(protocol in listOf("tspl", "zpl", "escpos"))
        require(scale == 8 || scale == 12)
        require(width in 15*scale..108*scale && height in 18*scale..200*scale)
        require(protocol != "escpos" || width <= 832)
        require(copies in 1..99 && labels.isNotEmpty())
    }

    override fun iterator() = iterator<ByteArray> {
        if (protocol == "escpos") yield(byteArrayOf(27, 64))
        for (label in labels) {
            val frames = render(label)
            repeat(copies) { yieldAll(frames) }
        }
    }

    private fun render(label: Map<String, Any>): List<ByteArray> {
        val bitmap = Bitmap.createBitmap(stride * 8, height, Bitmap.Config.ARGB_8888)
        try {
            bitmap.eraseColor(Color.WHITE)
            val canvas = Canvas(bitmap)
            val paint = Paint()
            val name = label["name"] as String
            val value = label["value"] as String
            val modules = label["modules"] as Int
            val bars = label["bars"] as IntArray
            val unit = width / (modules + 20)
            val left = (width - unit * modules) / 2
            val top = (if (name.isEmpty()) 2 else 7) * scale
            val bottom = height - (if (value.isEmpty()) 2 else 6) * scale
            for (i in bars.indices step 2) {
                canvas.drawRect((left + bars[i]*unit).toFloat(), top.toFloat(),
                    (left + bars[i+1]*unit).toFloat(), bottom.toFloat(), paint)
            }
            paint.isAntiAlias = true
            paint.textAlign = Paint.Align.CENTER
            fun line(text: String, center: Float) {
                if (text.isEmpty()) return
                paint.textSize = 3f * scale
                val available = width - 6f * scale
                val length = paint.measureText(text)
                if (length > available) paint.textSize *= available / length
                canvas.drawText(text, width / 2f, center - (paint.ascent() + paint.descent()) / 2, paint)
            }
            line(name, 4f * scale)
            line(value, height - 3.5f * scale)
            val out = mutableListOf<ByteArray>()
            if (protocol == "tspl") {
                out.add("SIZE ${width.toDouble()/scale} mm,${height.toDouble()/scale} mm\r\nCLS\r\nBITMAP 0,0,$stride,$height,0,".toByteArray())
            }
            if (protocol == "zpl") out.add("^XA^PW$width^LL$height^LH0,0".toByteArray())
            for (y in 0 until height step bandRows) {
                val rows = minOf(bandRows, height - y)
                val pixels = IntArray(stride * 8 * rows)
                bitmap.getPixels(pixels, 0, stride * 8, 0, y, stride * 8, rows)
                out.add(LabelEncoder.band(protocol, pixels, stride, rows, y))
            }
            when (protocol) {
                "tspl" -> out.add("\r\nPRINT 1,1\r\n".toByteArray())
                "zpl" -> out.add("^XZ".toByteArray())
            }
            return out
        } finally {
            bitmap.recycle()
        }
    }
}
