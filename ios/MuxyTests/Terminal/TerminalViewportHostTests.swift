import SwiftTerm
import SwiftUI
import Testing
import UIKit
@testable import Muxy

@MainActor
struct TerminalViewportHostTests {
    @Test(arguments: [true, false])
    func theFirstScreenClearsTheKeyboardRegardlessOfArrivalOrder(keyboardFirst: Bool) async throws {
        let host = await makeHost()
        let view = host.terminalView
        let rows = view.getTerminal().rows
        let snapshot = Data("\u{1B}[\(rows - 2);1Hprompt".utf8)
        if keyboardFirst { host.setKeyboardOffset(280) }
        TerminalOutputFeeder.applySnapshot(snapshot, into: view)
        if !keyboardFirst { host.setKeyboardOffset(280) }
        host.layoutIfNeeded()

        let cursor = try #require(view.cursorViewportFrame)
        #expect(view.frame.minY == -280)
        #expect(cursor.maxY + view.frame.minY <= host.bounds.height - 280)
        #expect(view.getTerminal().rows == rows)
        host.setKeyboardOffset(0)
        #expect(view.frame == host.bounds)
    }

    @Test func outputMovesTheCursorIntoViewWithoutAnotherKeyboardEvent() async throws {
        let host = await makeHost()
        let view = host.terminalView
        TerminalOutputFeeder.applySnapshot(Data("ready".utf8), into: view)
        host.setKeyboardOffset(280)
        #expect(view.frame.minY == 0)

        let output = Data("\u{1B}[\(view.getTerminal().rows);1Hnext".utf8)
        TerminalOutputFeeder.feedFollowingBottom(output, into: view, isFollowingBottom: true)
        host.layoutIfNeeded()
        let cursor = try #require(view.cursorViewportFrame)
        #expect(view.frame.minY < 0)
        #expect(cursor.maxY + view.frame.minY <= host.bounds.height - 280)
    }

    @Test func remountingAnSSHPageKeepsItsGridAndOnlyTheNewPageMovesIt() async throws {
        let connection = Connection(id: UUID(), name: "Test", host: "localhost", port: 22, kind: .ssh)
        let ssh = SSHSession(connection: connection, keychain: InMemoryKeychainStore())
        let session = SSHTerminalSession(tabID: UUID(), session: ssh)
        let window = try await Fixtures.terminalWindow()

        func mountPage() async -> UIViewController {
            let page = SSHTerminalTabView(session: session).environment(\.isActiveTabPage, false)
            let controller = UIHostingController(rootView: page)
            controller.safeAreaRegions = []
            controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
            window.addSubview(controller.view)
            controller.view.layoutIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            controller.view.layoutIfNeeded()
            return controller
        }

        let original = await mountPage()
        defer { original.view.removeFromSuperview() }
        let host = try #require(session.viewport)
        let first = try #require(host.superview as? TerminalViewportMount<TerminalViewportHostView>)
        let terminal = host.terminalView
        let rows = terminal.getTerminal().rows
        TerminalOutputFeeder.applySnapshot(Data("\u{1B}[\(rows);1Hprompt".utf8), into: terminal)
        first.setKeyboardOffset(280)
        #expect(terminal.frame == CGRect(x: 0, y: -280, width: 374, height: 502))

        let replacement = await mountPage()
        defer { replacement.view.removeFromSuperview() }
        let second = try #require(host.superview as? TerminalViewportMount<TerminalViewportHostView>)
        #expect(session.viewport === host)
        #expect(second !== first)
        #expect(first.viewport == nil)
        second.setKeyboardOffset(240)
        first.setKeyboardOffset(0)
        #expect(terminal.frame.minY == -240)
        #expect(terminal.getTerminal().rows == rows)
        #expect(terminal.getTerminal().getCursorLocation().y == rows - 1)
        second.setKeyboardOffset(0)
        #expect(terminal.frame == host.bounds)
    }

    private func makeHost() async -> TerminalViewportHostView {
        let font = TerminalFont.mono(size: TerminalFont.defaultSize, useNerdFont: false)
        let host = TerminalViewportHostView(terminalView: FollowAwareTerminalView(frame: .zero, font: font))
        host.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
        host.layoutIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        host.layoutIfNeeded()
        return host
    }
}
