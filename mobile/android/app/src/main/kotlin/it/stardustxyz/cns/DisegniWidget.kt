package it.stardustxyz.cns

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader

/** The small drawings of the widgets, with the shapes and colours of the app (lib/theme.dart, widgets/vinyl.dart). */
object DisegniWidget {
    private const val GREEN = 0xFF0E7A3C.toInt()
    private const val ACCENT = 0xFF57C97F.toInt()
    private const val DISC = 0xFF050605.toInt()
    private const val GROOVE = 0xFF1B1E19.toInt()
    private const val BORDER = 0xFF33372F.toInt()
    private const val TRACK = 0xFF20231D.toInt()
    private const val TICK = 0xFF2A2E26.toInt()
    private const val TEXT = 0xFFEEF0E8.toInt()
    private const val BACKGROUND = 0xFF0D0E0C.toInt()

    private fun colour(kind: String?): Int = when (kind) {
        "album" -> 0xFFF0C75E.toInt()
        "ep" -> 0xFF7FB2F0.toInt()
        "single" -> 0xFFF08C5A.toInt()
        "featuring" -> 0xFFC9A0EB.toInt()
        "compile" -> 0xFFA6AB9F.toInt()
        else -> 0xFFA6AB9F.toInt()
    }

    private fun fill(colour: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colour }

    private fun stroke(colour: Int, width: Float) = fill(colour).apply {
        style = Paint.Style.STROKE
        strokeWidth = width
    }

    private fun faded(colour: Int, alpha: Int) = (colour and 0x00FFFFFF) or (alpha shl 24)

    /** The square with the disc in the colour of the release kind. */
    fun cover(kind: String?, size: Int): Bitmap = draw(size, size) { canvas ->
        val side = size.toFloat()
        val unit = side / 64
        val colour = colour(kind)
        val box = RectF(unit / 2, unit / 2, side - unit / 2, side - unit / 2)
        val inside = fill(colour).apply {
            shader = LinearGradient(0f, 0f, side, side, faded(colour, 0x33), faded(colour, 0x10), Shader.TileMode.CLAMP)
        }
        canvas.drawRoundRect(box, 7 * unit, 7 * unit, inside)
        canvas.drawRoundRect(box, 7 * unit, 7 * unit, stroke(faded(colour, 0x55), unit))
        canvas.drawCircle(side / 2, side / 2, 14 * unit, stroke(faded(colour, 0x88), 1.5f * unit))
        canvas.drawCircle(side / 2, side / 2, 3 * unit, fill(colour))
    }

    /** The record with the green label. */
    fun vinyl(size: Int): Bitmap = draw(size, size) { canvas ->
        val centre = size / 2f
        val unit = size / 64f
        canvas.drawCircle(centre, centre, centre, fill(BORDER))
        canvas.drawCircle(centre, centre, centre - unit, fill(DISC))
        var radius = 14f
        while (radius < 30) {
            canvas.drawCircle(centre, centre, radius * unit, stroke(GROOVE, unit))
            radius += 4
        }
        canvas.drawCircle(centre, centre, 11 * unit, fill(GREEN))
        canvas.drawCircle(centre, centre, 2.5f * unit, fill(BACKGROUND))
    }

    /** The bookmark: the groove, the part already listened to and the slider. */
    fun groove(done: Int, total: Int, width: Int, density: Float): Bitmap = draw(width, (18 * density).toInt()) { canvas ->
        val end = width.toFloat()
        val radius = 3 * density
        canvas.drawRoundRect(RectF(0f, 6 * density, end, 12 * density), radius, radius, fill(TRACK))
        val tick = stroke(TICK, density)
        var x = 6.5f * density
        while (x < end - radius) {
            canvas.drawLine(x, 6 * density, x, 12 * density, tick)
            x += 7 * density
        }
        val point = end * done / total
        if (done > 0) canvas.drawRoundRect(RectF(0f, 6 * density, point, 12 * density), radius, radius, fill(ACCENT))
        val centre = point.coerceIn(7 * density, end - 7 * density)
        val knob = RectF(centre - 5 * density, density, centre + 5 * density, 17 * density)
        val edge = RectF(knob.left - 2 * density, 0f, knob.right + 2 * density, 18 * density)
        canvas.drawRoundRect(edge, 5 * density, 5 * density, fill(BACKGROUND))
        canvas.drawRoundRect(knob, radius, radius, fill(TEXT))
    }

    private fun draw(width: Int, height: Int, paint: (Canvas) -> Unit): Bitmap =
        Bitmap.createBitmap(width.coerceAtLeast(1), height.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
            .also { paint(Canvas(it)) }
}
