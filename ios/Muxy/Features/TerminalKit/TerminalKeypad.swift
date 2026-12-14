import OSLog
import SwiftUI
import UIKit

extension UIView {
    func terminalKeyboardAnchor() -> NSLayoutYAxisAnchor {
        keyboardLayoutGuide.followsUndockedKeyboard = false
        keyboardLayoutGuide.usesBottomSafeArea = false
        return keyboardLayoutGuide.topAnchor
    }
}

struct TerminalKeypad: UIViewRepresentable {
    let model: TerminalAccessoryModel
    @Binding var keyboardVisible: Bool

    private var configuration: some UIContentConfiguration {
        UIHostingConfiguration {
            TerminalAccessoryView(model: model, keyboardVisible: $keyboardVisible)
                .id(ObjectIdentifier(model))
        }
        .margins(.all, 0)
    }

    func makeUIView(context: Context) -> Container {
        Container(keypad: configuration.makeContentView())
    }

    func updateUIView(_ container: Container, context: Context) {
        container.select(model, keyboardVisible: keyboardVisible)
        container.keypad.configuration = configuration
    }

    final class Container: UIView, UIKeyInput {
        let keypad: UIView & UIContentView
        private var selection: TerminalAccessoryModel?

        override var canBecomeFirstResponder: Bool { true }
        var autocorrectionType: UITextAutocorrectionType = .no
        var autocapitalizationType: UITextAutocapitalizationType = .none
        var hasText: Bool { selection?.input?.hasText ?? false }

        func insertText(_ text: String) {
            selection?.input?.insertText(text)
        }

        func deleteBackward() {
            selection?.input?.deleteBackward()
        }

        func select(_ model: TerminalAccessoryModel, keyboardVisible: Bool) {
            guard selection !== model else { return }
            let previous = selection
            selection = model
            guard keyboardVisible, previous?.input?.isFirstResponder == true else { return }
            Log.terminal.debug("focus: keypad taking first responder during tab handoff")
            becomeFirstResponder()
        }

        init(keypad: UIView & UIContentView) {
            self.keypad = keypad
            super.init(frame: .zero)
            keypad.translatesAutoresizingMaskIntoConstraints = false
            addSubview(keypad)
            NSLayoutConstraint.activate([
                keypad.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
                keypad.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
                keypad.bottomAnchor.constraint(equalTo: terminalKeyboardAnchor()),
                keypad.heightAnchor.constraint(equalToConstant: TerminalAccessoryView.height)
            ])
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            keypad.frame.contains(point)
        }
    }
}
