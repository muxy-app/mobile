package com.muxy.app.features.terminal

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.muxy.app.design.LocalAppTheme
import com.muxy.app.features.terminalkit.TerminalAccessoryBar

private class TerminalPagerFocus {
    var hasFocused = false
}

private val LocalTerminalFocus = staticCompositionLocalOf<TerminalPagerFocus> { error("Missing terminal pager") }

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TerminalPager(
    active: TerminalController?,
    content: @Composable () -> Unit,
) {
    val hasTerminal = active != null
    val focus = remember(hasTerminal) { TerminalPagerFocus() }
    val keyboard = LocalSoftwareKeyboardController.current
    DisposableEffect(focus, keyboard) {
        onDispose { if (focus.hasFocused) keyboard?.hide() }
    }
    Box(Modifier.fillMaxSize()) {
        CompositionLocalProvider(LocalTerminalFocus provides focus, content = content)
        if (active == null) return@Box
        val theme = LocalAppTheme.current
        val sticky by key(active) { active.sticky.collectAsStateWithLifecycle() }
        val imeVisible = WindowInsets.isImeVisible
        SideEffect { active.surface.keyboardVisible = imeVisible }
        TerminalAccessoryBar(
            sticky = sticky,
            canCopy = active.surface.canCopy,
            canAttachImages = active.acceptsImages,
            keyboardVisible = imeVisible,
            background = theme.groupedBackground,
            foreground = theme.foreground,
            actions = active.surface,
            modifier = Modifier.align(Alignment.BottomCenter).imePadding(),
        )
    }
}

@Composable
internal fun TerminalFocus(
    handle: TerminalSurfaceHandle,
    autoFocus: Boolean,
) {
    val focus = LocalTerminalFocus.current
    val view = handle.view ?: return
    LaunchedEffect(view) {
        view.activate(openKeyboard = !focus.hasFocused && autoFocus)
        focus.hasFocused = true
    }
}
