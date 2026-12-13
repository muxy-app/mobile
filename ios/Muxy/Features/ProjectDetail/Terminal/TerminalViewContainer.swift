import OSLog
import SwiftTerm
import SwiftUI

struct TerminalViewContainer: UIViewRepresentable {
    let session: any TerminalIO
    let theme: TerminalTheme

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    func makeUIView(context: Context) -> TerminalViewportHostView {
        let font = TerminalFont.mono(size: TerminalFont.defaultSize, useNerdFont: AppSettings.storedUseNerdFont())
        let view = FollowAwareTerminalView(frame: .zero, font: font)
        let host = TerminalViewportHostView(terminalView: view)
        view.onUserScroll = { [weak coordinator = context.coordinator] position in
            coordinator?.userScrolled(toPosition: position)
        }
        view.session = session
        view.inputAccessoryView = nil
        view.terminalDelegate = context.coordinator
        view.allowMouseReporting = true
        session.attach(view)
        session.accessory.canCopySelection = session.canCopySelection
        session.accessory.onKey = { [weak session] key in session?.sendKey(key) }
        session.accessory.onText = { [weak session] text in session?.sendText(text) }
        session.accessory.onPaste = { [weak session] in session?.paste() }
        session.accessory.onCopy = { [weak session] in session?.copySelection() }
        return host
    }

    func updateUIView(_ host: TerminalViewportHostView, context: Context) {
        let view = host.terminalView
        session.terminalDidLayout()
        let keyboard = context.environment.terminalKeyboardVisible
        view.focus.update(isActive: context.environment.isActiveTabPage, keyboardVisible: keyboard.wrappedValue) {
            keyboard.wrappedValue = false
        }
        let offset = context.environment.terminalKeyboardOffset
        context.animate { host.setKeyboardOffset(offset) }
        guard context.coordinator.appliedTheme != theme else { return }
        apply(theme: theme, to: view)
        host.backgroundColor = theme.background
        context.coordinator.appliedTheme = theme
    }

    private func apply(theme: TerminalTheme, to view: TerminalView) {
        view.backgroundColor = theme.background
        view.nativeForegroundColor = theme.foreground
        view.nativeBackgroundColor = theme.background
        if !theme.palette.isEmpty {
            view.installColors(theme.palette)
        }
    }

    @MainActor
    final class Coordinator: NSObject, TerminalViewDelegate {
        private let session: any TerminalIO
        var appliedTheme: TerminalTheme?

        init(session: any TerminalIO) {
            self.session = session
        }

        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            session.terminalDidResize(cols: newCols, rows: newRows)
        }

        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            Log.terminal.debug("delegate.send \(data.count, privacy: .public) bytes")
            session.sendBytes(data)
        }

        func scrolled(source: TerminalView, position: Double) {
            guard source.isTracking || source.isDragging || source.isDecelerating else { return }
            userScrolled(toPosition: position)
        }

        func userScrolled(toPosition position: Double) {
            session.userScrolled(toPosition: position)
        }

        func setTerminalTitle(source: TerminalView, title: String) {
            session.setTitle(title)
        }

        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
            guard let url = URL(string: link), UIApplication.shared.canOpenURL(url) else { return }
            UIApplication.shared.open(url)
        }

        func clipboardCopy(source: TerminalView, content: Data) {
            guard let text = String(data: content, encoding: .utf8) else { return }
            UIPasteboard.general.string = text
        }

        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
            session.accessory.canCopySelection = session.canCopySelection
        }
    }
}

final class FollowAwareTerminalView: TerminalView, TerminalKeyboardInput {
    lazy var focus = TerminalInputFocus(self)
    var onUserScroll: ((Double) -> Void)?
    weak var session: (any TerminalIO)?
    weak var viewportHost: TerminalViewportHostView?

    private var protectedContentOffset: CGPoint?
    private var contentOffsetProtectionDepth = 0
    private var isRestoringProtectedOffset = false

    override var contentOffset: CGPoint {
        didSet {
            if let protectedContentOffset, !isRestoringProtectedOffset {
                isRestoringProtectedOffset = true
                contentOffset = protectedContentOffset
                isRestoringProtectedOffset = false
                return
            }
            guard isTerminalScrollInteractionActive else { return }
            onUserScroll?(normalizedScrollPosition)
        }
    }

    func preserveInteractiveOffsetDuringTerminalUpdate(_ update: () -> Void) {
        guard isTerminalScrollInteractionActive else {
            update()
            return
        }
        preserveContentOffset(update)
    }

    override func insertText(_ text: String) {
        preserveContentOffset {
            super.insertText(text)
        }
    }

    override func deleteBackward() {
        preserveContentOffset {
            super.deleteBackward()
        }
    }

    var isTerminalScrollInteractionActive: Bool {
        isTracking || isDragging || isDecelerating || viewportHost?.isInteracting == true
    }

    var cursorViewportFrame: CGRect? {
        let terminal = getTerminal()
        guard bounds.width > 0, bounds.height > 0, terminal.rows > 0, terminal.cols > 0 else { return nil }
        let gridSize = getOptimalFrameSize().size
        let rowHeight = gridSize.height / CGFloat(terminal.rows)
        let columnWidth = gridSize.width / CGFloat(terminal.cols)
        guard rowHeight > 0, columnWidth > 0 else { return nil }
        let cursor = terminal.getCursorLocation()
        let scrollbackHeight = max(0, contentSize.height - gridSize.height)
        return CGRect(
            x: CGFloat(min(cursor.x, terminal.cols - 1)) * columnWidth - contentOffset.x,
            y: scrollbackHeight + CGFloat(cursor.y) * rowHeight - contentOffset.y,
            width: columnWidth,
            height: rowHeight
        )
    }

    func cancelViewportMomentum() {
        viewportHost?.cancelMomentum()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        focus.sync()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        session?.terminalDidLayout()
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if let pan = gestureRecognizer as? UIPanGestureRecognizer, !hasActiveSelection {
            let velocity = pan.velocity(in: self)
            if abs(velocity.x) > abs(velocity.y) { return false }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    private func preserveContentOffset(_ update: () -> Void) {
        if contentOffsetProtectionDepth == 0 {
            protectedContentOffset = contentOffset
        }
        contentOffsetProtectionDepth += 1
        defer {
            contentOffsetProtectionDepth -= 1
            if contentOffsetProtectionDepth == 0 {
                restoreProtectedContentOffset()
                protectedContentOffset = nil
            }
        }
        update()
    }

    private func restoreProtectedContentOffset() {
        guard let protectedContentOffset, contentOffset != protectedContentOffset else { return }
        isRestoringProtectedOffset = true
        contentOffset = protectedContentOffset
        isRestoringProtectedOffset = false
    }

    private var normalizedScrollPosition: Double {
        let maxOffset = max(0, contentSize.height - bounds.height)
        guard maxOffset > 0 else { return 1 }
        return Double(min(max(contentOffset.y, 0), maxOffset) / maxOffset)
    }

    override func mouseModeChanged(source: Terminal) {
        super.mouseModeChanged(source: source)
        viewportHost?.refreshGesturePriorities()
    }
}
