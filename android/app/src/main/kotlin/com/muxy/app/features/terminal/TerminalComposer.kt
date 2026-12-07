package com.muxy.app.features.terminal

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

@Stable
class TerminalComposer {
    var isOpen by mutableStateOf(false)
        private set

    var draft by mutableStateOf("")
        private set

    val canSend: Boolean
        get() = draft.isNotBlank()

    fun toggle() {
        isOpen = !isOpen
    }

    fun edit(text: String) {
        draft = text
    }

    fun finishSending() {
        draft = ""
        isOpen = false
    }
}
