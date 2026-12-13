import SwiftUI
import UIKit

protocol TerminalIslandViewport: UIView {
    var accessoryBar: TerminalAccessoryModel { get }
    func setKeyboardOffset(_ offset: CGFloat)
}

typealias TerminalViewportAttachment = (any TerminalIslandViewport) -> Void

struct TerminalIsland<Content: View>: UIViewControllerRepresentable {
    let background: UIColor
    let jumpToLive: (() -> Void)?
    @ViewBuilder let content: (@escaping TerminalViewportAttachment) -> Content

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.loadViewIfNeeded()
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        let theme = context.environment.appTheme
        let root = IslandContent(
            content: content,
            theme: theme,
            attachViewport: { [weak controller] in controller?.attachViewport($0) }
        )
        controller.updateContent(root, background: background)
        controller.updateJumpButton(action: jumpToLive, theme: theme)
    }

    struct IslandContent: View {
        let content: (@escaping TerminalViewportAttachment) -> Content
        let theme: AppTheme
        let attachViewport: TerminalViewportAttachment

        var body: some View {
            content(attachViewport)
                .environment(\.appTheme, theme)
                .tint(theme.accent)
        }
    }

    final class Controller: UIViewController {
        private let island = UIView()
        private let keypad = UIView()
        private weak var viewport: (any TerminalIslandViewport)?
        private var host: UIHostingController<IslandContent>?
        private var keypadHost: UIHostingController<TerminalAccessoryView>?
        private var jumpButton: (UIView & UIContentView)?
        private var keyboardOffset = TerminalAccessoryView.height + TerminalViewportState.keyboardGap

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            island.clipsToBounds = true
            island.layer.cornerRadius = SurfaceCorner.card
            island.layer.cornerCurve = .continuous
            view.addSubview(island)

            view.keyboardLayoutGuide.followsUndockedKeyboard = false
            view.keyboardLayoutGuide.usesBottomSafeArea = false
            keypad.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(keypad)
            NSLayoutConstraint.activate([
                keypad.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                keypad.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                keypad.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
                keypad.heightAnchor.constraint(equalToConstant: TerminalAccessoryView.height),
            ])
        }

        func attachViewport(_ viewport: any TerminalIslandViewport) {
            self.viewport = viewport
            viewport.setKeyboardOffset(keyboardOffset)
            let bar = TerminalAccessoryView(model: viewport.accessoryBar)
            if let keypadHost {
                keypadHost.rootView = bar
                return
            }
            keypadHost = install(bar, in: keypad)
            layoutKeypad()
        }

        func updateContent(_ content: IslandContent, background: UIColor) {
            island.backgroundColor = background
            if let host {
                host.rootView = content
                return
            }
            host = install(content, in: island)
        }

        private func install<Root: View>(_ root: Root, in container: UIView) -> UIHostingController<Root> {
            let child = UIHostingController(rootView: root)
            child.safeAreaRegions = []
            child.view.backgroundColor = .clear
            child.view.autoresizingMask = []
            addChild(child)
            container.addSubview(child.view)
            child.didMove(toParent: self)
            return child
        }

        func updateJumpButton(action: (() -> Void)?, theme: AppTheme) {
            guard let action else {
                jumpButton?.removeFromSuperview()
                jumpButton = nil
                return
            }
            let configuration = UIHostingConfiguration {
                JumpToLiveButton(action: action).environment(\.appTheme, theme)
            }.margins(.all, 0)
            if let jumpButton {
                jumpButton.configuration = configuration
                return
            }
            let button = configuration.makeContentView()
            island.addSubview(button)
            button.bounds.size = button.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            jumpButton = button
            layoutJumpButton()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            let inset = TerminalViewportState.contentInset
            let contentBounds = view.bounds.insetBy(dx: inset, dy: inset)
            guard !contentBounds.isEmpty, !keypad.frame.isEmpty else { return }
            keyboardOffset = TerminalViewportState.keyboardOverlap(in: contentBounds, keyboardFrame: keypad.frame)
            island.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: view.bounds.height - keyboardOffset)
            host?.view.frame = view.bounds
            viewport?.setKeyboardOffset(keyboardOffset)
            layoutKeypad()
            layoutJumpButton()
        }

        private func layoutKeypad() {
            let insets = TerminalAccessoryInsets(page: view.safeAreaLayoutGuide.layoutFrame, bar: keypad.frame)
            keypadHost?.view.frame = keypad.bounds.inset(by: UIEdgeInsets(top: 0, left: insets.leading, bottom: 0, right: insets.trailing))
        }

        private func layoutJumpButton() {
            guard let jumpButton else { return }
            let size = island.bounds.size
            let margin = PageMargin.horizontal
            let x = island.effectiveUserInterfaceLayoutDirection == .rightToLeft
                ? margin
                : size.width - margin - jumpButton.bounds.width
            jumpButton.frame.origin = CGPoint(x: x, y: size.height - margin - jumpButton.bounds.height)
        }
    }
}
