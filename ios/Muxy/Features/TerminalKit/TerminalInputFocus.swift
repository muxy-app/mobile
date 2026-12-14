import OSLog
import UIKit

@MainActor
protocol TerminalKeyboardInput: UIView {
    var inputView: UIView? { get set }
}

@MainActor
final class TerminalInputFocus {
    private weak var input: (any TerminalKeyboardInput)?
    private let center: NotificationCenter
    private let hiddenKeyboard = UIView(frame: .zero)
    private var isActive = false
    private var observers: [NotificationCenter.ObservationToken] = []
    private var dismissalPending = false
    private var onKeyboardDismissed: (@MainActor () -> Void)?

    init(_ input: any TerminalKeyboardInput, center: NotificationCenter = .default) {
        self.input = input
        self.center = center
    }

    func update(isActive: Bool, keyboardVisible: Bool, onKeyboardDismissed: @escaping @MainActor () -> Void) {
        self.onKeyboardDismissed = onKeyboardDismissed
        guard let input else { return }
        let keyboard = keyboardVisible ? nil : hiddenKeyboard
        let changedKeyboard = input.inputView !== keyboard
        guard self.isActive != isActive || changedKeyboard else { return }
        self.isActive = isActive
        let needsReload = changedKeyboard && isActive && input.isFirstResponder
        input.inputView = keyboard
        sync()
        if needsReload { input.reloadInputViews() }
    }

    func sync() {
        observers.removeAll()
        dismissalPending = false
        guard let input else { return }
        guard isActive, let window = input.window else {
            releaseUnlessTakenOver()
            return
        }
        if input.inputView == nil, let screen = window.windowScene?.screen {
            observeDismissal(on: screen)
        }
        guard !input.isFirstResponder else { return }
        if let transition = input.activeNavigationTransition,
           transition.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.sync() }) {
            return
        }
        Log.terminal.debug("focus: active terminal taking first responder")
        input.becomeFirstResponder()
    }

    private var canDismiss: Bool {
        guard isActive, let input, input.inputView == nil, let window = input.window else { return false }
        return window.isKeyWindow && window.windowScene?.activationState == .foregroundActive && input.activeNavigationTransition == nil
    }

    private func observeDismissal(on screen: UIScreen) {
        observers = [
            center.addObserver(of: screen, for: .keyboardWillHide) { [weak self] message in
                guard let self else { return }
                dismissalPending = message.isLocal && canDismiss
            },
            center.addObserver(of: screen, for: .keyboardWillShow) { [weak self] _ in
                self?.dismissalPending = false
            },
            center.addObserver(of: screen, for: .keyboardDidHide) { [weak self] message in
                guard let self, dismissalPending else { return }
                dismissalPending = false
                guard message.isLocal, canDismiss else { return }
                Log.terminal.debug("focus: system dismissed terminal keyboard")
                onKeyboardDismissed?()
            }
        ]
    }

    private func releaseUnlessTakenOver() {
        guard input?.isFirstResponder == true else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let input, input.isFirstResponder, !isActive || input.window == nil else { return }
            Log.terminal.debug("focus: no terminal took over, resigning first responder")
            input.resignFirstResponder()
        }
    }
}
