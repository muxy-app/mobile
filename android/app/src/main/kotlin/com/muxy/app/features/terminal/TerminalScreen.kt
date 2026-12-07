package com.muxy.app.features.terminal

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.muxy.app.R
import com.muxy.app.design.LocalAppTheme
import com.muxy.app.design.components.PageMargin
import com.muxy.app.design.components.SurfaceCorners
import com.muxy.app.design.rgbColor
import com.muxy.app.features.terminalkit.TerminalAccessoryBar
import com.muxy.app.features.terminalkit.TerminalAccessoryBarDefaults

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TerminalScreen(
    controller: TerminalController,
    settings: TerminalSettings,
    isActive: Boolean,
    modifier: Modifier = Modifier,
) {
    val theme = LocalAppTheme.current
    val palette = theme.terminalPalette
    val background = rgbColor(palette.background)
    val handle = remember(controller) { TerminalSurfaceHandle(controller) }
    val imeVisible = WindowInsets.isImeVisible
    SideEffect { handle.keyboardVisible = imeVisible }
    val mode by controller.mode.collectAsStateWithLifecycle()
    val following by controller.isFollowing.collectAsStateWithLifecycle()
    val sticky by controller.sticky.collectAsStateWithLifecycle()
    val notice by controller.notice.collectAsStateWithLifecycle()
    val historyStart by controller.showsHistoryStart.collectAsStateWithLifecycle()
    val sendingImages by controller.sendingImagesNotice.collectAsStateWithLifecycle()
    val canFitToPhone by controller.canFitToPhone.collectAsStateWithLifecycle()
    val imagePicker =
        rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(PICKER_SELECTION_LIMIT)) { uris ->
            if (uris.isNotEmpty()) handle.sendImages(uris)
        }
    SideEffect { handle.onPickImages = { imagePicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) } }
    val composer = controller.composer
    var composerFocusRequested by remember(controller) { mutableStateOf(false) }
    SideEffect {
        handle.onToggleComposer = {
            composer.toggle()
            composerFocusRequested = composer.isOpen
            if (!composer.isOpen && imeVisible) handle.focusTerminal()
        }
    }

    val density = LocalDensity.current
    var islandTop by remember { mutableFloatStateOf(0f) }
    var barTop by remember { mutableFloatStateOf(Float.MAX_VALUE) }
    val gapPx = with(density) { TerminalIsland.keyboardGap.toPx() }
    SideEffect { handle.occlusionSpacing = with(density) { (TerminalIsland.keyboardGap + TerminalIsland.contentInset).toPx() } }

    Box(modifier = modifier.fillMaxSize()) {
        Column(modifier = Modifier.fillMaxSize()) {
            Box(
                modifier =
                    Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(start = PageMargin.horizontal, end = PageMargin.horizontal, top = TerminalIsland.margin)
                        .onGloballyPositioned { islandTop = it.boundsInWindow().top }
                        .clip(VisibleIslandShape(barTop - gapPx - islandTop))
                        .background(background),
            ) {
                AndroidView(
                    factory = { context -> TerminalSurfaceView(context).also(handle::attach) },
                    modifier =
                        Modifier
                            .fillMaxSize()
                            .padding(TerminalIsland.contentInset)
                            .onGloballyPositioned { handle.surfacePlaced(it.boundsInWindow().bottom) },
                    onRelease = handle::release,
                    update = { view -> view.bind(controller, palette, settings.useNerdFont) },
                )
            }
            Spacer(modifier = Modifier.height(TerminalAccessoryBarDefaults.height + TerminalIsland.keyboardGap))
        }
        Column(
            modifier =
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .imePadding(),
        ) {
            if (mode == TerminalMode.HISTORY || !following) {
                BackToLiveButton(Modifier.align(Alignment.End), controller::returnToLive)
            }
            if (composer.isOpen) {
                TerminalComposerPanel(
                    composer = composer,
                    focusRequested = composerFocusRequested,
                    onFocusHandled = { composerFocusRequested = false },
                    onSend = {
                        controller.submitComposer()
                        if (!composer.isOpen && imeVisible) handle.focusTerminal()
                    },
                    background = theme.groupedBackground,
                    foreground = theme.foreground,
                )
            }
            TerminalAccessoryBar(
                sticky = sticky,
                canCopy = handle.canCopy,
                canAttachImages = controller.acceptsImages,
                keyboardVisible = imeVisible,
                composerOpen = composer.isOpen,
                background = theme.groupedBackground,
                foreground = theme.foreground,
                actions = handle,
                modifier =
                    Modifier.onGloballyPositioned {
                        val top = it.boundsInWindow().top
                        barTop = top
                        handle.barPlaced(top)
                    },
            )
        }
        TerminalNotices(
            canFitToPhone = canFitToPhone,
            onFitToPhone = controller::fitToPhone,
            historyStart = historyStart,
            notices = listOfNotNull(sendingImages, notice),
            modifier = Modifier.align(Alignment.TopCenter).padding(top = TerminalIsland.margin),
        )
    }

    LaunchedEffect(isActive, handle) {
        if (isActive) handle.view?.activate(settings.autoFocus)
    }
}

private object TerminalIsland {
    val margin = 8.dp
    val contentInset = 8.dp
    val keyboardGap = 10.dp
}

private class VisibleIslandShape(
    private val visibleHeight: Float,
) : Shape {
    override fun createOutline(
        size: Size,
        layoutDirection: LayoutDirection,
        density: Density,
    ): Outline {
        val radius = with(density) { SurfaceCorners.card.toPx() }
        val height = visibleHeight.coerceIn(0f, size.height)
        return Outline.Rounded(RoundRect(0f, 0f, size.width, height, CornerRadius(radius)))
    }
}

@Composable
private fun BackToLiveButton(
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val theme = LocalAppTheme.current
    Surface(
        onClick = onClick,
        modifier = modifier.padding(16.dp).size(BUTTON_SIZE),
        shape = CircleShape,
        color = theme.secondaryGroupedBackground,
        border = BorderStroke(1.dp, theme.foreground.copy(alpha = BORDER_ALPHA)),
        shadowElevation = 4.dp,
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(
                painter = painterResource(R.drawable.ic_expand_more),
                contentDescription = BACK_TO_LIVE,
                tint = theme.foreground,
                modifier = Modifier.size(22.dp),
            )
        }
    }
}

@Composable
private fun TerminalNotices(
    canFitToPhone: Boolean,
    onFitToPhone: () -> Unit,
    historyStart: Boolean,
    notices: List<String>,
    modifier: Modifier,
) {
    Column(
        modifier = modifier.padding(top = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (canFitToPhone) FitToPhoneButton(onFitToPhone)
        if (historyStart) NoticeCapsule(START_OF_HISTORY)
        notices.forEach { NoticeCapsule(it) }
    }
}

@Composable
private fun NoticeCapsule(text: String) {
    val theme = LocalAppTheme.current
    Surface(shape = CircleShape, color = theme.secondaryGroupedBackground, shadowElevation = 2.dp) {
        Text(
            text = text,
            modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.Medium,
            color = theme.foreground,
        )
    }
}

@Composable
private fun FitToPhoneButton(onClick: () -> Unit) {
    val theme = LocalAppTheme.current
    Surface(
        onClick = onClick,
        shape = CircleShape,
        color = theme.secondaryGroupedBackground,
        border = BorderStroke(1.dp, theme.foreground.copy(alpha = BORDER_ALPHA)),
        shadowElevation = 2.dp,
    ) {
        Text(
            text = FIT_TO_PHONE,
            modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.SemiBold,
            color = theme.foreground,
        )
    }
}

private const val BACK_TO_LIVE = "Back to Live Output"
private const val FIT_TO_PHONE = "Fit to Phone"
private const val START_OF_HISTORY = "Start of history"
private const val BORDER_ALPHA = 0.18f
private val BUTTON_SIZE = 48.dp
private const val PICKER_SELECTION_LIMIT = 10
