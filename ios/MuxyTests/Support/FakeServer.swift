import Foundation
import MuxyMobile
import Synchronization
@testable import Muxy

extension Fixtures {
    static func screen(
        title: String = "",
        columns: UInt16 = 80,
        rows: UInt16 = 24,
        mouseTracking: Bool = false,
        alternateScroll: Bool = false
    ) -> Screen {
        Screen(
            columns: columns,
            rows: rows,
            lines: [],
            cursor: Cursor(row: 0, column: 0, visible: true, shape: .block),
            title: title,
            directory: "/Users/demo/muxy",
            historyRows: 0,
            applicationCursorKeys: false,
            bracketedPaste: false,
            mouseTracking: mouseTracking,
            alternateScroll: alternateScroll
        )
    }

    static func session(_ id: UInt64, project: String = "muxy", status: SessionStatus = .live, title: String = "muxy") -> Session {
        Session(id: id, projectId: project, directory: "/Users/demo/muxy", status: status, owner: .desktop, attached: false, title: title)
    }
}

final class FakeTerminalChannel: ServerTerminalChannel {
    let sessionId: UInt64

    private let state: Mutex<State>

    struct State {
        var screen: Screen
        var sent: [String] = []
        var pastes: [String] = []
        var inputs: [String] = []
        var uploads: [String] = []
        var pastedPaths: [[String]] = []
        var uploadFailure: MobileError?
        var resizes: [TerminalGridSize] = []
        var failingResizes = 0
        var detachCount = 0
    }

    init(sessionId: UInt64, screen: Screen) {
        self.sessionId = sessionId
        state = Mutex(State(screen: screen))
    }

    var sent: [String] {
        state.withLock { $0.sent }
    }

    var pastes: [String] {
        state.withLock { $0.pastes }
    }

    var inputs: [String] {
        state.withLock { $0.inputs }
    }

    var uploads: [String] {
        state.withLock { $0.uploads }
    }

    var pastedPaths: [[String]] {
        state.withLock { $0.pastedPaths }
    }

    var resizes: [TerminalGridSize] {
        state.withLock { $0.resizes }
    }

    func failNextResize() {
        state.withLock { $0.failingResizes += 1 }
    }

    func failUploads(with error: MobileError) {
        state.withLock { $0.uploadFailure = error }
    }

    var detachCount: Int {
        state.withLock { $0.detachCount }
    }

    func screen() -> Screen {
        state.withLock { $0.screen }
    }

    func update(screen: Screen) {
        state.withLock { $0.screen = screen }
    }

    func send(text: String) {
        state.withLock { state in
            state.sent.append("text:\(text)")
            state.inputs.append("text:\(text)")
        }
    }

    func send(key: Key, modifiers: Modifiers) {
        let control = modifiers.control ? "ctrl+" : ""
        state.withLock { state in
            state.sent.append("key:\(control)\(key)")
            state.inputs.append("key:\(control)\(key)")
        }
    }

    func paste(_ text: String) {
        state.withLock { state in
            state.pastes.append(text)
            state.inputs.append("paste:\(text)")
        }
    }

    func upload(name: String, bytes: Data) async throws -> String {
        try state.withLock { state in
            if let failure = state.uploadFailure { throw failure }
            state.uploads.append(name)
            return "/tmp/muxy-uploads/\(sessionId)/\(state.uploads.count)-\(name)"
        }
    }

    func pastePaths(_ paths: [String]) {
        state.withLock { $0.pastedPaths.append(paths) }
    }

    func click(button: MouseButton, row: UInt16, column: UInt16, modifiers: Modifiers) {
        state.withLock { $0.sent.append("click:\(button):\(row):\(column)") }
    }

    func scroll(direction: ScrollDirection, row: UInt16, column: UInt16) {
        state.withLock { $0.sent.append("scroll:\(direction):\(row):\(column)") }
    }

    func resize(to size: TerminalGridSize) async throws {
        try state.withLock { state in
            state.resizes.append(size)
            guard state.failingResizes > 0 else { return }
            state.failingResizes -= 1
            throw MobileError.Timeout
        }
    }

    func scrollback(maxRows: UInt16) async throws -> any ScrollbackSnapshot {
        StubScrollbackSnapshot(lines: [], historyRows: 0, olderPages: [])
    }

    func detach() async throws {
        state.withLock { $0.detachCount += 1 }
    }
}

final class FakeServerConnection: ServerConnection {
    private let state: Mutex<State>

    struct State {
        var projects: [ServerProject]
        var sessions: [Session]
        var attachFailures: [UInt64: MobileError] = [:]
        var channels: [UInt64: FakeTerminalChannel] = [:]
        var attached: [UInt64] = []
        var created: [TerminalGridSize] = []
        var ended: [UInt64] = []
        var nextSessionID: UInt64 = 900
        var isDisconnected = false
        var files: [String: FakeProjectFiles] = [:]
        var activity = Activity(agents: [], events: [])
        var acknowledged: [UInt64] = []
        var supportsPush = true
        var pushRegistration = PushRegistration(status: .active, key: Data(repeating: 7, count: 32))
        var registeredTokens: [String] = []
        var unregisterCount = 0
        var findFailures: [MobileError] = []
        var findAttempts = 0
    }

    init(
        projects: [ServerProject] = [
            Fixtures.project(id: "home", name: "Home", isHome: true),
            Fixtures.project(id: "muxy", name: "muxy"),
        ],
        sessions: [Session] = [],
        attachFailures: [UInt64: MobileError] = [:]
    ) {
        state = Mutex(State(projects: projects, sessions: sessions, attachFailures: attachFailures))
    }

    var attached: [UInt64] {
        state.withLock { $0.attached }
    }

    var created: [TerminalGridSize] {
        state.withLock { $0.created }
    }

    var ended: [UInt64] {
        state.withLock { $0.ended }
    }

    var isDisconnected: Bool {
        state.withLock { $0.isDisconnected }
    }

    var acknowledged: [UInt64] {
        state.withLock { $0.acknowledged }
    }

    var registeredTokens: [String] {
        state.withLock { $0.registeredTokens }
    }

    var unregisterCount: Int {
        state.withLock { $0.unregisterCount }
    }

    var findAttempts: Int {
        state.withLock { $0.findAttempts }
    }

    func setPushSupport(_ supported: Bool) {
        state.withLock { $0.supportsPush = supported }
    }

    func setPushRegistration(_ registration: PushRegistration) {
        state.withLock { $0.pushRegistration = registration }
    }

    func failNextFind(with error: MobileError) {
        state.withLock { $0.findFailures.append(error) }
    }

    func moveSession(_ sessionId: UInt64, to projectId: String) {
        state.withLock { state in
            guard let index = state.sessions.firstIndex(where: { $0.id == sessionId }) else { return }
            state.sessions[index] = Fixtures.session(sessionId, project: projectId, title: state.sessions[index].title)
        }
    }

    var supportsPushNotifications: Bool {
        state.withLock { $0.supportsPush }
    }

    func findSession(_ sessionId: UInt64) async throws -> Session? {
        try checkOpen()
        return try state.withLock { state in
            state.findAttempts += 1
            if !state.findFailures.isEmpty { throw state.findFailures.removeFirst() }
            return state.sessions.first { $0.id == sessionId }
        }
    }

    func registerPush(token: String, environment: PushEnvironment) async throws -> PushRegistration {
        try checkOpen()
        return state.withLock { state in
            state.registeredTokens.append(token)
            return state.pushRegistration
        }
    }

    func unregisterPush() async throws {
        try checkOpen()
        state.withLock { $0.unregisterCount += 1 }
    }

    func setActivity(_ activity: Activity) {
        state.withLock { $0.activity = activity }
    }

    func activity() async throws -> Activity {
        state.withLock { $0.activity }
    }

    func acknowledgeActivity(eventIds: [UInt64]) async throws {
        state.withLock { state in
            state.acknowledged += eventIds
            state.activity.events.removeAll { eventIds.contains($0.id) }
        }
    }

    func channel(for sessionId: UInt64) -> FakeTerminalChannel? {
        state.withLock { $0.channels[sessionId] }
    }

    var serverVersion: String {
        "test"
    }

    func projects() async throws -> [ServerProject] {
        try checkOpen()
        return state.withLock { $0.projects }
    }

    func sessions(projectId: String) async throws -> [Session] {
        try checkOpen()
        return state.withLock { state in state.sessions.filter { $0.projectId == projectId } }
    }

    func createSession(projectId: String, size: TerminalGridSize) async throws -> Session {
        try checkOpen()
        return state.withLock { state in
            let session = Fixtures.session(state.nextSessionID, project: projectId)
            state.nextSessionID += 1
            state.sessions.append(session)
            state.created.append(size)
            return session
        }
    }

    func endSession(_ sessionId: UInt64) async throws {
        try checkOpen()
        state.withLock { state in
            state.ended.append(sessionId)
            state.sessions.removeAll { $0.id == sessionId }
        }
    }

    func attach(sessionId: UInt64, size: TerminalGridSize) async throws -> any ServerTerminalChannel {
        try checkOpen()
        return try state.withLock { state -> FakeTerminalChannel in
            if let failure = state.attachFailures.removeValue(forKey: sessionId) {
                throw failure
            }
            let channel = FakeTerminalChannel(sessionId: sessionId, screen: Fixtures.screen(title: "shell \(sessionId)"))
            state.channels[sessionId] = channel
            state.attached.append(sessionId)
            return channel
        }
    }

    func files(projectId: String) throws -> any ServerProjectFiles {
        projectFiles(projectId)
    }

    func git(projectId: String) throws -> any ServerGitRepository {
        FakeGitRepository()
    }

    func projectFiles(_ projectId: String) -> FakeProjectFiles {
        state.withLock { state in
            if let existing = state.files[projectId] { return existing }
            let files = FakeProjectFiles()
            state.files[projectId] = files
            return files
        }
    }

    func disconnect() {
        state.withLock { $0.isDisconnected = true }
    }

    private func checkOpen() throws {
        guard state.withLock({ $0.isDisconnected }) else { return }
        throw MobileError.Disconnected
    }
}

final class FakeServerConnector: ServerConnector {
    private let state: Mutex<State>

    struct State {
        var outcomes: [Result<FakeServerConnection, MobileError>]
        var handlers: [@Sendable (ConnectionEvent) -> Void] = []
    }

    init(outcomes: [Result<FakeServerConnection, MobileError>]) {
        state = Mutex(State(outcomes: outcomes))
    }

    var connectCount: Int {
        state.withLock { $0.handlers.count }
    }

    func connect(
        to credential: ServerCredential,
        events: @escaping @Sendable (ConnectionEvent) -> Void
    ) async throws -> any ServerConnection {
        let outcome = state.withLock { state -> Result<FakeServerConnection, MobileError> in
            state.handlers.append(events)
            return state.outcomes.isEmpty ? .failure(.Unreachable(reason: "no more outcomes")) : state.outcomes.removeFirst()
        }
        return try outcome.get()
    }

    func emit(_ event: ConnectionEvent, fromAttempt attempt: Int? = nil) {
        let handler = state.withLock { state in
            attempt.map { state.handlers[$0 - 1] } ?? state.handlers.last
        }
        handler?(event)
    }
}

final class FakeProjectFiles: ServerProjectFiles {
    private let watches = Mutex((watched: 0, unwatched: 0))

    var watchCount: Int {
        watches.withLock { $0.watched }
    }

    var unwatchCount: Int {
        watches.withLock { $0.unwatched }
    }

    func list(path: String) async throws -> [FileEntry] {
        throw MobileError.Unsupported
    }

    func stat(path: String) async throws -> FileInfo {
        throw MobileError.Unsupported
    }

    func readText(path: String) async throws -> String {
        throw MobileError.Unsupported
    }

    func readBytes(path: String) async throws -> Data {
        throw MobileError.Unsupported
    }

    func writeText(path: String, text: String) async throws -> String {
        throw MobileError.Unsupported
    }

    func createDirectory(path: String) async throws -> String {
        throw MobileError.Unsupported
    }

    func rename(path: String, name: String) async throws -> String {
        throw MobileError.Unsupported
    }

    func moveFiles(paths: [String], into directory: String) async throws -> [String] {
        throw MobileError.Unsupported
    }

    func deleteFiles(paths: [String]) async throws {
        throw MobileError.Unsupported
    }

    func watch() {
        watches.withLock { $0.watched += 1 }
    }

    func unwatch() {
        watches.withLock { $0.unwatched += 1 }
    }
}

final class FakeGitRepository: ServerGitRepository {
    func summary() async throws -> GitSummary? {
        throw MobileError.Unsupported
    }

    func status(includePullRequest: Bool) async throws -> GitStatus {
        throw MobileError.Unsupported
    }

    func branches() async throws -> [GitBranch] {
        throw MobileError.Unsupported
    }

    func diff(path: String, staged: Bool, lineLimit: UInt32?) async throws -> GitDiff {
        throw MobileError.Unsupported
    }

    func commit(message: String, stageAll: Bool) async throws {
        throw MobileError.Unsupported
    }

    func pull() async throws {
        throw MobileError.Unsupported
    }

    func push(setUpstream: Bool) async throws {
        throw MobileError.Unsupported
    }

    func switchBranch(name: String) async throws {
        throw MobileError.Unsupported
    }

    func createBranch(name: String) async throws {
        throw MobileError.Unsupported
    }

    func createPullRequest(title: String, body: String, baseBranch: String?, draft: Bool) async throws -> GitPullRequest {
        throw MobileError.Unsupported
    }

    func mergePullRequest(number: UInt64, method: GitMergeMethod, deleteBranch: Bool, expectedHead: String?) async throws {
        throw MobileError.Unsupported
    }

    func worktrees() async throws -> [GitWorktree] {
        throw MobileError.Unsupported
    }

    func createWorktree(branch: String, base: String?) async throws -> ServerProject {
        throw MobileError.Unsupported
    }

    func registerWorktree(directory: String) async throws -> ServerProject {
        throw MobileError.Unsupported
    }

    func inspectWorktreeRemoval() async throws -> WorktreeRemoval {
        throw MobileError.Unsupported
    }

    func removeWorktree(expected: WorktreeRemoval) async throws {
        throw MobileError.Unsupported
    }
}
