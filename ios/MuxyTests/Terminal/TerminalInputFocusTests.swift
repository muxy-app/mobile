import Testing
import UIKit
@testable import Muxy

@MainActor
struct TerminalInputFocusTests {
    @Test func systemDismissalResetsTheKeyboardAndOneToggleReopensIt() async throws {
        let fixture = try await FocusFixture()
        defer { fixture.input.removeFromSuperview() }
        fixture.update()
        fixture.willHide()
        #expect(fixture.dismissals == 0)
        fixture.didHide()
        fixture.didHide()
        #expect(fixture.dismissals == 1)
        fixture.update(visible: false)
        #expect(fixture.input.inputView != nil)
        fixture.update()
        #expect(fixture.input.inputView == nil)
        fixture.willHide()
        fixture.didHide()
        #expect(fixture.dismissals == 2)
    }

    @Test func interruptedOrNonlocalDismissalsDoNotCloseTheKeyboard() async throws {
        let fixture = try await FocusFixture()
        defer { fixture.input.removeFromSuperview() }
        fixture.update()
        fixture.willHide()
        fixture.willShow()
        fixture.didHide()
        fixture.willHide(local: false)
        fixture.didHide()
        fixture.willHide()
        fixture.didHide(local: false)
        #expect(fixture.dismissals == 0)
    }

    @Test func leavingTheTabCancelsItsPendingDismissal() async throws {
        let fixture = try await FocusFixture()
        defer { fixture.input.removeFromSuperview() }
        fixture.update()
        fixture.willHide()
        fixture.update(active: false)
        fixture.didHide()
        fixture.update()
        fixture.didHide()
        #expect(fixture.dismissals == 0)
    }
}

@MainActor
private final class FocusFixture {
    let input = FocusInput()
    private let center = NotificationCenter()
    private let screen: UIScreen
    private lazy var focus = TerminalInputFocus(input, center: center)
    private(set) var dismissals = 0

    init() async throws {
        let window = try await Fixtures.terminalWindow()
        screen = try #require(window.windowScene?.screen)
        window.addSubview(input)
    }

    func update(active: Bool = true, visible: Bool = true) {
        focus.update(isActive: active, keyboardVisible: visible) { [weak self] in
            self?.dismissals += 1
        }
    }

    func willHide(local: Bool = true) {
        center.post(UIResponder.KeyboardWillHideMessage(beginFrame: .zero, endFrame: .zero, animationDuration: 0, animationCurve: .linear, isLocal: local, screen: screen), subject: screen)
    }

    func didHide(local: Bool = true) {
        center.post(UIResponder.KeyboardDidHideMessage(beginFrame: .zero, endFrame: .zero, animationDuration: 0, animationCurve: .linear, isLocal: local, screen: screen), subject: screen)
    }

    func willShow() {
        center.post(UIResponder.KeyboardWillShowMessage(beginFrame: .zero, endFrame: .zero, animationDuration: 0, animationCurve: .linear, isLocal: true, screen: screen), subject: screen)
    }
}

@MainActor
private final class FocusInput: UITextField, TerminalKeyboardInput {
    override var canBecomeFirstResponder: Bool { false }
}
