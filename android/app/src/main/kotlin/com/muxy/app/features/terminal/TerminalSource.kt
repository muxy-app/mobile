package com.muxy.app.features.terminal

import com.muxy.app.features.terminal.images.TerminalImage
import com.muxy.app.features.terminalkit.TerminalKeyStroke
import kotlinx.coroutines.flow.StateFlow

interface TerminalSourceListener {
    fun screenDidChange()

    fun modesDidChange(modes: TerminalModes)
}

enum class TerminalScrollDirection {
    UP,
    DOWN,
}

interface TerminalScrollback : AutoCloseable {
    val historyRows: Int

    fun lines(): List<TerminalLine>

    suspend fun loadOlder(maxRows: Int): List<TerminalLine>
}

interface TerminalImageTarget {
    suspend fun send(images: List<TerminalImage>)

    fun failureMessage(error: Throwable): String
}

interface TerminalFitTarget {
    val canFit: StateFlow<Boolean>

    suspend fun fit()
}

interface TerminalSource {
    var listener: TerminalSourceListener?

    val imageTarget: TerminalImageTarget?
        get() = null

    val fitTarget: TerminalFitTarget?
        get() = null

    val acceptsInput: Boolean

    fun frame(): TerminalFrame?

    fun sendText(text: String)

    fun send(stroke: TerminalKeyStroke)

    fun paste(text: String)

    fun resize(size: TerminalGridSize)

    fun scroll(
        direction: TerminalScrollDirection,
        cell: TerminalCellPosition,
    )

    fun click(cell: TerminalCellPosition)

    fun forwardScroll(deltaY: Double): Boolean

    suspend fun scrollback(maxRows: Int): TerminalScrollback?
}
