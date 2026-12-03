package com.wordminer.prototype

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Bundle
import android.os.SystemClock
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction
import java.io.IOException
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

internal const val MINING_SWING_MILLIS = 230L

class MineView(context: Context) : View(context) {
    var game: Game? = null
        set(value) {
            if (field === value) return
            field = value
            resetScene(value)
            update()
        }

    var onTileTap: ((Cell) -> Unit)? = null
    var destination: Cell? = null
        set(value) {
            if (field != value) {
                field = value
                invalidate()
            }
        }

    private val pixel = Paint()
    private val sprite = Paint().apply { isFilterBitmap = false }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("sans-serif", Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }
    private val source = Rect()
    private val spriteBounds = RectF()
    private val tiles = Sheet("mine_tiles_16.png", TILE)
    private val earth = Sheet("mine_earth_16.png", TILE)
    private val surfaces = Sheet("campaign_surfaces_16.png", TILE)
    private val ores = Sheet("campaign_ores_16.png", TILE)
    private val deep = Sheet("campaign_deep_tiles_16.png", TILE)
    private val walk = Sheet("miner_walk_24.png", MINER)
    private val pick = Sheet("miner_pick_24.png", MINER)
    private val walkWear = Sheet("campaign_miner_walk_wear_24.png", MINER)
    private val pickWear = Sheet("campaign_miner_pick_wear_24.png", MINER)

    private var sceneMine: Int? = null
    private var sceneVillage: Int? = null
    private var sceneCourse: Course? = null
    private var stratum = 0
    private var position: Cell? = null
    private var direction = Direction.UP
    private var movement: Movement? = null
    private var swing: Swing? = null
    private var impact: Impact? = null
    private var foot = 0
    private val nearbyTiles = mutableMapOf<Cell, TileSnapshot>()
    private val tapAreas = mutableListOf<TapArea>()
    private var viewport: Viewport? = null
    private val touchSlop = ViewConfiguration.get(context).scaledTouchSlop
    private var touchId = INVALID_POINTER
    private var touchX = 0f
    private var touchY = 0f
    private var touchCell: Cell? = null
    private var clickCell: Cell? = null
    private var dispatchingCell: Cell? = null

    init {
        isClickable = true
        isFocusable = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        contentDescription = "광부 지도"
    }

    fun update(action: Action = Action.NONE, target: Cell? = null) {
        val current = game ?: return
        if (current.mineIndex != sceneMine || current.villageIndex != sceneVillage || current.course != sceneCourse ||
            action == Action.ENTERED || action == Action.EXITED
        ) {
            resetScene(current)
        }

        val now = SystemClock.uptimeMillis()
        val before = position ?: current.position
        val after = current.position
        val aimedAt = target ?: dispatchingCell
        val adjacent = aimedAt?.takeIf { manhattan(before, it) == 1 }
        if (before != after) {
            if (action == Action.MOVED) {
                direction = direction.toward(before, after)
                val prior = playerAt(before, now)
                val from = before.center()
                // Keep repeated input close to the already committed game position.
                val start = if (abs(prior.x - from.x) + abs(prior.y - from.y) <= TILE) prior else from
                foot = 1 - foot
                movement = Movement(start, now, current.stepMillis)
                swing = null
            } else {
                movement = null
            }
        }

        if (action == Action.HIT || action == Action.BROKEN || action == Action.QUIZ) {
            val struck = adjacent
                ?: nearbyTiles.entries.firstOrNull { (cell, tile) ->
                    action == Action.BROKEN && tile.symbol != current.tileAt(cell) ||
                        action == Action.HIT && tile.hp != current.hpAt(cell)
                }?.key
                ?: before.offset(direction.dx, direction.dy)
            direction = direction.toward(before, struck)
            swing = Swing(now, direction)
            val symbol = nearbyTiles[struck]?.symbol ?: current.tileAt(struck)
            val color = symbol?.let { current.content.ores[it] }?.frame?.let { oreColors.getOrNull(it) }
                ?: if (symbol == 'd') 0xffbd8754.toInt() else 0xffa297a7.toInt()
            impact = Impact(struck, now + IMPACT_DELAY, color, action == Action.BROKEN)
        } else if (adjacent != null && (action == Action.SHOP || action == Action.NONE)) {
            direction = direction.toward(before, adjacent)
        }

        position = after
        cacheAdjacentTiles(current)
        val description = "${current.course.label} 코스, ${current.locationName} 지도. 바닥을 눌러 이동하고, 광맥이나 입구를 눌러 행동하세요."
        if (contentDescription != description) contentDescription = description
        invalidate()
    }

    private fun resetScene(current: Game?) {
        sceneMine = current?.mineIndex
        sceneVillage = current?.villageIndex
        sceneCourse = current?.course
        position = current?.position
        movement = null
        swing = null
        impact = null
        viewport = null
        destination = null
        direction = Direction.UP
        foot = 0
        cancelTouch()
        nearbyTiles.clear()
        if (current == null) {
            stratum = 0
            contentDescription = "광부 지도"
            invalidate()
            return
        }
        val rows = current.currentMine?.rows.orEmpty()
        var deepest = 0
        for (row in rows) for (symbol in row) {
            deepest = maxOf(deepest, current.content.ores[symbol]?.frame ?: 0)
        }
        stratum = deepest.coerceIn(0, 5) * 4
        cacheAdjacentTiles(current)
    }

    private fun cacheAdjacentTiles(current: Game) {
        nearbyTiles.clear()
        val center = current.position
        for (side in Direction.entries) {
            val cell = center.offset(side.dx, side.dy)
            current.tileAt(cell)?.let { nearbyTiles[cell] = TileSnapshot(it, current.hpAt(cell)) }
        }
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        viewport = null
        cancelTouch()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val current = game
        val village = current?.mineIndex == null
        canvas.drawColor(if (village) VILLAGE_BORDER else CAVE_DARK)
        if (current == null || width == 0 || height == 0 || current.width <= 0 || current.height <= 0) return

        val now = SystemClock.uptimeMillis()
        if (movement?.finished(now) == true) movement = null
        if (swing?.finished(now) == true) swing = null
        if (impact?.finished(now) == true) impact = null
        val player = playerAt(current.position, now)
        val view = Viewport.create(width, height, current.width, current.height, player)
        viewport = view
        tapAreas.clear()
        val saved = canvas.save()
        canvas.translate(view.left, view.top)
        canvas.scale(view.scale, view.scale)

        for (y in view.firstY until view.endY) for (x in view.firstX until view.endX) {
            val cell = Cell(x, y)
            val symbol = current.tileAt(cell) ?: continue
            if (village) drawYardTile(canvas, current, cell, symbol)
            else drawCaveTile(canvas, current, cell, symbol)
        }

        // Buildings can extend over neighboring cells, so render them after the ground.
        if (village) {
            drawYardOutskirts(canvas, view)
            for (y in maxOf(0, view.firstY - 1) until minOf(current.height, view.endY + 2)) {
                for (x in maxOf(0, view.firstX - 1) until minOf(current.width, view.endX + 1)) {
                    val cell = Cell(x, y)
                    val symbol = current.tileAt(cell) ?: continue
                    when (symbol) {
                        'H' -> drawShop(canvas, cell)
                        'L', 'N' -> drawTravelSign(canvas, cell, symbol == 'N', current.canTravelEast)
                        in '1'..'5' -> {
                            val index = current.villageMineIndices.first + (symbol - '1')
                            val mine = current.mines[index]
                            drawGate(canvas, cell, (index + 1).toString(), mine.name, current.mineStatus(index))
                        }
                    }
                }
            }
        }

        destination?.let { drawDestination(canvas, it) }
        drawPlayer(canvas, current, player, now)
        impact?.let { drawImpact(canvas, it, now) }
        canvas.restoreToCount(saved)
        if (movement != null || swing != null || impact != null) postInvalidateOnAnimation()
    }

    private fun drawCaveTile(canvas: Canvas, current: Game, cell: Cell, symbol: Char) {
        val x = cell.x * TILE
        val y = cell.y * TILE
        val nearby = manhattan(current.position, cell) <= 1
        if (!nearby && symbol != '#' && !current.isSeen(cell)) {
            fill(canvas, CAVE_DARK, x, y, TILE, TILE)
            val seed = cell.x * 7 + cell.y * 13
            fill(canvas, 0xff191620.toInt(), x + 1 + seed % 11, y + 3 + seed % 9, 2, 1)
            return
        }

        val floorFrame = stratum + (cell.x + cell.y) % 2
        if (!surfaces.draw(canvas, floorFrame, x, y)) fill(canvas, 0xff383044.toInt(), x, y, TILE, TILE)
        val ore = current.content.ores[symbol]
        when {
            ore != null -> {
                val sheet = if (ore.frame < 6) ores else deep
                val frame = if (ore.frame < 6) ore.frame else ore.frame - 6
                if (!sheet.draw(canvas, frame, x, y)) {
                    val color = oreColors.getOrElse(ore.frame) { 0xffdcb178.toInt() }
                    fill(canvas, color, x + 4, y + 4, 8, 8)
                }
            }
            symbol == '#' || symbol == 'r' -> {
                val wall = symbol == '#'
                if (!surfaces.draw(canvas, stratum + if (wall) 3 else 2, x, y)) {
                    val frame = if (wall) 19 else 20
                    if (!tiles.draw(canvas, frame, x, y)) fill(canvas, 0xff575265.toInt(), x, y, TILE, TILE)
                }
            }
            symbol == 'd' -> {
                if (!earth.draw(canvas, (cell.y * current.width + cell.x) % 2, x, y)) {
                    fill(canvas, 0xff825438.toInt(), x, y, TILE, TILE)
                }
            }
            symbol == 'S' -> tiles.draw(canvas, 17, x, y)
            symbol in "qbv" -> deep.draw(canvas, 2 + "qbv".indexOf(symbol), x, y)
        }

        val durability = rockDurability(symbol)
        val hp = current.hpAt(cell)
        val damageHp = hp?.takeIf { it in 1 until durability }
        if (damageHp != null) tiles.draw(canvas, if (damageHp <= durability / 2) 26 else 25, x, y)
        if (!nearby) fill(canvas, if (symbol == '#') WALL_SHADE else SEEN_SHADE, x, y, TILE, TILE)
        if (nearby && damageHp != null) {
            drawSign(canvas, damageHp.toString(), x + 12, y + 3, 0xff301f1d.toInt(), 0xffbf946d.toInt(), 4.5f)
        }
        if (symbol == 'S') drawSign(canvas, "출구", x + 8, y + 13, 0xff422d26.toInt(), GOLD, 5.5f, cell)
    }

    private fun drawYardOutskirts(canvas: Canvas, view: Viewport) {
        val top = floor(-view.top / view.scale / TILE).toInt()
        val bottom = ceil((view.height - view.top) / view.scale / TILE).toInt()
        for (row in top until bottom) {
            if (row in 0 until view.rows) continue
            for (column in view.firstX until view.endX) {
                val seed = (column * 37 xor row * 73) and 15
                val x = column * TILE
                val y = row * TILE
                if (seed >= 5) {
                    val center = x + 5 + seed % 5
                    fill(canvas, 0xff17241c.toInt(), center - 5, y + 11, 11, 3)
                    fill(canvas, 0xff3c3929.toInt(), center, y + 8, 2, 5)
                    fill(canvas, 0xff263b2c.toInt(), center - 4, y + 7, 9, 4)
                    fill(canvas, 0xff304735.toInt(), center - 3, y + 5, 7, 3)
                    fill(canvas, 0xff3b5438.toInt(), center - 1, y + 2, 3, 4)
                } else {
                    fill(canvas, 0xff2d4030.toInt(), x + seed + 2, y + 9, 2, 1)
                    fill(canvas, 0xff26372b.toInt(), x + 10, y + 5 + seed, 2, 1)
                }
            }
        }
    }

    private fun drawYardTile(canvas: Canvas, current: Game, cell: Cell, symbol: Char) {
        val x = cell.x * TILE
        val y = cell.y * TILE
        val seed = cell.x * 17 + cell.y * 31
        if (symbol == '#') {
            fill(canvas, 0xff243027.toInt(), x, y, TILE, TILE)
            fill(canvas, 0xff38463a.toInt(), x + 1, y + 1, 14, 10)
            fill(canvas, 0xff485749.toInt(), x + 2, y + 2, 9, 3)
            fill(canvas, 0xff506044.toInt(), x + 3 + seed % 5, y + 6, 6, 3)
            fill(canvas, 0xff2e382e.toInt(), x + 4, y + 12, 11, 3)
            return
        }

        fill(canvas, if (seed % 2 == 0) 0xff2b422e.toInt() else 0xff2b432e.toInt(), x, y, TILE, TILE)
        fill(canvas, 0xff4b6540.toInt(), x + seed % 5, y + 2, 2, 1)
        fill(canvas, 0xff526c42.toInt(), x + 13, y + 9 + seed % 4, 1, 3)
        val west = current.tileAt(cell.offset(-1, 0)).isYardPath()
        val east = current.tileAt(cell.offset(1, 0)).isYardPath()
        val north = current.tileAt(cell.offset(0, -1)).isYardPath()
        val south = current.tileAt(cell.offset(0, 1)).isYardPath()
        val left = if (west) 0 else 3
        val right = if (east) TILE else 13
        val top = if (north) 0 else 3
        val bottom = if (south) TILE else 13
        fill(canvas, 0xff574b36.toInt(), x + left, y + 3, right - left, 10)
        fill(canvas, 0xff574b36.toInt(), x + 3, y + top, 10, bottom - top)
        fill(canvas, 0xff716048.toInt(), x + left, y + 5, right - left, 6)
        fill(canvas, 0xff716048.toInt(), x + 5, y + top, 6, bottom - top)
        fill(canvas, 0xff998161.toInt(), x + 5 + seed % 5, y + 6, 2, 1)
        fill(canvas, 0xff5a4d3c.toInt(), x + 6, y + 9 + seed % 2, 2, 1)
    }

    private fun drawShop(canvas: Canvas, cell: Cell) {
        val x = cell.x * TILE + 8
        val y = cell.y * TILE + 8
        tapAreas.add(TapArea(cell, x - 14, y - 19, x + 15, y + 5))
        fill(canvas, 0xff203125.toInt(), x - 14, y - 8, 29, 14)
        fill(canvas, 0xff593f30.toInt(), x - 12, y - 10, 24, 14)
        fill(canvas, 0xff996b48.toInt(), x - 10, y - 9, 20, 11)
        fill(canvas, 0xff784e38.toInt(), x - 11, y - 3, 22, 1)
        fill(canvas, 0xff784e38.toInt(), x - 11, y + 1, 22, 1)
        fill(canvas, 0xffa26747.toInt(), x - 7, y - 19, 14, 3)
        fill(canvas, 0xffa95d42.toInt(), x - 11, y - 16, 22, 3)
        fill(canvas, 0xff8e4936.toInt(), x - 14, y - 13, 28, 4)
        fill(canvas, 0xff5b3429.toInt(), x - 15, y - 9, 30, 2)
        fill(canvas, 0xffdc9d61.toInt(), x - 10, y - 14, 20, 1)
        fill(canvas, 0xff533829.toInt(), x - 4, y - 5, 8, 9)
        fill(canvas, 0xff251e19.toInt(), x - 2, y - 4, 4, 8)
        fill(canvas, 0xffd6a965.toInt(), x - 4, y + 4, 8, 1)
        for (offset in shopWindows) {
            fill(canvas, 0xffefbe73.toInt(), x + offset, y - 5, 4, 4)
            fill(canvas, 0xff795336.toInt(), x + offset + 2, y - 5, 1, 4)
        }
        drawSign(canvas, "광석 상점", x, y - 21, 0xff472f23.toInt(), GOLD, 5.5f, cell)
    }

    private fun drawTravelSign(canvas: Canvas, cell: Cell, east: Boolean, eastOpen: Boolean) {
        val x = cell.x * TILE + 8
        val y = cell.y * TILE + 8
        val label = when {
            !east -> "← 이전 마을"
            eastOpen -> "다음 마을 →"
            else -> "다음 마을 잠김"
        }
        drawSign(canvas, label, x + if (east) -18 else 18, y + 19, 0xff342921.toInt(), GOLD, 5f, cell)
        drawSign(canvas, if (east) "→" else "←", x, y, 0xff342921.toInt(), GOLD, 6f, cell)
    }

    private fun drawGate(canvas: Canvas, cell: Cell, number: String, name: String, status: MineStatus) {
        val x = cell.x * TILE + 8
        val y = cell.y * TILE + 8
        tapAreas.add(TapArea(cell, x - 11, y - 15, x + 11, y + 5))
        fill(canvas, 0xff25262b.toInt(), x - 11, y - 10, 22, 14)
        fill(canvas, 0xff4e4d51.toInt(), x - 10, y - 12, 20, 13)
        fill(canvas, 0xff686461.toInt(), x - 7, y - 14, 14, 3)
        fill(canvas, 0xff79716b.toInt(), x - 9, y - 9, 4, 3)
        fill(canvas, 0xff5e5a57.toInt(), x + 6, y - 8, 4, 3)
        fill(canvas, 0xff130f16.toInt(), x - 5, y - 5, 10, 9)
        fill(canvas, 0xffaa7c4f.toInt(), x - 6, y - 6, 12, 2)
        fill(canvas, 0xff80573a.toInt(), x - 6, y - 4, 2, 8)
        fill(canvas, 0xff80573a.toInt(), x + 4, y - 4, 2, 8)
        if (status == MineStatus.LOCKED) {
            fill(canvas, 0xff583f35.toInt(), x - 4, y - 4, 8, 8)
            fill(canvas, 0xff986440.toInt(), x - 4, y - 2, 8, 1)
            fill(canvas, 0xff986440.toInt(), x - 4, y + 1, 8, 1)
            fill(canvas, GOLD, x - 1, y - 1, 2, 2)
        } else {
            fill(canvas, 0xffe7ad69.toInt(), x - 8, y - 3, 1, 3)
            fill(canvas, 0xffe7ad69.toInt(), x + 7, y - 3, 1, 3)
        }
        fill(canvas, 0xff595044.toInt(), x - 4, y + 4, 8, 1)
        fill(canvas, 0xff595044.toInt(), x - 4, y + 7, 8, 1)
        fill(canvas, 0xff9c856e.toInt(), x - 3, y + 3, 1, 6)
        fill(canvas, 0xff9c856e.toInt(), x + 2, y + 3, 1, 6)
        val background = when (status) {
            MineStatus.LOCKED -> 0xff502d28.toInt()
            MineStatus.OPEN -> 0xff493826.toInt()
            MineStatus.CLEARED -> 0xff34482d.toInt()
        }
        val border = if (status == MineStatus.CLEARED) 0xffc4d589.toInt() else GOLD
        drawSign(canvas, name, x, y - 23, 0xff342921.toInt(), border, 5.5f, cell)
        drawSign(canvas, number, x, y - 11, background, border, 6.5f, cell)
    }

    private fun drawSign(
        canvas: Canvas,
        label: String,
        x: Int,
        y: Int,
        background: Int,
        border: Int,
        size: Float,
        target: Cell? = null,
    ) {
        text.textSize = size
        val across = ceil(text.measureText(label)).toInt() + 6
        val tall = ceil(size).toInt() + 4
        val left = x - across / 2
        val top = y - tall / 2
        if (target != null) tapAreas.add(TapArea(target, left, top, left + across, top + tall))
        fill(canvas, 0x99130f13.toInt(), left, top + 2, across, tall)
        fill(canvas, border, left, top, across, tall)
        fill(canvas, background, left + 1, top + 1, across - 2, tall - 2)
        text.color = 0xffffe6b4.toInt()
        canvas.drawText(label, x.toFloat(), y - (text.ascent() + text.descent()) / 2, text)
    }

    private fun drawDestination(canvas: Canvas, cell: Cell) {
        val x = cell.x * TILE
        val y = cell.y * TILE
        fill(canvas, GOLD, x + 1, y + 1, 14, 1)
        fill(canvas, GOLD, x + 1, y + 14, 14, 1)
        fill(canvas, GOLD, x + 1, y + 2, 1, 12)
        fill(canvas, GOLD, x + 14, y + 2, 1, 12)
    }

    private fun drawPlayer(canvas: Canvas, current: Game, point: Point, now: Long) {
        val x = point.x.roundToInt()
        val feet = point.y.roundToInt() + 6
        val strike = swing
        val facing = strike?.direction ?: direction
        val pose = strike?.pose(now) ?: movement?.pose(now, foot) ?: 0
        val frame = facing.row * 3 + pose
        val sheet = if (strike != null) pick else walk
        val wear = if (strike != null) pickWear else walkWear
        fill(canvas, 0x68120e13, x - 7, feet, 14, 3)
        fill(canvas, 0x6d120e13, x - 5, feet + 1, 10, 3)
        if (!sheet.draw(canvas, frame, x - 12, feet - 21)) {
            fill(canvas, 0xff30253c.toInt(), x - 5, feet - 13, 10, 14)
            fill(canvas, GOLD, x - 4, feet - 13, 8, 4)
            fill(canvas, 0xffdca47a.toInt(), x - 3, feet - 9, 6, 3)
            fill(canvas, 0xffb9563e.toInt(), x - 4, feet - 6, 8, 5)
        }
        wear.draw(canvas, (current.toolGrade - 1) * 12 + frame, x - 12, feet - 21)
        drawBoots(canvas, x - 12, feet - 21, current.bootGrade, pose, facing)
        val hammer = pickColors.getOrElse(current.toolGrade - 1) { pickColors[0] }
        if (strike == null || pose == 0) drawTool(canvas, x, feet, hammer, facing)
        else drawStrikeHead(canvas, x, feet, pose, hammer, facing)
    }

    private fun drawBoots(canvas: Canvas, x: Int, y: Int, grade: Int, pose: Int, facing: Direction) {
        val colors = bootColors.getOrElse(grade - 1) { bootColors[0] }
        val top = if (grade >= 4) 19 else 20
        val front = if (facing == Direction.LEFT) pose == 2 else pose == 1
        val frontOffset = if (front) 8 else 13
        for (offset in bootOffsets) {
            fill(canvas, colors[0], x + offset, y + top, 4, 22 - top)
            fill(canvas, colors[2], x + offset, y + 22, 4, 1)
            val heel = if (pose != 0 && offset == frontOffset) 21 else 20
            fill(canvas, colors[1], x + offset + 1, y + heel, if (grade >= 3) 3 else 2, 1)
            if (grade == 5) fill(canvas, colors[1], x + offset + 1, y + 19, 1, 1)
        }
    }

    private fun drawTool(canvas: Canvas, x: Int, y: Int, colors: IntArray, facing: Direction) {
        val left = facing == Direction.LEFT
        val toolX = x + if (left) -14 else 4
        val toolY = y - 17
        fun mark(color: Int, dx: Int, dy: Int, w: Int, h: Int) {
            fill(canvas, color, toolX + if (left) 11 - dx - w else dx, toolY + dy, w, h)
        }
        for (index in 0..7) {
            mark(colors[0], 1 + index / 2, 12 - index, 3, 1)
            mark(colors[3], 2 + index / 2, 12 - index, 1, 1)
        }
        mark(colors[0], 1, 4, 3, 2)
        mark(colors[0], 3, 2, 6, 5)
        mark(colors[0], 8, 4, 3, 4)
        mark(colors[1], 2, 4, 3, 1)
        mark(colors[1], 4, 3, 5, 3)
        mark(colors[1], 8, 5, 2, 2)
        mark(colors[2], 5, 3, 3, 1)
    }

    private fun drawStrikeHead(canvas: Canvas, x: Int, y: Int, pose: Int, colors: IntArray, facing: Direction) {
        val head = if (pose == 1) swingRaised else swingContact
        for (index in head.indices) {
            val location = head[index]
            val column = location % MINER
            val row = location / MINER
            val dx = if (facing == Direction.LEFT) MINER - 1 - column else column
            val light = index == 0 || pose == 2 && index == 1
            fill(canvas, if (light) colors[2] else colors[1], x + dx - 12, y + row - 21, 1, 1)
        }
    }

    private fun drawImpact(canvas: Canvas, debris: Impact, now: Long) {
        if (now < debris.start) return
        val t = (now - debris.start) / 230f
        val alpha = ((1f - t) * 255).roundToInt().coerceIn(0, 255) shl 24
        val x = debris.cell.x * TILE + 8
        val y = debris.cell.y * TILE + 8
        val count = if (debris.broken) 7 else 5
        for (index in 0 until count) {
            val dx = (index * 7 + 3) % 19 - 9
            val dy = (index * 5 + 9) % 14 - 12
            val shade = if (index % 3 == 0) 0xfff7d39a.toInt() else debris.color
            val size = if (index % 3 == 0) 1 else 2
            val offsetY = dy * t + 7 * t * t
            fill(canvas, (shade and 0xffffff) or alpha, x + (dx * t).roundToInt(), y + offsetY.roundToInt(), size, size)
        }
    }

    private fun playerAt(cell: Cell, now: Long): Point {
        val end = cell.center()
        val step = movement ?: return end
        val t = step.progress(now)
        return Point(step.from.x + (end.x - step.from.x) * t, step.from.y + (end.y - step.from.y) * t)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!isEnabled || onTileTap == null) {
            cancelTouch()
            return super.onTouchEvent(event)
        }
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                val view = viewport ?: return false
                val x = (event.x - view.left) / view.scale
                val y = (event.y - view.top) / view.scale
                touchCell = tapAreas.lastOrNull { it.contains(x, y) }?.target
                    ?: view.cellAt(event.x, event.y) ?: return false
                touchId = event.getPointerId(0)
                touchX = event.x
                touchY = event.y
                isPressed = true
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                val index = event.findPointerIndex(touchId)
                if (index >= 0 && outsideTouchSlop(event.getX(index), event.getY(index))) cancelTouch()
            }
            MotionEvent.ACTION_CANCEL, MotionEvent.ACTION_POINTER_DOWN -> cancelTouch()
            MotionEvent.ACTION_UP -> {
                if (touchId == event.getPointerId(event.actionIndex) && !outsideTouchSlop(event.x, event.y)) {
                    clickCell = touchCell
                    if (clickCell != null) performClick()
                }
                cancelTouch()
            }
        }
        return true
    }

    override fun performClick(): Boolean {
        val handled = super.performClick()
        if (!isEnabled) return handled
        val callback = onTileTap ?: return handled
        val cell = clickCell ?: game?.position?.offset(direction.dx, direction.dy) ?: return handled
        clickCell = null
        dispatchingCell = cell
        try {
            callback(cell)
        } finally {
            dispatchingCell = null
        }
        return true
    }

    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        Direction.entries.forEach { info.addAction(it.accessibilityAction) }
    }

    override fun performAccessibilityAction(action: Int, arguments: Bundle?): Boolean {
        val side = Direction.entries.firstOrNull { it.accessibilityAction.id == action }
        return (side != null && pressDirection(side)) || super.performAccessibilityAction(action, arguments)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        val side = Direction.entries.firstOrNull { it.keyCode == keyCode }
        return (side != null && pressDirection(side)) || super.onKeyDown(keyCode, event)
    }

    private fun pressDirection(side: Direction): Boolean {
        val current = game ?: return false
        val callback = onTileTap ?: return false
        callback(current.position.offset(side.dx, side.dy))
        return true
    }

    private fun cancelTouch() {
        touchId = INVALID_POINTER
        touchCell = null
        clickCell = null
        isPressed = false
    }

    private fun outsideTouchSlop(x: Float, y: Float): Boolean =
        abs(x - touchX) > touchSlop || abs(y - touchY) > touchSlop

    private fun fill(canvas: Canvas, color: Int, x: Int, y: Int, w: Int, h: Int) {
        pixel.color = color
        canvas.drawRect(x.toFloat(), y.toFloat(), (x + w).toFloat(), (y + h).toFloat(), pixel)
    }

    private inner class Sheet(file: String, private val size: Int) {
        private val bitmap = try {
            context.assets.open("art/$file").use { BitmapFactory.decodeStream(it) }
        } catch (_: IOException) {
            null
        }
        private val columns = (bitmap?.width ?: 0) / size
        private val frames = columns * ((bitmap?.height ?: 0) / size)

        fun draw(canvas: Canvas, frame: Int, x: Int, y: Int): Boolean {
            val image = bitmap ?: return false
            if (frame !in 0 until frames) return false
            val sx = frame % columns * size
            val sy = frame / columns * size
            source.set(sx, sy, sx + size, sy + size)
            spriteBounds.set(x.toFloat(), y.toFloat(), (x + size).toFloat(), (y + size).toFloat())
            canvas.drawBitmap(image, source, spriteBounds, sprite)
            return true
        }
    }

    private enum class Direction(
        val row: Int, val dx: Int, val dy: Int, val keyCode: Int, action: AccessibilityAction, label: String,
    ) {
        DOWN(0, 0, 1, KeyEvent.KEYCODE_DPAD_DOWN, AccessibilityAction.ACTION_SCROLL_DOWN, "아래쪽 타일"),
        LEFT(1, -1, 0, KeyEvent.KEYCODE_DPAD_LEFT, AccessibilityAction.ACTION_SCROLL_LEFT, "왼쪽 타일"),
        RIGHT(2, 1, 0, KeyEvent.KEYCODE_DPAD_RIGHT, AccessibilityAction.ACTION_SCROLL_RIGHT, "오른쪽 타일"),
        UP(3, 0, -1, KeyEvent.KEYCODE_DPAD_UP, AccessibilityAction.ACTION_SCROLL_UP, "위쪽 타일");

        val accessibilityAction = AccessibilityAction(action.id, label)

        fun toward(from: Cell, to: Cell): Direction {
            val x = to.x - from.x
            val y = to.y - from.y
            return when {
                x == 0 && y == 0 -> this
                abs(x) >= abs(y) -> if (x > 0) RIGHT else LEFT
                y > 0 -> DOWN
                else -> UP
            }
        }
    }

    private data class Point(val x: Float, val y: Float)
    private data class TileSnapshot(val symbol: Char, val hp: Int?)
    private data class TapArea(val target: Cell, val left: Int, val top: Int, val right: Int, val bottom: Int) {
        fun contains(x: Float, y: Float) = x >= left && x < right && y >= top && y < bottom
    }

    private data class Movement(val from: Point, val start: Long, val duration: Long) {
        fun progress(now: Long): Float = ((now - start).toFloat() / duration).coerceIn(0f, 1f)
        fun finished(now: Long) = now - start >= duration
        fun pose(now: Long, foot: Int) = if (progress(now) in 0.25f..0.85f) foot + 1 else 0
    }

    private data class Swing(val start: Long, val direction: Direction) {
        fun finished(now: Long) = now - start >= 207
        fun pose(now: Long): Int {
            val elapsed = now - start
            return when {
                elapsed < 34 -> 0
                elapsed < IMPACT_DELAY -> 1
                elapsed < 146 -> 2
                else -> 0
            }
        }
    }

    private data class Impact(val cell: Cell, val start: Long, val color: Int, val broken: Boolean) {
        fun finished(now: Long) = now - start >= 230
    }

    private data class Viewport(
        val left: Float, val top: Float, val scale: Float,
        val columns: Int, val rows: Int, val width: Int, val height: Int,
    ) {
        val firstX = floor(-left / scale / TILE).toInt().coerceIn(0, columns)
        val firstY = floor(-top / scale / TILE).toInt().coerceIn(0, rows)
        val endX = ceil((width - left) / scale / TILE).toInt().coerceIn(0, columns)
        val endY = ceil((height - top) / scale / TILE).toInt().coerceIn(0, rows)

        fun cellAt(x: Float, y: Float): Cell? {
            if (x < 0 || x >= width || y < 0 || y >= height) return null
            val column = floor((x - left) / scale / TILE).toInt()
            val row = floor((y - top) / scale / TILE).toInt()
            return if (column in 0 until columns && row in 0 until rows) Cell(column, row) else null
        }

        companion object {
            fun create(width: Int, height: Int, columns: Int, rows: Int, player: Point): Viewport {
                val scale = minOf(width / (9f * TILE), height / (6f * TILE))
                fun offset(size: Int, count: Int, center: Float): Float {
                    val mapSize = count * TILE * scale
                    val position = if (mapSize <= size) (size - mapSize) / 2
                    else (size / 2f - center * scale).coerceIn(size - mapSize, 0f)
                    return position.roundToInt().toFloat()
                }
                return Viewport(offset(width, columns, player.x), offset(height, rows, player.y),
                    scale, columns, rows, width, height)
            }
        }
    }

    private companion object {
        const val TILE = 16
        const val MINER = 24
        const val INVALID_POINTER = -1
        const val IMPACT_DELAY = 85L
        val CAVE_DARK = 0xff121017.toInt()
        val VILLAGE_BORDER = 0xff1b2921.toInt()
        val WALL_SHADE = 0x61121017
        val SEEN_SHADE = 0x47121017
        val GOLD = 0xffd4a569.toInt()

        val oreColors = colors(0xed9b5c, 0xb6d6e1, 0xe0e4f1, 0xffd467, 0xbfa4fc, 0xa38fcf, 0x75f5a6, 0xa8efff)
        val bootColors = arrayOf(
            colors(0x644455, 0x9d6f75, 0x302237), colors(0xa97044, 0xedbb79, 0x513626),
            colors(0x789aab, 0xd5edf0, 0x334759), colors(0x467f74, 0xb9e9bc, 0x183f40),
            colors(0x8157b2, 0xffe2a0, 0x3b2958),
        )
        val pickColors = arrayOf(
            colors(0x4b372c, 0xab7850, 0xe2af75, 0xae7442), colors(0x263847, 0x89b6c9, 0xe4f7ff, 0x806450),
            colors(0x383d56, 0xadafc9, 0xf2efff, 0x786155), colors(0x533725, 0xdfa531, 0xfff2a4, 0x896141),
            colors(0x463269, 0xa989e8, 0xf0ddff, 0x76628e), colors(0x20182e, 0x685582, 0xd7b3f3, 0x79635b),
            colors(0x173e30, 0x4abe78, 0xc6ffda, 0x79635b), colors(0x214859, 0x67cedf, 0xe3ffff, 0x79635b),
        )
        val shopWindows = intArrayOf(-9, 5)
        val bootOffsets = intArrayOf(8, 13)
        val swingRaised = intArrayOf(139, 140, 161, 162, 165, 166, 184, 191, 215)
        val swingContact = intArrayOf(358, 407, 309, 334, 382, 406, 430, 453, 477)

        fun colors(vararg rgb: Int) = IntArray(rgb.size) { rgb[it] or (0xff shl 24) }

        fun Char?.isYardPath() = this != null && this in ".HLN12345"

        fun rockDurability(symbol: Char): Int = when (symbol) {
            'd' -> 2
            'r' -> 3
            'q' -> 9
            'b' -> 14
            'v' -> 18
            else -> 0
        }

        fun Cell.center() = Point(x * TILE + TILE / 2f, y * TILE + TILE / 2f)

        fun manhattan(a: Cell, b: Cell) = abs(a.x - b.x) + abs(a.y - b.y)
    }
}
