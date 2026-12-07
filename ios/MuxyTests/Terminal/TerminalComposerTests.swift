import Foundation
import Testing
@testable import Muxy

@MainActor
struct TerminalComposerTests {
    @Test func theComposerStartsClosedAndEmpty() {
        let composer = TerminalComposer()
        #expect(!composer.isOpen)
        #expect(composer.draft.isEmpty)
        #expect(!composer.canSend)
    }

    @Test func togglingKeepsTheDraft() {
        let composer = TerminalComposer()
        composer.toggle()
        composer.draft = "Fix the tests"
        composer.toggle()
        #expect(!composer.isOpen)
        #expect(composer.draft == "Fix the tests")
    }

    @Test func finishingASendClearsTheDraftAndClosesTheComposer() {
        let composer = TerminalComposer()
        composer.toggle()
        composer.draft = "Ship it"
        composer.finishSending()
        #expect(composer.draft.isEmpty)
        #expect(!composer.isOpen)
    }

    @Test func onlyBlankDraftsCannotBeSent() {
        let composer = TerminalComposer()
        composer.draft = " \n\t"
        #expect(!composer.canSend)
        composer.draft = " a "
        #expect(composer.canSend)
    }

    @Test func thePayloadClearsTheLineSendsTheTextAndPressesReturn() {
        let payload = TerminalComposer.payload(for: "one\ntwo\r\nthree", bracketedPaste: false)
        #expect(payload == [0x15] + Array("one\rtwo\rthree".utf8) + [0x0D])
    }

    @Test func thePayloadIsBracketedWhenTheTerminalAsksForIt() {
        let payload = TerminalComposer.payload(for: "one\ntwo", bracketedPaste: true)
        #expect(payload == [0x15] + Array("\u{1B}[200~one\rtwo\u{1B}[201~".utf8) + [0x0D])
    }

    @Test func escapesCannotEndTheBracketedPasteEarly() {
        let payload = TerminalComposer.payload(for: "a\u{1B}[201~b\u{9B}c", bracketedPaste: true)
        #expect(payload == [0x15] + Array("\u{1B}[200~a[201~bc\u{1B}[201~".utf8) + [0x0D])
    }
}

@MainActor
struct TerminalAccessoryModelComposerTests {
    @Test func openingTheComposerFocusesIt() {
        let model = TerminalAccessoryModel()
        let composer = TerminalComposer()
        model.composer = composer
        model.toggleComposer()
        #expect(composer.isOpen)
        #expect(model.composerFocused)
        #expect(model.showsKeyboard)
    }

    @Test func closingAFocusedComposerHandsFocusBackToTheTerminal() {
        let model = TerminalAccessoryModel()
        model.composer = TerminalComposer()
        var focusedTerminal = 0
        model.onFocusTerminal = { focusedTerminal += 1 }
        model.toggleComposer()
        model.toggleComposer()
        #expect(!model.composerFocused)
        #expect(focusedTerminal == 1)
    }

    @Test func closingAnUnfocusedComposerLeavesFocusAlone() {
        let model = TerminalAccessoryModel()
        model.composer = TerminalComposer()
        var focusedTerminal = 0
        model.onFocusTerminal = { focusedTerminal += 1 }
        model.toggleComposer()
        model.composerFocused = false
        model.toggleComposer()
        #expect(focusedTerminal == 0)
    }

    @Test func theKeyboardButtonHidesTheKeyboardWhileTheComposerIsFocused() {
        let model = TerminalAccessoryModel()
        model.composer = TerminalComposer()
        var toggled = 0
        var hidden = 0
        model.onKeyboardToggle = { toggled += 1 }
        model.onKeyboardHide = { hidden += 1 }
        model.toggleComposer()
        model.toggleKeyboard()
        #expect(hidden == 1)
        #expect(toggled == 0)
        #expect(!model.composerFocused)
        model.toggleKeyboard()
        #expect(toggled == 1)
    }

    @Test func aSuccessfulSendHandsFocusBackToTheTerminal() {
        let model = TerminalAccessoryModel()
        let composer = TerminalComposer()
        model.composer = composer
        var focusedTerminal = 0
        model.onFocusTerminal = { focusedTerminal += 1 }
        model.onComposerSend = { composer.finishSending() }
        model.toggleComposer()
        composer.draft = "Ship it"
        model.sendComposer()
        #expect(!composer.isOpen)
        #expect(!model.composerFocused)
        #expect(focusedTerminal == 1)
    }

    @Test func aFailedSendKeepsTheComposerFocused() {
        let model = TerminalAccessoryModel()
        let composer = TerminalComposer()
        model.composer = composer
        var focusedTerminal = 0
        model.onFocusTerminal = { focusedTerminal += 1 }
        model.onComposerSend = {}
        model.toggleComposer()
        composer.draft = "Keep me"
        model.sendComposer()
        #expect(composer.isOpen)
        #expect(model.composerFocused)
        #expect(focusedTerminal == 0)
    }

    @Test func onlyTheComposerCountsAsFloatingHeight() {
        let model = TerminalAccessoryModel()
        #expect(model.floatingHeight == 0)
        model.updateContentHeight(TerminalAccessoryBar.keysHeight + 64)
        #expect(model.floatingHeight == 64)
    }

    @Test func theBarNeverShrinksBelowTheKeys() {
        let model = TerminalAccessoryModel()
        var reported: [CGFloat] = []
        model.onContentHeightChange = { reported.append($0) }
        model.updateContentHeight(40)
        model.updateContentHeight(130.2)
        model.updateContentHeight(130.4)
        #expect(reported == [131])
        #expect(model.contentHeight == 131)
    }
}
