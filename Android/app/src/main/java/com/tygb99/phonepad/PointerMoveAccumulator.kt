package com.tygb99.phonepad

/**
 * Turns float touch deltas into whole HID mouse counts and keeps the fraction for the next move.
 *
 * Rounding every move on its own dropped slow strokes (under 0.32 px per event at scale 1.55 sent
 * nothing) and doubled others, so the fraction now carries over (iOS #13). Only whole counts leave,
 * cut toward zero: rounding to nearest would turn a pending 0.5 into +1, the left -0.5 into -1 and
 * shake the cursor forever (iOS #17). A count is removed only after its report was sent.
 */
class PointerMoveAccumulator(private val scale: Float) {
    private var pendingX = 0f
    private var pendingY = 0f

    fun reset() {
        pendingX = 0f
        pendingY = 0f
    }

    fun add(dx: Float, dy: Float) {
        pendingX += dx * scale
        pendingY += dy * scale
    }

    fun next(): Pair<Int, Int>? {
        val x = pendingX.toInt().coerceIn(-MAX_COUNTS, MAX_COUNTS)
        val y = pendingY.toInt().coerceIn(-MAX_COUNTS, MAX_COUNTS)
        return if (x == 0 && y == 0) null else x to y
    }

    fun sent(x: Int, y: Int) {
        pendingX -= x
        pendingY -= y
    }

    private companion object {
        const val MAX_COUNTS = 127
    }
}
