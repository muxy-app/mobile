import OSLog
import UIKit

@MainActor
protocol TerminalKeyboardInput: UIView {
    var inputView: UIView? { get set }
}

@MainActor
final class TerminalInputFocus {
    private weak var input: (any TerminalKeyboardInput)?
    private let hiddenKeyboard = UIView(frame: .zero)
    private var isActive = false
    private var keyboardObservers: [NotificationCenter.ObservationToken] = []
    private var dismissalPending = false
    private var onKeyboardDismissed: (@MainActor () -> Void)?

    init(_ input: any TerminalKeyboardInput) {
        self.input = input
    }

    func update(isActive: Bool, keyboardVisible: Bool, onKeyboardDismissed: @escaping @MainActor () -> Void) {
        self.onKeyboardDismissed = onKeyboardDismissed
        guard let input else { return }
        let keyboard = keyboardVisible ? nil : hiddenKeyboard
        guard self.isActive != isActive || input.inputView !== keyboard else { return }
        self.isActive = isActive
        if input.inputView !== keyboard {
            input.inputView = keyboard
            if isActive, input.isFirstResponder { input.reloadInputViews() }
        }
        sync()
    }

    func sync() {
        keyboardObservers.removeAll()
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

    private func observeDismissal(on screen: UIScreen) {
        let center = NotificationCenter.default
        keyboardObservers = [
            center.addObserver(of: screen, for: .keyboardWillHide) { [weak self] message in
                guard let self, let input else { return }
                dismissalPending = message.isLocal && input.window?.isKeyWindow == true && input.activeNavigationTransition == nil
            },
            center.addObserver(of: screen, for: .keyboardWillShow) { [weak self] _ in
                self?.dismissalPending = false
            },
            center.addObserver(of: screen, for: .keyboardDidHide) { [weak self] message in
                guard let self, dismissalPending else { return }
                dismissalPending = false
                guard message.isLocal, let input, input.window?.isKeyWindow == true, input.activeNavigationTransition == nil else { return }
                Log.terminal.debug("focus: system dismissed the terminal keyboard")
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
