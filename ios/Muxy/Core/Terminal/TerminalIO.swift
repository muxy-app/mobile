import Foundation
import SwiftTerm

@MainActor
protocol TerminalIO: TerminalAccessoryOwner {
    var theme: TerminalTheme { get }
    var isFollowingBottom: Bool { get }
    var canCopySelection: Bool { get }
    var viewport: TerminalViewportHostView? { get set }

    func terminalDidLayout()
    func terminalDidResize(cols: Int, rows: Int)
    func sendBytes(_ slice: ArraySlice<UInt8>)
    func sendText(_ text: String)
    func sendKey(_ key: TerminalKey)
    func paste()
    func copySelection()
    func setTitle(_ title: String)
    func userScrolled(toPosition position: Double)
    func requestJumpToBottom()
}

extension TerminalIO {
    var view: TerminalView? { viewport?.terminalView }
}

@MainActor
protocol TerminalScrollForwarding: AnyObject {
    @discardableResult
    func forwardTerminalScroll(deltaX: Double, deltaY: Double, precise: Bool) -> Bool
}
