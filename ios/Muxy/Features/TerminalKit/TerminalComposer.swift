import Foundation
import Observation

@MainActor
@Observable
final class TerminalComposer {
    private(set) var isOpen = false
    var draft = ""

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func toggle() {
        isOpen.toggle()
    }

    func finishSending() {
        draft = ""
        isOpen = false
    }

    nonisolated static let clearLine = TerminalKeyStroke(.character("u"), modifiers: .control)

    nonisolated static func payload(for text: String, bracketedPaste: Bool) -> [UInt8] {
        let pasted = pasteSafe(text)
        let body = bracketedPaste ? bracketedPasteStart + pasted + bracketedPasteEnd : pasted
        return [clearLineByte] + Array(body.utf8) + [carriageReturn]
    }

    nonisolated private static func pasteSafe(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\r").replacingOccurrences(of: "\n", with: "\r")
        return String(String.UnicodeScalarView(lines.unicodeScalars.filter { !isEscapeOrC1($0) }))
    }

    nonisolated private static func isEscapeOrC1(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 0x1B || (0x80...0x9F).contains(scalar.value)
    }

    nonisolated private static let clearLineByte: UInt8 = 0x15
    nonisolated private static let carriageReturn: UInt8 = 0x0D
    nonisolated private static let bracketedPasteStart = "\u{1B}[200~"
    nonisolated private static let bracketedPasteEnd = "\u{1B}[201~"
}
