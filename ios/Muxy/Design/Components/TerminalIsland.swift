import OSLog
import SwiftUI
import UIKit

struct TerminalIslandLayout {
    static let reservedHeight = TerminalAccessoryView.height + TerminalViewportState.keyboardGap

    let hostFrame: CGRect
    let keyboardOffset: CGFloat

    init(bounds: CGRect, visibleHeight: CGFloat) {
        let height = max(0, bounds.height - Self.reservedHeight)
        let contentHeight = max(0, height - 2 * TerminalViewportState.contentInset)
        hostFrame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
        keyboardOffset = min(contentHeight, max(0, height - visibleHeight))
    }
}

protocol TerminalIslandViewport: UIView {
    func setKeyboardOffset(_ offset: CGFloat)
}

typealias TerminalViewportAttachment = (any TerminalIslandViewport) -> Void

final class TerminalViewportMount<Viewport: TerminalIslandViewport>: UIView, TerminalIslandViewport {
    private weak var content: Viewport?

    var viewport: Viewport? {
        guard let content, content.superview === self else { return nil }
        return content
    }

    init(_ viewport: Viewport) {
        content = viewport
        super.init(frame: viewport.bounds)
        viewport.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(viewport)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func setKeyboardOffset(_ offset: CGFloat) {
        viewport?.setKeyboardOffset(offset)
    }
}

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
            isActive: context.environment.isActiveTabPage,
            keyboardVisible: context.environment.terminalKeyboardVisible,
            attachViewport: { [weak controller] in controller?.attachViewport($0) }
        )
        controller.updateContent(root, background: background)
        controller.updateJumpButton(action: jumpToLive, theme: theme)
    }

    struct IslandContent: View {
        let content: (@escaping TerminalViewportAttachment) -> Content
        let theme: AppTheme
        let isActive: Bool
        let keyboardVisible: Binding<Bool>
        let attachViewport: TerminalViewportAttachment

        var body: some View {
            content(attachViewport)
                .environment(\.appTheme, theme)
                .environment(\.isActiveTabPage, isActive)
                .environment(\.terminalKeyboardVisible, keyboardVisible)
                .tint(theme.accent)
        }
    }

    final class Controller: UIViewController {
        private let island = UIView()
        private weak var viewport: (any TerminalIslandViewport)?
        private var host: UIHostingController<IslandContent>?
        private var jumpButton: (UIView & UIContentView)?
        private var keyboardOffset: CGFloat = 0

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            island.clipsToBounds = true
            island.layer.cornerRadius = SurfaceCorner.card
            island.layer.cornerCurve = .continuous
            island.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(island)
            let bottom = island.bottomAnchor.constraint(
                equalTo: view.terminalKeyboardAnchor(),
                constant: -TerminalIslandLayout.reservedHeight
            )
            bottom.priority = .defaultHigh
            NSLayoutConstraint.activate([
                island.topAnchor.constraint(equalTo: view.topAnchor),
                island.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                island.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                island.heightAnchor.constraint(greaterThanOrEqualToConstant: 0),
                bottom
            ])
        }

        func attachViewport(_ viewport: any TerminalIslandViewport) {
            self.viewport = viewport
            viewport.setKeyboardOffset(keyboardOffset)
        }

        func updateContent(_ content: IslandContent, background: UIColor) {
            island.backgroundColor = background
            if let host {
                host.rootView = content
                return
            }
            let child = UIHostingController(rootView: content)
            child.safeAreaRegions = []
            addChild(child)
            child.view.backgroundColor = .clear
            child.view.autoresizingMask = []
            child.view.frame = .zero
            island.addSubview(child.view)
            child.didMove(toParent: self)
            host = child
            view.setNeedsLayout()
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
            let layout = TerminalIslandLayout(bounds: view.bounds, visibleHeight: island.bounds.height)
            host?.view.frame = layout.hostFrame
            layoutJumpButton()
            guard keyboardOffset != layout.keyboardOffset else { return }
            keyboardOffset = layout.keyboardOffset
            Log.terminal.debug("terminal layout: grid host=\(layout.hostFrame.height, privacy: .public) visible=\(self.island.bounds.height, privacy: .public) keyboard=\(layout.keyboardOffset, privacy: .public)")
            viewport?.setKeyboardOffset(keyboardOffset)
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
