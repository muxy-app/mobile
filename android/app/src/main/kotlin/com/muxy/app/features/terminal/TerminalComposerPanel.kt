package com.muxy.app.features.terminal

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.muxy.app.R
import com.muxy.app.design.LocalAppTheme
import com.muxy.app.design.components.PageMargin

@Composable
fun TerminalComposerPanel(
    composer: TerminalComposer,
    focusRequested: Boolean,
    onFocusHandled: () -> Unit,
    onSend: () -> Unit,
    background: Color,
    foreground: Color,
    modifier: Modifier = Modifier,
) {
    val theme = LocalAppTheme.current
    val focusRequester = remember { FocusRequester() }
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .background(background)
                .padding(start = PageMargin.horizontal, end = PageMargin.horizontal, top = 8.dp),
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        BasicTextField(
            value = composer.draft,
            onValueChange = composer::edit,
            modifier =
                Modifier
                    .weight(1f)
                    .heightIn(min = CONTROL_SIZE)
                    .clip(RoundedCornerShape(CORNER_RADIUS))
                    .background(foreground.copy(alpha = FIELD_ALPHA))
                    .focusRequester(focusRequester)
                    .semantics { contentDescription = FIELD_LABEL },
            textStyle = MaterialTheme.typography.bodyLarge.copy(color = foreground),
            cursorBrush = SolidColor(theme.accent),
            keyboardOptions =
                KeyboardOptions(
                    capitalization = KeyboardCapitalization.Sentences,
                    autoCorrectEnabled = true,
                    keyboardType = KeyboardType.Text,
                ),
            maxLines = MAX_VISIBLE_LINES,
            decorationBox = { field ->
                Box(
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    if (composer.draft.isEmpty()) {
                        Text(text = PLACEHOLDER, style = MaterialTheme.typography.bodyLarge, color = theme.secondaryForeground)
                    }
                    field()
                }
            },
        )
        SendButton(enabled = composer.canSend, background = theme.accent, tint = theme.onAccent, onClick = onSend)
    }
    LaunchedEffect(focusRequested) {
        if (!focusRequested) return@LaunchedEffect
        focusRequester.requestFocus()
        onFocusHandled()
    }
}

@Composable
private fun SendButton(
    enabled: Boolean,
    background: Color,
    tint: Color,
    onClick: () -> Unit,
) {
    Box(
        modifier =
            Modifier
                .size(CONTROL_SIZE)
                .alpha(if (enabled) 1f else DISABLED_ALPHA)
                .clip(CircleShape)
                .background(background)
                .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            painter = painterResource(R.drawable.ic_arrow_upward),
            contentDescription = SEND,
            tint = tint,
            modifier = Modifier.size(22.dp),
        )
    }
}

private const val PLACEHOLDER = "Write a prompt…"
private const val FIELD_LABEL = "Composer"
private const val SEND = "Send to Terminal"
private const val FIELD_ALPHA = 0.1f
private const val DISABLED_ALPHA = 0.45f
private const val MAX_VISIBLE_LINES = 6
private val CONTROL_SIZE = 48.dp
private val CORNER_RADIUS = 24.dp
