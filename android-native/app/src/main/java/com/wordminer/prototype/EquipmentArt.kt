package com.wordminer.prototype

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.view.View
import java.io.IOException

internal enum class GearType(val label: String) { PICKAXE("곡괭이"), BOOTS("장화"), BAG("가방") }

internal class EquipmentArt(private val context: Context) {
    private val ores by lazy { sheet("campaign_ores_16.png") }
    private val deep by lazy { sheet("campaign_deep_tiles_16.png") }
    private val colors = intArrayOf(0xffbe8356.toInt(), 0xff90bdd2.toInt(), 0xffbbbede.toInt(),
        0xffdfa842.toInt(), 0xffaa8be8.toInt(), 0xff796096.toInt(), 0xff66bd93.toInt(), 0xff74d7e6.toInt())

    fun ore(ore: Ore): View = icon { canvas, paint ->
        val image = if (ore.frame < 6) ores else deep
        val frame = if (ore.frame < 6) ore.frame else ore.frame - 6
        if (image != null && image.width >= (frame + 1) * 16) {
            canvas.drawBitmap(image, Rect(frame * 16, 0, (frame + 1) * 16, 16), RectF(0f, 0f, 16f, 16f), paint)
        } else {
            paint.color = colors[ore.frame.coerceIn(colors.indices)]
            canvas.drawRect(4f, 4f, 12f, 12f, paint)
        }
    }

    fun gear(type: GearType, grade: Int): View = icon { canvas, paint ->
        val graphic = when (type) {
            GearType.PICKAXE -> pickaxe
            GearType.BOOTS -> boots
            GearType.BAG -> bag
        }
        val base = colors[(grade - 1).coerceIn(colors.indices)]
        val palette = intArrayOf(0xff382938.toInt(), base, 0xffffe1ab.toInt(), 0xff896046.toInt())
        graphic.forEachIndexed { y, row ->
            row.forEachIndexed { x, code ->
                if (code != '.') {
                    paint.color = palette[code - '1']
                    canvas.drawRect(x.toFloat(), y.toFloat(), x + 1f, y + 1f, paint)
                }
            }
        }
    }

    private fun sheet(name: String): Bitmap? = try {
        context.assets.open("art/$name").use { BitmapFactory.decodeStream(it) }
    } catch (_: IOException) {
        null
    }

    private fun icon(drawGraphic: (Canvas, Paint) -> Unit): View = object : View(context) {
        private val paint = Paint().apply { isFilterBitmap = false }
        init { importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO }
        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val size = minOf(width, height) / 16f
            val state = canvas.save()
            canvas.translate((width - size * 16) / 2, (height - size * 16) / 2)
            canvas.scale(size, size)
            drawGraphic(canvas, paint)
            canvas.restoreToCount(state)
        }
    }

    private companion object {
        val pickaxe = listOf(
            "................", "................", ".....11111......", "....13322211....",
            "...11..112221...", "........142221..", ".......1441121..", "......1441.121..",
            ".....1441...11..", "....1441........", "...1441.........", "..1441..........",
            "..141...........", "...1............", "................", "................",
        )
        val boots = listOf(
            "................", "................", ".....11111......", ".....13331......",
            ".....12221......", ".....12321......", ".....12221......", ".....12321......",
            ".....1222111....", "....122222221...", "...1222222221...", "...1333333331...",
            "...1111111111...", "................", "................", "................",
        )
        val bag = listOf(
            "................", "................", "......1111......", ".....13..31.....",
            "....11111111....", "...1222222221...", "...1333333331...", "...1222222221...",
            "..11222322211..", "..11221122211..", "..11221222211..", "..11222222211..",
            "...1444444441...", "....11111111....", "................", "................",
        )
    }
}
