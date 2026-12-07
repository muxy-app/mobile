package com.muxy.app.features.terminal

import com.muxy.app.features.terminalkit.TerminalKey
import com.muxy.app.features.terminalkit.TerminalKeyModifiers
import com.muxy.app.features.terminalkit.TerminalKeyStroke
import com.muxy.app.testing.FakePaste
import com.muxy.app.testing.FakeTerminalSource
import com.muxy.app.testing.RecordingDisplay
import com.muxy.app.testing.RecordingDisplay.Companion.PREPARE
import com.muxy.app.testing.RecordingDisplay.Companion.REFRESH
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TerminalComposerTest {
    private val source = FakeTerminalSource()
    private val display = RecordingDisplay()

    private fun TestScope.controller(draft: String): TerminalController =
        TerminalController(source, backgroundScope).also {
            it.display = display
            it.composer.toggle()
            it.composer.edit(draft)
        }

    @Test
    fun theComposerStartsClosedAndEmpty() {
        val composer = TerminalComposer()
        assertFalse(composer.isOpen)
        assertEquals("", composer.draft)
        assertFalse(composer.canSend)
    }

    @Test
    fun togglingOpensAndClosesTheComposerAndKeepsTheDraft() {
        val composer = TerminalComposer()
        composer.toggle()
        composer.edit("Fix the tests")
        composer.toggle()
        assertFalse(composer.isOpen)
        assertEquals("Fix the tests", composer.draft)
        composer.toggle()
        assertTrue(composer.isOpen)
    }

    @Test
    fun onlyBlankDraftsCannotBeSent() {
        val composer = TerminalComposer()
        composer.edit(" \n\t")
        assertFalse(composer.canSend)
        composer.edit(" a ")
        assertTrue(composer.canSend)
    }

    @Test
    fun sendingClearsTheLinePastesTheDraftAndPressesEnter() =
        runTest {
            val controller = controller("Refactor this\nand add tests")
            controller.submitComposer()
            assertEquals(
                listOf(
                    TerminalKeyStroke(TerminalKey.Character("u"), TerminalKeyModifiers.CONTROL),
                    FakePaste("Refactor this\nand add tests"),
                    TerminalKeyStroke(TerminalKey.Enter),
                ),
                source.inputs,
            )
            assertEquals("", controller.composer.draft)
            assertFalse(controller.composer.isOpen)
            assertEquals(listOf(PREPARE, REFRESH), display.events)
        }

    @Test
    fun aBlankDraftSendsNothing() =
        runTest {
            val controller = controller("   ")
            controller.submitComposer()
            assertTrue(source.inputs.isEmpty())
            assertEquals("   ", controller.composer.draft)
        }

    @Test
    fun aDisconnectedTerminalKeepsTheDraft() =
        runTest {
            source.acceptsInput = false
            val controller = controller("Keep me")
            controller.submitComposer()
            assertTrue(source.inputs.isEmpty())
            assertEquals("Keep me", controller.composer.draft)
            assertTrue(controller.composer.isOpen)
            assertEquals(TerminalController.COMPOSER_OFFLINE, controller.notice.value)
        }

    @Test
    fun aDraftTooLargeToPasteIsKept() =
        runTest {
            val draft = "a".repeat(TerminalController.MAXIMUM_PASTE_BYTES + 1)
            val controller = controller(draft)
            controller.submitComposer()
            assertTrue(source.inputs.isEmpty())
            assertEquals(draft, controller.composer.draft)
            assertEquals(TerminalController.PASTE_TOO_LARGE, controller.notice.value)
        }

    @Test
    fun anArmedModifierDoesNotChangeWhatTheComposerSends() =
        runTest {
            val controller = controller("hello")
            controller.toggleModifier()
            controller.submitComposer()
            assertEquals(
                listOf(
                    TerminalController.CLEAR_LINE,
                    FakePaste("hello"),
                    TerminalKeyStroke(TerminalKey.Enter),
                ),
                source.inputs,
            )
            assertTrue(controller.sticky.value.armed)
            assertNull(controller.notice.value)
        }
}
