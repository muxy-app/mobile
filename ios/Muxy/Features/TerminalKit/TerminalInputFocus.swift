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

    init(_ input: any TerminalKeyboardInput) {
        self.input = input
    }

    func update(isActive: Bool, keyboardVisible: Bool) {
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
        guard let input else { return }
        guard isActive, input.window != nil else {
            releaseUnlessTakenOver()
            return
        }
        guard !input.isFirstResponder else { return }
        if let transition = input.activeNavigationTransition,
           transition.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.sync() }) {
            return
        }
        Log.terminal.debug("focus: active terminal taking first responder")
        input.becomeFirstResponder()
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
