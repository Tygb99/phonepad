package com.tygb99.phonepad

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class PointerMoveAccumulatorTest {
    private fun drain(moves: PointerMoveAccumulator): List<Pair<Int, Int>> {
        val sent = mutableListOf<Pair<Int, Int>>()
        while (true) {
            val next = moves.next() ?: break
            moves.sent(next.first, next.second)
            sent += next
        }
        return sent
    }

    @Test
    fun slowStrokeBelowOneCountPerMoveStillMoves() {
        val moves = PointerMoveAccumulator(1.55f)
        val sent = (1..10).flatMap {
            moves.add(0.25f, 0f)
            drain(moves)
        }
        assertEquals(3, sent.sumOf { it.first })
    }

    @Test
    fun pendingHalfCountIsNotSentBackAndForth() {
        val moves = PointerMoveAccumulator(1f)
        moves.add(1.5f, -1.5f)
        assertEquals(listOf(1 to -1), drain(moves))
        assertNull(moves.next())
        moves.add(0.4f, -0.4f)
        assertNull(moves.next())
    }

    @Test
    fun largeMoveIsSplitInsteadOfClipped() {
        val moves = PointerMoveAccumulator(1f)
        moves.add(300f, 0f)
        assertEquals(listOf(127 to 0, 127 to 0, 46 to 0), drain(moves))
    }

    @Test
    fun unsentCountsWaitForTheNextReport() {
        val moves = PointerMoveAccumulator(1f)
        moves.add(5f, 0f)
        assertEquals(5 to 0, moves.next())
        moves.add(2f, 0f)
        assertEquals(listOf(7 to 0), drain(moves))
    }
}
