import SwiftUI
import Testing
import UIKit
@testable import Muxy

@MainActor
struct TerminalKeypadTests {
    @Test func theKeypadTracksTheKeyboardAndPassesTerminalTouchesThrough() async throws {
        let bar = UIHostingConfiguration { EmptyView() }.makeContentView()
        let container = TerminalKeypad.Container(keypad: bar)
        container.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
        try await Fixtures.terminalWindow().addSubview(container)
        defer { container.removeFromSuperview() }
        container.layoutIfNeeded()
        let bottom = try #require(container.constraints.first {
            $0.firstItem === bar && $0.firstAttribute == .bottom &&
                $0.secondItem === container.keyboardLayoutGuide && $0.secondAttribute == .top
        })
        #expect(bottom.constant == 0)
        #expect(bar.frame == CGRect(x: 0, y: 528, width: 390, height: 72))
        bottom.constant = -300
        container.layoutIfNeeded()
        #expect(bar.frame == CGRect(x: 0, y: 228, width: 390, height: 72))
        #expect(container.point(inside: CGPoint(x: 200, y: 260), with: nil))
        #expect(!container.point(inside: CGPoint(x: 200, y: 100), with: nil))
        #expect(!container.point(inside: CGPoint(x: 200, y: 555), with: nil))
    }

    @Test func theKeypadStaysInsideTheDetailColumnAsTheSidebarChanges() {
        let bar = UIHostingConfiguration { EmptyView() }.makeContentView()
        let container = TerminalKeypad.Container(keypad: bar)
        for leftEdge: CGFloat in [0, 320, 0] {
            container.frame = CGRect(x: leftEdge, y: 0, width: 1024 - leftEdge, height: 900)
            container.layoutIfNeeded()
            #expect(bar.frame.minX + container.frame.minX == leftEdge)
            #expect(bar.frame.maxX + container.frame.minX == 1024)
        }
    }

    @Test(arguments: [true, false])
    func theKeypadBridgesFocusOnlyForAnOpenKeyboard(visible: Bool) async throws {
        let window = try await Fixtures.terminalWindow()
        let source = UITextField()
        source.inputView = UIView()
        let first = TerminalAccessoryModel()
        first.input = source
        let bar = UIHostingConfiguration { EmptyView() }.makeContentView()
        let keypad = TerminalKeypad.Container(keypad: bar)
        window.addSubview(source)
        window.addSubview(keypad)
        defer {
            keypad.removeFromSuperview()
            source.removeFromSuperview()
        }
        keypad.select(first, keyboardVisible: visible)
        try #require(source.becomeFirstResponder())
        keypad.select(TerminalAccessoryModel(), keyboardVisible: visible)
        #expect(keypad.isFirstResponder == visible)
        #expect(source.isFirstResponder != visible)
    }

    @Test func switchingTabsRoutesKeysAndModifiersOnlyToTheSelectedTerminal() throws {
        let server = ServerController(
            serverID: "test",
            serverName: "Test",
            connector: FakeServerConnector(outcomes: []),
            credentialProvider: { Fixtures.credential() }
        )
        let channels = [1, 2].map { FakeTerminalChannel(sessionId: UInt64($0), screen: Fixtures.screen()) }
        let tabs = channels.map { TerminalController(projectID: "muxy", sessionID: $0.sessionId, server: server) }
        let surfaces = zip(tabs, channels).map { tab, channel in
            tab.didAttach(channel, size: TerminalGridSize(columns: 80, rows: 24))
            return TerminalSurfaceView(controller: tab, theme: .muxy, useNerdFont: false)
        }
        defer { surfaces.forEach { $0.detachFromController() } }

        func selected(_ id: UUID?) -> TerminalAccessoryModel? {
            TerminalTabPager(tabs: tabs, selectedTabID: id, onSelect: { _ in }, accessory: { $0.accessory }) { _ in
                EmptyView()
            }.selectedAccessory
        }

        let first = try #require(selected(tabs[0].id))
        first.modifierArmed = true
        let second = try #require(selected(tabs[1].id))
        let bar = UIHostingConfiguration { EmptyView() }.makeContentView()
        let keypad = TerminalKeypad.Container(keypad: bar)
        keypad.select(first, keyboardVisible: true)
        keypad.select(second, keyboardVisible: true)
        keypad.insertText("a")
        keypad.deleteBackward()
        second.onKey?(.up)
        second.onText?("/")
        #expect(channels[0].sent.isEmpty)
        #expect(channels[1].sent == ["text:a", "key:backspace", "key:up", "text:/"])
        #expect(first.modifierArmed)
        selected(tabs[0].id)?.onKey?(.up)
        #expect(channels[0].sent == ["key:ctrl+up"])
        #expect(!first.modifierArmed)
        #expect(selected(nil) == nil)
        #expect(selected(UUID()) == nil)
    }
}
