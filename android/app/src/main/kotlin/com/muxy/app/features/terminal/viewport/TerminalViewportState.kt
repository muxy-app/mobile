package com.muxy.app.features.terminal.viewport

import androidx.compose.ui.geometry.Rect
import kotlin.math.abs

class TerminalViewportState {
    var keyboardOffset: Float = 0f
        private set

    var viewportOffset: Float = 0f
        private set

    private var followsCursor = false
    private var bottomPlacement: BottomPlacement? = null

    val needsCursorPlacement: Boolean
        get() = followsCursor && keyboardOffset > 0f

    fun updateKeyboardOffset(
        offset: Float,
        isAtBottom: Boolean = false,
        targetOffset: Float = offset,
    ) {
        val previousKeyboardOffset = keyboardOffset
        val wasAboveKeyboard = previousKeyboardOffset > 0f && abs(viewportOffset - previousKeyboardOffset) <= HALF_PIXEL
        keyboardOffset = maxOf(0f, offset)
        if (keyboardOffset <= 0f) {
            viewportOffset = 0f
            stopFollowingCursor()
            return
        }
        if (previousKeyboardOffset == 0f) followCursor()
        bottomPlacement =
            if (isAtBottom && followsCursor) {
                bottomPlacement?.takeIf { it.tracks(keyboardOffset, targetOffset) }
                    ?: BottomPlacement(previousKeyboardOffset, viewportOffset, targetOffset, wasAboveKeyboard)
            } else {
                null
            }
        val raisedOffset = if (wasAboveKeyboard && (isAtBottom || !followsCursor)) keyboardOffset else viewportOffset
        viewportOffset = minOf(raisedOffset, keyboardOffset)
    }

    fun placeCursor(
        frame: Rect?,
        viewportHeight: Float,
    ) {
        if (!needsCursorPlacement || frame == null || viewportHeight <= 0f) return
        viewportOffset = minOf(viewportOffset, keyboardOffset)
        if (frame.bottom <= 0f || frame.top >= viewportHeight) return
        bottomPlacement?.let { placement ->
            viewportOffset = placement.offsetAt(keyboardOffset, frame, viewportHeight)
            if (placement.finishedAt(keyboardOffset)) bottomPlacement = null
        }
        viewportOffset = revealingOffset(frame, viewportOffset, viewportHeight - keyboardOffset, keyboardOffset)
    }

    fun followCursor() {
        followsCursor = true
    }

    fun stopFollowingCursor() {
        followsCursor = false
        bottomPlacement = null
    }

    fun consume(delta: Float): Float {
        if (delta == 0f) return delta
        stopFollowingCursor()
        if (keyboardOffset <= 0f) return delta
        val nextOffset = (viewportOffset + delta).coerceIn(0f, keyboardOffset)
        val consumed = nextOffset - viewportOffset
        if (consumed == 0f) return delta
        viewportOffset = nextOffset
        return delta - consumed
    }

    private class BottomPlacement(
        private val startHeight: Float,
        private val startOffset: Float,
        private val targetHeight: Float,
        private val anchored: Boolean,
    ) {
        private var targetOffset: Float? = null

        fun tracks(
            height: Float,
            target: Float,
        ): Boolean =
            (target == startHeight || target == targetHeight) &&
                height in minOf(startHeight, targetHeight)..maxOf(startHeight, targetHeight)

        fun finishedAt(height: Float): Boolean = height == startHeight || height == targetHeight

        fun offsetAt(
            height: Float,
            frame: Rect,
            viewportHeight: Float,
        ): Float {
            val end = targetOffset ?: destination(frame, viewportHeight).also { targetOffset = it }
            if (targetHeight == startHeight) return end
            val progress = ((height - startHeight) / (targetHeight - startHeight)).coerceIn(0f, 1f)
            return startOffset + (end - startOffset) * progress
        }

        private fun destination(
            frame: Rect,
            viewportHeight: Float,
        ): Float {
            val covered = frame.bottom - startOffset > viewportHeight - targetHeight
            if (anchored || covered) return frame.top.coerceIn(0f, targetHeight)
            return minOf(startOffset, targetHeight)
        }
    }

    companion object {
        private const val HALF_PIXEL = 0.5f

        fun revealingOffset(
            frame: Rect,
            current: Float,
            visibleHeight: Float,
            limit: Float,
        ): Float {
            val clearingKeyboard = maxOf(current, frame.bottom - visibleHeight)
            val showingTop = minOf(clearingKeyboard, frame.top)
            return showingTop.coerceIn(0f, limit)
        }
    }
}
