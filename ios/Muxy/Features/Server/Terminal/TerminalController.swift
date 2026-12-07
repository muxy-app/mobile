import Foundation
import MuxyMobile
import Observation
import OSLog

@MainActor
protocol TerminalDisplay: AnyObject {
    func screenNeedsRefresh()
    func prepareForLiveOutput()
}

@MainActor
@Observable
final class TerminalController: Identifiable, TabStripItem {
    enum Phase: Equatable {
        case waiting
        case creating
        case attaching
        case live
        case failed(String)
        case ended
    }

    enum Mode: Equatable {
        case live
        case history
    }

    static let maximumInputBytes = 1_048_576
    private static let bracketedPasteWrapperBytes = 12
    private static let historyPageRows: UInt16 = 200
    private static let olderPageRows: UInt16 = 500
    private static let minimumColumns: UInt16 = 20
    private static let minimumRows: UInt16 = 4
    private static let resizeDebounce = Duration.milliseconds(120)

    nonisolated let id = UUID()
    let projectID: String
    private(set) var sessionID: UInt64?
    private(set) var title: String

    var displayTitle: String {
        title
    }
    private(set) var directory: String
    private(set) var phase: Phase = .waiting
    private(set) var mode: Mode = .live
    private(set) var isFollowing = true
    private(set) var notice: String?
    private(set) var historyReachedStart = false
    private(set) var isAtHistoryTop = false
    private(set) var sendingImagesNotice: String?
    private(set) var canFitToPhone = false

    @ObservationIgnored let composer = TerminalComposer()
    @ObservationIgnored weak var server: ServerController?
    @ObservationIgnored weak var display: (any TerminalDisplay)?
    @ObservationIgnored var onModifierStateChange: ((TerminalModifier, Bool) -> Void)?
    @ObservationIgnored private(set) var channel: (any ServerTerminalChannel)?
    @ObservationIgnored private(set) var cachedScreen: Screen?
    @ObservationIgnored private(set) var viewportSize: TerminalGridSize?
    @ObservationIgnored private var requestedSize: TerminalGridSize?
    @ObservationIgnored private(set) var isFitted = false
    @ObservationIgnored private var resizeTask: Task<Void, Never>?
    @ObservationIgnored private(set) var history: HistoryDocument?
    @ObservationIgnored private var historyPrefetch: ScrollbackRequest?
    @ObservationIgnored private var historyPrefetchRevision = 0
    @ObservationIgnored private var historyEntry: ScrollbackRequest?
    @ObservationIgnored private var screenRevision = 0
    @ObservationIgnored private(set) var activeModifier: TerminalModifier = .ctrl
    @ObservationIgnored private(set) var modifierArmed = false
    @ObservationIgnored private(set) var isRetired = false
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(projectID: String, sessionID: UInt64?, directory: String = "", title: String? = nil, server: ServerController) {
        self.projectID = projectID
        self.sessionID = sessionID
        self.directory = directory
        self.server = server
        self.title = Self.shownTitle(title, sessionID: sessionID, directory: directory)
    }

    var systemImage: String {
        "terminal"
    }

    var activity: TabActivity {
        server?.activity(forSession: sessionID) ?? .none
    }

    var tileKind: TabTileKind {
        activity.isAgent ? .agent : .shell
    }

    var isLive: Bool {
        phase == .live
    }

    var canAttach: Bool {
        phase == .waiting
    }

    var showsHistoryStart: Bool {
        mode == .history && historyReachedStart && isAtHistoryTop
    }

    func screenDidChange() {
        screenRevision += 1
        display?.screenNeedsRefresh()
    }

    func metadataDidChange() {
        guard let channel else { return }
        let screen = channel.screen()
        updateDirectory(from: screen)
        guard mode == .history, screen.readsScrolling else {
            display?.screenNeedsRefresh()
            return
        }
        returnToLive()
    }

    func currentScreen() -> Screen? {
        guard let channel else { return cachedScreen }
        let screen = channel.screen()
        cachedScreen = screen
        updateFitAvailability()
        return screen
    }

    func viewportDidChange(_ size: TerminalGridSize) {
        guard size.columns >= Self.minimumColumns, size.rows >= Self.minimumRows else { return }
        guard viewportSize != size else { return }
        viewportSize = size
        server?.viewportDidChange(of: self)
        updateFitAvailability()
        scheduleFit()
    }

    func fitToPhone() {
        guard let channel, let size = viewportSize else { return }
        resizeTask?.cancel()
        requestedSize = size
        Task { [weak self] in
            do {
                try await channel.resize(to: size)
                self?.didFit(on: channel)
            } catch {
                Log.terminal.error("Fit to phone failed: \(String(describing: ServerFailure(error)), privacy: .public)")
                self?.fitDidFail(on: channel)
            }
        }
    }

    func assign(sessionID: UInt64, title: String) {
        self.sessionID = sessionID
        retitle(title)
    }

    func retitle(_ title: String) {
        self.title = Self.shownTitle(title, sessionID: sessionID, directory: directory)
    }

    func markCreating() {
        phase = .creating
    }

    func markAttaching() {
        phase = .attaching
    }

    func didAttach(_ channel: any ServerTerminalChannel, size: TerminalGridSize) {
        self.channel = channel
        phase = .live
        let screen = channel.screen()
        cachedScreen = screen
        if screen.gridSize == size {
            isFitted = true
        }
        updateDirectory(from: screen)
        display?.screenNeedsRefresh()
        updateFitAvailability()
        fitToViewport()
    }

    func releaseChannel() -> (any ServerTerminalChannel)? {
        let released = channel
        channel = nil
        cancelFit()
        leaveHistory()
        if phase == .live || phase == .attaching {
            phase = .waiting
        }
        return released
    }

    func connectionDidClose() {
        channel = nil
        cancelFit()
        leaveHistory()
        guard phase != .ended else { return }
        if case .failed = phase { return }
        phase = .waiting
    }

    func attachWasInterrupted() {
        guard phase == .creating || phase == .attaching else { return }
        phase = .waiting
    }

    func markRetired() {
        isRetired = true
    }

    func attachDidFail(_ failure: ServerFailure) {
        channel = nil
        cancelFit()
        phase = .failed(failure.message(context: .request, serverName: server?.serverName ?? "the computer"))
    }

    func markEnded() {
        channel = nil
        cancelFit()
        leaveHistory()
        phase = .ended
    }

    func retry() {
        guard case .failed = phase else { return }
        phase = .waiting
        server?.updateVisibleTerminal()
    }

    func setFollowing(_ following: Bool) {
        guard isFollowing != following else { return }
        isFollowing = following
    }

    func sendText(_ text: String) {
        guard let channel, !text.isEmpty else { return }
        returnToLive()
        if modifierArmed, let stroke = stickyStroke(for: text) {
            setModifierState(activeModifier, armed: false)
            channel.send(key: stroke.sdkKey, modifiers: stroke.sdkModifiers)
            return
        }
        switch text {
        case "\n", "\r":
            channel.send(key: .enter, modifiers: Self.noModifiers)
        case "\t":
            channel.send(key: .tab, modifiers: Self.noModifiers)
        default:
            channel.send(text: Self.normalizedLineBreaks(text))
        }
    }

    func send(_ stroke: TerminalKeyStroke) {
        guard let channel else { return }
        returnToLive()
        guard modifierArmed else {
            channel.send(key: stroke.sdkKey, modifiers: stroke.sdkModifiers)
            return
        }
        let armed = TerminalKeyStroke(stroke.key, modifiers: stroke.modifiers.union(activeModifier.keyModifiers))
        setModifierState(activeModifier, armed: false)
        channel.send(key: armed.sdkKey, modifiers: armed.sdkModifiers)
    }

    func paste(_ text: String) {
        guard let channel, !text.isEmpty else { return }
        guard Self.fitsInOnePaste(text) else {
            show(notice: Self.pasteTooLargeNotice)
            return
        }
        returnToLive()
        channel.paste(text)
    }

    func submitComposer() {
        guard composer.canSend else { return }
        let text = composer.draft
        guard let channel else {
            show(notice: Self.composerOfflineNotice)
            return
        }
        guard Self.fitsInOnePaste(text) else {
            show(notice: Self.pasteTooLargeNotice)
            return
        }
        composer.finishSending()
        returnToLive()
        channel.send(key: TerminalComposer.clearLine.sdkKey, modifiers: TerminalComposer.clearLine.sdkModifiers)
        channel.paste(text)
        channel.send(key: .enter, modifiers: Self.noModifiers)
    }

    private static func fitsInOnePaste(_ text: String) -> Bool {
        text.utf8.count <= maximumInputBytes - bracketedPasteWrapperBytes
    }

    func sendImages(loadedBy load: @escaping () async -> [TerminalImage]) {
        guard let channel else { return }
        guard sendingImagesNotice == nil else {
            show(notice: Self.busySendingImagesNotice)
            return
        }
        sendingImagesNotice = Self.preparingImagesNotice
        Task { [weak self] in
            let images = await load()
            await self?.upload(images, through: channel)
        }
    }

    static func sendingNotice(forImageCount count: Int) -> String {
        count == 1 ? "Sending image…" : "Sending \(count) images…"
    }

    func scroll(_ direction: ScrollDirection, at cell: TerminalCellPosition) {
        channel?.scroll(direction: direction, row: UInt16(clamping: cell.row), column: UInt16(clamping: cell.column))
    }

    func click(at cell: TerminalCellPosition) {
        channel?.click(
            button: .left,
            row: UInt16(clamping: cell.row),
            column: UInt16(clamping: cell.column),
            modifiers: Self.noModifiers
        )
    }

    func setModifierArmed(_ armed: Bool) {
        setModifierState(activeModifier, armed: armed)
    }

    func selectModifier(_ modifier: TerminalModifier) {
        setModifierState(modifier, armed: false)
    }

    func prefetchHistory() {
        guard mode == .live, historyPrefetch == nil, historyEntry == nil, let channel else { return }
        historyPrefetch = ScrollbackRequest(channel: channel, maxRows: Self.historyPageRows)
        historyPrefetchRevision = screenRevision
    }

    func discardOutdatedHistoryPrefetch() {
        guard historyPrefetchRevision != screenRevision else { return }
        historyPrefetch = nil
    }

    func enterPrefetchedHistory() -> HistoryDocument? {
        guard mode == .live, let snapshot = historyPrefetch?.snapshot else { return nil }
        return openHistory(with: snapshot)
    }

    func enterHistory() async -> HistoryDocument? {
        guard mode == .live, history == nil, historyEntry == nil, let channel else { return nil }
        let entry = historyPrefetch ?? ScrollbackRequest(channel: channel, maxRows: Self.historyPageRows)
        historyPrefetch = nil
        historyEntry = entry
        let snapshot = await entry.waitForSnapshot()
        guard historyEntry === entry else { return nil }
        historyEntry = nil
        guard let snapshot else { return nil }
        return openHistory(with: snapshot)
    }

    func loadOlderHistory() async -> Int {
        guard let history else { return 0 }
        let added = await history.loadOlder(maxRows: Self.olderPageRows)
        guard self.history === history else { return added }
        historyReachedStart = history.reachedStart
        return added
    }

    func setAtHistoryTop(_ atTop: Bool) {
        guard isAtHistoryTop != atTop else { return }
        isAtHistoryTop = atTop
    }

    func returnToLive() {
        leaveHistory()
        setFollowing(true)
        display?.prepareForLiveOutput()
        display?.screenNeedsRefresh()
    }

    private func upload(_ images: [TerminalImage], through uploadChannel: any ServerTerminalChannel) async {
        defer { sendingImagesNotice = nil }
        guard !images.isEmpty else {
            show(notice: Self.unreadableImageNotice)
            return
        }
        guard images.allSatisfy({ $0.data.count <= TerminalImage.maximumBytes }) else {
            show(notice: Self.imageTooLargeNotice)
            return
        }
        sendingImagesNotice = Self.sendingNotice(forImageCount: images.count)
        do {
            var paths: [String] = []
            for image in images {
                paths.append(try await uploadChannel.upload(name: image.fileName, bytes: image.data))
            }
            guard channel === uploadChannel else { return }
            returnToLive()
            uploadChannel.pastePaths(paths)
        } catch {
            let failure = ServerFailure(error)
            Log.terminal.error("Image upload failed: \(String(describing: failure), privacy: .public)")
            guard channel === uploadChannel else { return }
            show(notice: failure.message(context: .request, serverName: server?.serverName ?? "the computer"))
        }
    }

    private func scheduleFit() {
        guard channel != nil, isFitted else { return }
        resizeTask?.cancel()
        resizeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.resizeDebounce)
            guard !Task.isCancelled else { return }
            self?.fitToViewport()
        }
    }

    private func fitToViewport() {
        guard isFitted, let channel, let size = viewportSize, size != requestedSize else { return }
        requestedSize = size
        if cachedScreen?.gridSize == size { return }
        Task { [weak self] in
            do {
                try await channel.resize(to: size)
            } catch {
                Log.terminal.error("Resize failed: \(String(describing: ServerFailure(error)), privacy: .public)")
                self?.resizeDidFail(on: channel)
            }
        }
    }

    private func resizeDidFail(on failedChannel: any ServerTerminalChannel) {
        guard channel === failedChannel else { return }
        requestedSize = nil
    }

    private func didFit(on fittedChannel: any ServerTerminalChannel) {
        guard channel === fittedChannel else { return }
        isFitted = true
        updateFitAvailability()
    }

    private func fitDidFail(on failedChannel: any ServerTerminalChannel) {
        guard channel === failedChannel else { return }
        requestedSize = nil
        show(notice: Self.fitFailedNotice)
    }

    private func updateFitAvailability() {
        let available = channel != nil && !isFitted && viewportSize != nil && cachedScreen?.gridSize != viewportSize
        guard canFitToPhone != available else { return }
        canFitToPhone = available
    }

    private func cancelFit() {
        resizeTask?.cancel()
        resizeTask = nil
        requestedSize = nil
        updateFitAvailability()
    }

    private func openHistory(with snapshot: any ScrollbackSnapshot) -> HistoryDocument {
        historyPrefetch = nil
        let document = HistoryDocument(snapshot: snapshot, screenRows: Int(cachedScreen?.rows ?? 0))
        history = document
        historyReachedStart = document.reachedStart
        isAtHistoryTop = false
        mode = .history
        setFollowing(false)
        return document
    }

    private func leaveHistory() {
        history = nil
        historyPrefetch = nil
        historyEntry = nil
        mode = .live
        historyReachedStart = false
        isAtHistoryTop = false
    }

    private func stickyStroke(for text: String) -> TerminalKeyStroke? {
        guard text.count == 1 else { return nil }
        switch activeModifier {
        case .ctrl:
            return TerminalKeyStroke(.character(text), modifiers: .control)
        case .alt:
            return TerminalKeyStroke(.character(text), modifiers: .alt)
        case .shift:
            return TerminalKeyStroke(.character(text.uppercased()))
        }
    }

    private func setModifierState(_ modifier: TerminalModifier, armed: Bool) {
        activeModifier = modifier
        modifierArmed = armed
        onModifierStateChange?(modifier, armed)
    }

    private func updateDirectory(from screen: Screen) {
        guard !screen.directory.isEmpty else { return }
        directory = screen.directory
    }

    private static func shownTitle(_ title: String?, sessionID: UInt64?, directory: String) -> String {
        guard let title, !title.isEmpty else { return defaultTitle(for: sessionID, directory: directory) }
        return title
    }

    private func show(notice message: String) {
        notice = message
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    private static let noModifiers = Modifiers(shift: false, alt: false, control: false)
    static let preparingImagesNotice = "Preparing…"
    static let pasteTooLargeNotice = "That text is too large to paste. The limit is 1 MB."
    static let composerOfflineNotice = "Can't send to this terminal right now. Your draft is kept."
    static let busySendingImagesNotice = "Still sending the previous images."
    static let unreadableImageNotice = "That image can't be sent."
    static let imageTooLargeNotice = "That image is too large to send. The limit is 100 MB."
    static let fitFailedNotice = "Couldn't fit the terminal to this phone."

    private static func defaultTitle(for sessionID: UInt64?, directory: String) -> String {
        let folder = DisplayPath.folderName(directory)
        guard folder.isEmpty else { return folder }
        return sessionID.map { "Terminal \($0)" } ?? "New Terminal"
    }

    private static func normalizedLineBreaks(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\r").replacingOccurrences(of: "\n", with: "\r")
    }
}

extension Screen {
    var readsScrolling: Bool {
        mouseTracking || alternateScroll
    }

    var gridSize: TerminalGridSize {
        TerminalGridSize(columns: columns, rows: rows)
    }
}

extension TerminalModifier {
    var keyModifiers: TerminalKeyModifiers {
        switch self {
        case .ctrl:
            return .control
        case .alt:
            return .alt
        case .shift:
            return .shift
        }
    }
}
