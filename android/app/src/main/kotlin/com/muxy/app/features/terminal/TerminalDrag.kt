package com.muxy.app.features.terminal

import kotlin.math.abs

internal enum class TerminalDrag {
    VERTICAL,
    HORIZONTAL,
    PAGE,
    ;

    companion object {
        inline fun resolve(
            dx: Float,
            dy: Float,
            touchSlop: Float,
            canScrollHorizontally: (Int) -> Boolean,
        ): TerminalDrag? {
            if (maxOf(abs(dx), abs(dy)) < touchSlop) return null
            if (abs(dy) >= abs(dx)) return VERTICAL
            return if (canScrollHorizontally(if (dx > 0) -1 else 1)) HORIZONTAL else PAGE
        }
    }
}
