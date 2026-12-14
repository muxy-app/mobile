import SwiftUI
import Testing
import UIKit
@testable import Muxy

@MainActor
struct KeyboardOverlapTests {
    private let bounds = CGRect(x: 0, y: 0, width: 390, height: 600)

    @Test func firstLayoutReservesTheKeypadBeforeMeasuringTheGrid() {
        let layout = TerminalIslandLayout(bounds: bounds, visibleHeight: 518)
        #expect(layout.hostFrame == CGRect(x: 0, y: 0, width: 390, height: 518))
        #expect(layout.hostFrame.height - 2 * TerminalViewportState.contentInset == 502)
        #expect(layout.keyboardOffset == 0)
    }

    @Test func overlapIsLimitedToThePaddedTerminal() {
        #expect(TerminalIslandLayout(bounds: bounds, visibleHeight: 620).keyboardOffset == 0)
        #expect(TerminalIslandLayout(bounds: bounds, visibleHeight: 0).keyboardOffset == 502)
        let tiny = TerminalIslandLayout(bounds: CGRect(x: 0, y: 0, width: 390, height: 50), visibleHeight: 0)
        #expect(tiny.hostFrame.height == 0)
        #expect(tiny.keyboardOffset == 0)
    }

    @Test func keyboardMovesTheClippingViewAndViewportWithoutResizingTheHost() async throws {
        let controller = TerminalIsland<EmptyView>.Controller()
        let root = try #require(controller.view)
        root.frame = bounds
        try await Fixtures.terminalWindow().addSubview(root)
        defer { root.removeFromSuperview() }
        controller.updateContent(.init(
            content: { _ in EmptyView() },
            theme: AppTheme(isDark: true, terminalPalette: .muxy),
            isActive: true,
            keyboardVisible: .constant(false),
            attachViewport: { [weak controller] in controller?.attachViewport($0) }
        ), background: .black)
        let viewport = RecordingViewport()
        controller.attachViewport(viewport)
        root.layoutIfNeeded()
        let host = try #require(controller.children.first?.view)
        let island = try #require(host.superview)
        let bottom = try #require(root.constraints.first {
            $0.firstItem === island && $0.firstAttribute == .bottom &&
                $0.secondItem === root.keyboardLayoutGuide && $0.secondAttribute == .top
        })
        #expect(island.clipsToBounds)
        #expect(bottom.constant == -82)
        #expect(island.frame.height == 518)
        #expect(viewport.offset == 0)

        for height: CGFloat in [100, 300, 180, 260, 0] {
            bottom.constant = -82 - height
            root.layoutIfNeeded()
            #expect(island.frame.maxY == 518 - height)
            #expect(host.frame == CGRect(x: 0, y: 0, width: 390, height: 518))
            #expect(viewport.offset == height)
        }
    }

    @Test func aLateViewportReceivesTheCurrentKeyboardOffset() async throws {
        let controller = TerminalIsland<EmptyView>.Controller()
        let root = try #require(controller.view)
        root.frame = bounds
        try await Fixtures.terminalWindow().addSubview(root)
        defer { root.removeFromSuperview() }
        let bottom = try #require(root.constraints.first {
            $0.firstAttribute == .bottom && $0.secondItem === root.keyboardLayoutGuide && $0.secondAttribute == .top
        })
        bottom.constant -= 280
        root.layoutIfNeeded()
        let viewport = RecordingViewport()
        controller.attachViewport(viewport)
        #expect(viewport.offset == 280)
    }
}

@MainActor
private final class RecordingViewport: UIView, TerminalIslandViewport {
    private(set) var offset: CGFloat?

    func setKeyboardOffset(_ offset: CGFloat) {
        self.offset = offset
    }
}
