import Foundation
import MuxyMobile
import Testing
@testable import Muxy

@MainActor
struct TerminalComposerSendingTests {
    private let size = TerminalGridSize(columns: 50, rows: 20)

    private func settle(_ condition: () -> Bool) async {
        for _ in 0..<400 where !condition() {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    private struct LiveTerminal {
        let server: ServerController
        let terminal: TerminalController
        let channel: FakeTerminalChannel
    }

    private func liveTerminal() async throws -> LiveTerminal {
        let connection = FakeServerConnection(sessions: [Fixtures.session(1)])
        let server = ServerController(
            serverID: "server-1",
            serverName: "Studio",
            connector: FakeServerConnector(outcomes: [.success(connection)]),
            credentialProvider: { Fixtures.credential() },
            schedule: ReconnectSchedule(initialDelays: [.milliseconds(5)], steadyDelay: .milliseconds(5), afterRestart: .milliseconds(5))
        )
        server.setWantsConnection(true)
        await settle { server.phase == .connected }
        let model = server.projectModel(for: "muxy")
        model.setVisible(true)
        await settle { !model.tabs.isEmpty }
        let tab = try #require(model.tabs.first)
        model.select(tab)
        tab.viewportDidChange(size)
        await settle { tab.isLive }
        return LiveTerminal(server: server, terminal: tab, channel: try #require(connection.channel(for: 1)))
    }

    @Test func sendingClearsTheLinePastesTheDraftAndPressesEnter() async throws {
        let live = try await liveTerminal()
        live.terminal.composer.toggle()
        live.terminal.composer.draft = "Refactor this\nand add tests"
        live.terminal.setModifierArmed(true)
        live.terminal.submitComposer()
        #expect(live.channel.inputs == [
            "key:ctrl+character(text: \"u\")",
            "paste:Refactor this\nand add tests",
            "key:enter",
        ])
        #expect(live.terminal.composer.draft.isEmpty)
        #expect(!live.terminal.composer.isOpen)
        #expect(live.terminal.modifierArmed)
    }

    @Test func aBlankDraftSendsNothing() async throws {
        let live = try await liveTerminal()
        live.terminal.composer.draft = "  \n"
        live.terminal.submitComposer()
        #expect(live.channel.inputs.isEmpty)
        #expect(live.terminal.composer.draft == "  \n")
    }

    @Test func aDetachedTerminalKeepsTheDraft() {
        let server = ServerController(
            serverID: "server-1",
            serverName: "Studio",
            connector: FakeServerConnector(outcomes: []),
            credentialProvider: { Fixtures.credential() },
            schedule: ReconnectSchedule(initialDelays: [.milliseconds(5)], steadyDelay: .milliseconds(5), afterRestart: .milliseconds(5))
        )
        let terminal = TerminalController(projectID: "muxy", sessionID: 1, server: server)
        terminal.composer.toggle()
        terminal.composer.draft = "Keep me"
        terminal.submitComposer()
        #expect(terminal.composer.draft == "Keep me")
        #expect(terminal.composer.isOpen)
        #expect(terminal.notice == TerminalController.composerOfflineNotice)
    }

    @Test func aDraftTooLargeToPasteIsKept() async throws {
        let live = try await liveTerminal()
        let draft = String(repeating: "a", count: TerminalController.maximumInputBytes)
        live.terminal.composer.draft = draft
        live.terminal.submitComposer()
        #expect(live.channel.inputs.isEmpty)
        #expect(live.terminal.composer.draft == draft)
        #expect(live.terminal.notice == TerminalController.pasteTooLargeNotice)
    }
}
