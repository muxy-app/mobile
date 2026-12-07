import OSLog
import SwiftTerm
import SwiftUI

struct TerminalViewContainer: UIViewRepresentable {
    let session: any TerminalIO
    let theme: TerminalTheme
    let fontSize: CGFloat
    let useNerdFont: Bool
    let autoFocusTerminal: Bool
    let isActive: Bool
    let onKeyboardOffsetChange: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    func makeUIView(context: Context) -> TerminalViewportHostView {
        let view = FollowAwareTerminalView(frame: .zero, font: TerminalFont.mono(size: fontSize, useNerdFont: useNerdFont))
        let host = TerminalViewportHostView(terminalView: view)
        host.onKeyboardOffsetChange = onKeyboardOffsetChange
        view.autoFocusTerminal = autoFocusTerminal
        view.isActiveTab = isActive
        view.alignAccessory(toPager: context.environment.tabPagerFrame)
        view.onUserScroll = { [weak coordinator = context.coordinator] position in
            coordinator?.userScrolled(toPosition: position)
        }
        view.session = session
        view.configureAccessoryBar()
        view.terminalDelegate = context.coordinator
        view.allowMouseReporting = true
        apply(theme: theme, to: view)
        host.applyBackgroundColor(theme.background)
        session.attach(view)
        context.coordinator.appliedTheme = theme
        return host
    }

    func updateUIView(_ host: TerminalViewportHostView, context: Context) {
        let view = host.terminalView
        host.onKeyboardOffsetChange = onKeyboardOffsetChange
        session.terminalDidLayout()
        view.autoFocusTerminal = autoFocusTerminal
        view.isActiveTab = isActive
        view.alignAccessory(toPager: context.environment.tabPagerFrame)
        if context.coordinator.appliedTheme != theme {
            apply(theme: theme, to: view)
            host.applyBackgroundColor(theme.background)
            context.coordinator.appliedTheme = theme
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

final class FollowAwareTerminalView: TerminalView {
    var onUserScroll: ((Double) -> Void)?
    var autoFocusTerminal = true
    var isActiveTab = false {
        didSet {
            guard isActiveTab != oldValue else { return }
            syncFocus()
        }
    }

    weak var session: (any TerminalIO)?
    weak var viewportHost: TerminalViewportHostView?

    private let accessoryBar = TerminalAccessoryBar()

    var accessoryFloatingHeight: CGFloat {
        accessoryBar.floatingHeight
    }

    private var pagerFrame: CGRect?
    private var keyboardHidden = false
    private var protectedContentOffset: CGPoint?
    private var contentOffsetProtectionDepth = 0
    private var isRestoringProtectedOffset = false

    private let hiddenKeyboardPlaceholder: UIView = {
        let view = UIView(frame: .zero)
        view.isHidden = true
        return view
    }()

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

    func configureAccessoryBar() {
        inputAccessoryView = accessoryBar
        accessoryBar.onKey = { [weak self] key in self?.session?.sendKey(key) }
        accessoryBar.onText = { [weak self] text in self?.session?.sendText(text) }
        accessoryBar.onPaste = { [weak self] in self?.session?.paste() }
        accessoryBar.onCopy = { [weak self] in self?.session?.copySelection() }
        accessoryBar.onModifierToggle = { [weak self] armed in self?.session?.setModifierArmed(armed) }
        accessoryBar.onModifierChange = { [weak self] modifier in self?.session?.selectModifier(modifier) }
        accessoryBar.onKeyboardToggle = { [weak self] in self?.toggleKeyboard() }
        accessoryBar.onKeyboardHide = { [weak self] in self?.hideKeyboard() }
        accessoryBar.onFocusTerminal = { [weak self] in _ = self?.becomeFirstResponder() }
        accessoryBar.onComposerSend = { [weak self] in self?.session?.submitComposer() }
        if let session { accessoryBar.setComposer(session.composer) }
        session?.onModifierStateChange = { [weak self] modifier, armed in
            self?.accessoryBar.syncActiveModifier(modifier)
            self?.accessoryBar.syncModifierArmed(armed)
        }
    }

    func alignAccessory(toPager frame: CGRect?) {
        pagerFrame = frame
        accessoryBar.alignContent(toPage: frame, in: window)
    }

    func refreshCopyAvailability() {
        accessoryBar.setCanCopySelection(session?.canCopySelection ?? false)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else {
            Log.terminal.debug("focus: tab left window, active=\(self.isActiveTab, privacy: .public)")
            accessoryBar.endComposerEditing()
            return
        }
        accessoryBar.alignContent(toPage: pagerFrame, in: window)
        keyboardHidden = !autoFocusTerminal
        accessoryBar.setKeyboardVisible(!keyboardHidden)
        inputView = keyboardHidden ? hiddenKeyboardPlaceholder : nil
        syncFocus()
    }

    private func syncFocus() {
        guard window != nil, isActiveTab else {
            releaseFocusUnlessTakenOver()
            return
        }
        guard !isFirstResponder else { return }
        if let transition = activeNavigationTransition {
            transition.animate(alongsideTransition: nil) { [weak self] _ in self?.syncFocus() }
            return
        }
        Log.terminal.debug("focus: tab became active, taking first responder")
        _ = becomeFirstResponder()
    }

    private func releaseFocusUnlessTakenOver() {
        accessoryBar.endComposerEditing()
        guard isFirstResponder else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isActiveTab, self.isFirstResponder else { return }
            Log.terminal.debug("focus: no terminal took over, tab resigning first responder")
            _ = self.resignFirstResponder()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        accessoryBar.alignContent(toPage: pagerFrame, in: window)
        session?.terminalDidLayout()
    }

    private func toggleKeyboard() {
        setKeyboardHidden(!keyboardHidden)
    }

    private func hideKeyboard() {
        setKeyboardHidden(true)
    }

    private func setKeyboardHidden(_ hidden: Bool) {
        keyboardHidden = hidden
        if !keyboardHidden {
            viewportHost?.prepareForKeyboardPresentation()
        }
        accessoryBar.setKeyboardVisible(!keyboardHidden)
        inputView = keyboardHidden ? hiddenKeyboardPlaceholder : nil
        if !isFirstResponder { _ = becomeFirstResponder() }
        reloadInputViews()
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
