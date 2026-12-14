import Observation
import UIKit

@MainActor
@Observable
final class TerminalAccessoryModel {
    private(set) var activeModifier: TerminalModifier = .ctrl
    var modifierArmed = false
    var canCopySelection = false
    let canAttachImages: Bool

    @ObservationIgnored weak var input: (UIView & UIKeyInput)?
    @ObservationIgnored var onKey: ((TerminalKey) -> Void)?
    @ObservationIgnored var onText: ((String) -> Void)?
    @ObservationIgnored var onPaste: (() -> Void)?
    @ObservationIgnored var onCopy: (() -> Void)?
    @ObservationIgnored var onAttachImages: (() -> Void)?

    init(canAttachImages: Bool = false) {
        self.canAttachImages = canAttachImages
    }

    func selectModifier(_ modifier: TerminalModifier) {
        activeModifier = modifier
        modifierArmed = false
    }
}

@MainActor
protocol TerminalAccessoryOwner: AnyObject {
    var accessory: TerminalAccessoryModel { get }
}

extension TerminalAccessoryOwner {
    var activeModifier: TerminalModifier { accessory.activeModifier }
    var modifierArmed: Bool { accessory.modifierArmed }

    func setModifierArmed(_ armed: Bool) {
        accessory.modifierArmed = armed
    }
}
