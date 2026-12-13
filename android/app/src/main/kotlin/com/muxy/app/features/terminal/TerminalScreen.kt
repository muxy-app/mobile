package com.muxy.app.features.terminal

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.muxy.app.R
import com.muxy.app.design.LocalAppTheme
import com.muxy.app.design.components.PageMargin
import com.muxy.app.design.components.SurfaceCorners
import com.muxy.app.design.rgbColor
import com.muxy.app.features.terminalkit.TerminalAccessoryBarDefaults

@Composable
fun TerminalScreen(
    controller: TerminalController,
    settings: TerminalSettings,
    isActive: Boolean,
    inputEnabled: Boolean,
    modifier: Modifier = Modifier,
    overlay: @Composable () -> Unit,
) {
    val palette = LocalAppTheme.current.terminalPalette
    val handle = remember(controller) { TerminalSurfaceHandle(controller) }
    if (isActive) TerminalFocus(handle, settings.autoFocus, inputEnabled)
    val mode by controller.mode.collectAsStateWithLifecycle()
    val following by controller.isFollowing.collectAsStateWithLifecycle()
    val notice by controller.notice.collectAsStateWithLifecycle()
    val historyStart by controller.showsHistoryStart.collectAsStateWithLifecycle()
    val sendingImages by controller.sendingImagesNotice.collectAsStateWithLifecycle()
    val canFitToPhone by controller.canFitToPhone.collectAsStateWithLifecycle()
    val imagePicker =
        rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(PICKER_SELECTION_LIMIT)) { uris ->
            if (uris.isNotEmpty()) handle.sendImages(uris)
        }
    DisposableEffect(handle, imagePicker) {
        handle.onPickImages = { imagePicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
        onDispose { handle.onPickImages = null }
    }

    BoxWithConstraints(
        modifier =
            modifier.fillMaxSize().padding(
                start = PageMargin.horizontal,
                end = PageMargin.horizontal,
                top = TerminalIsland.margin,
                bottom = TerminalAccessoryBarDefaults.height + TerminalIsland.keyboardGap,
            ),
    ) {
        val fullHeight = constraints.maxHeight
        Box(
            Modifier
                .fillMaxSize()
                .imePadding()
                .clip(RoundedCornerShape(SurfaceCorners.card))
                .background(rgbColor(palette.background)),
        ) {
            key(handle) {
                AndroidView(
                    factory = { context -> TerminalSurfaceView(context).also(handle::attach) },
                    modifier = Modifier.fillMaxSize().terminalViewport(fullHeight, handle).terminalDragPriority(handle),
                    onRelease = handle::release,
                    update = { view -> view.bind(controller, palette, settings.useNerdFont) },
                )
            }
            if (mode == TerminalMode.HISTORY || !following) {
                BackToLiveButton(Modifier.align(Alignment.BottomEnd), controller::returnToLive)
            }
            TerminalNotices(
                canFitToPhone = canFitToPhone,
                onFitToPhone = controller::fitToPhone,
                historyStart = historyStart,
                notices = listOfNotNull(sendingImages, notice),
                modifier = Modifier.align(Alignment.TopCenter),
            )
            overlay()
        }
    }
}

private object TerminalIsland {
    val margin = 8.dp
    val contentInset = 8.dp
    val keyboardGap = 10.dp
}

private fun Modifier.terminalViewport(
    fullHeight: Int,
    handle: TerminalSurfaceHandle,
): Modifier =
    padding(TerminalIsland.contentInset).clipToBounds().layout { measurable, visible ->
        val gridHeight = (fullHeight - 2 * TerminalIsland.contentInset.roundToPx()).coerceAtLeast(0)
        val surface = measurable.measure(Constraints.fixed(visible.maxWidth, gridHeight))
        layout(visible.maxWidth, visible.maxHeight) {
            surface.place(0, 0)
            handle.view?.setKeyboardOcclusion((gridHeight - visible.maxHeight).toFloat())
        }
    }

private fun Modifier.terminalDragPriority(handle: TerminalSurfaceHandle): Modifier =
    pointerInput(handle) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            val view = handle.view ?: return@awaitEachGesture
            while (true) {
                val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
                if (!change.pressed || change.isConsumed) break
                val delta = change.position - down.position
                val drag = view.resolveDrag(delta.x, delta.y) ?: continue
                if (drag != TerminalDrag.PAGE) view.parent?.requestDisallowInterceptTouchEvent(true)
                break
            }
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
