import OSLog
import SwiftTerm
import SwiftUI

struct TerminalViewContainer: UIViewRepresentable {
    let session: any TerminalIO
    let theme: TerminalTheme
    let fontSize: CGFloat
    let useNerdFont: Bool
    let attachViewport: TerminalViewportAttachment

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    func makeUIView(context: Context) -> TerminalViewportMount<TerminalViewportHostView> {
        let host = session.viewport ?? makeViewport()
        let mount = TerminalViewportMount(host)
        let view = host.terminalView
        view.onUserScroll = { [weak coordinator = context.coordinator] position in
            coordinator?.userScrolled(toPosition: position)
        }
        view.terminalDelegate = context.coordinator
        view.refreshCopyAvailability()
        attachViewport(mount)
        return mount
    }

    private func makeViewport() -> TerminalViewportHostView {
        let view = FollowAwareTerminalView(frame: .zero, font: TerminalFont.mono(size: fontSize, useNerdFont: useNerdFont))
        view.session = session
        view.configureAccessoryBar()
        view.allowMouseReporting = true
        let host = TerminalViewportHostView(terminalView: view)
        session.viewport = host
        return host
    }

    func updateUIView(_ mount: TerminalViewportMount<TerminalViewportHostView>, context: Context) {
        guard let host = mount.viewport else { return }
        let view = host.terminalView
        session.terminalDidLayout()
        updateFocus(view, context: context)
        if context.coordinator.appliedTheme != theme {
            apply(theme: theme, to: view)
            host.applyBackgroundColor(theme.background)
            context.coordinator.appliedTheme = theme
        }
    }

    private func updateFocus(_ view: FollowAwareTerminalView, context: Context) {
        let keyboard = context.environment.terminalKeyboardVisible
        let isActive = context.environment.isActiveTabPage
        if isActive, keyboard.wrappedValue, view.inputView != nil {
            view.viewportHost?.prepareForKeyboardPresentation()
        }
        view.keyboardFocus.update(isActive: isActive, keyboardVisible: keyboard.wrappedValue) {
            keyboard.wrappedValue = false
        }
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
            (source as? FollowAwareTerminalView)?.refreshCopyAvailability()
        }
    }
}

final class FollowAwareTerminalView: TerminalView, TerminalKeyboardInput {
    lazy var keyboardFocus = TerminalInputFocus(self)
    var onUserScroll: ((Double) -> Void)?

    weak var session: (any TerminalIO)?
    weak var viewportHost: TerminalViewportHostView?

    private var hasReceivedOutput = false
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

    func receiveOutput(_ bytes: Data) {
        guard !bytes.isEmpty else { return }
        let update = { self.feed(byteArray: ArraySlice(bytes)) }
        if isTerminalScrollInteractionActive {
            preserveContentOffset(update)
        } else {
            update()
        }
        hasReceivedOutput = true
        viewportHost?.terminalOutputDidChange()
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
        guard hasReceivedOutput else { return nil }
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

    func configureAccessoryBar() {
        inputAccessoryView = nil
        guard let session else { return }
        let accessory = session.accessory
        accessory.input = self
        accessory.onKey = { [weak session] key in session?.sendKey(key) }
        accessory.onText = { [weak session] text in session?.sendText(text) }
        accessory.onPaste = { [weak session] in session?.paste() }
        accessory.onCopy = { [weak session] in session?.copySelection() }
    }

    func refreshCopyAvailability() {
        guard let session else { return }
        session.accessory.canCopySelection = session.canCopySelection
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        keyboardFocus.sync()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        session?.terminalDidLayout()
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
