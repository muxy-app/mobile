import SwiftUI

struct TerminalIsland<Surface: View, Overlay: View>: View {
    let background: Color
    let isFollowing: Bool
    let jumpToLive: () -> Void
    @ViewBuilder let surface: () -> Surface
    @ViewBuilder let overlay: () -> Overlay

    @Environment(\.terminalKeyboardOffset) private var keyboardOffset

    private let inset: CGFloat = 8
    private let keypadGap: CGFloat = 10
    private let shape = RoundedRectangle(cornerRadius: SurfaceCorner.card, style: .continuous)

    var body: some View {
        GeometryReader { area in
            let visibleHeight = max(0, area.size.height - keyboardOffset)
            surface()
                .frame(height: max(0, area.size.height - 2 * inset))
                .frame(height: max(0, visibleHeight - 2 * inset), alignment: .top)
                .clipped()
                .padding(inset)
                .frame(width: area.size.width, height: visibleHeight, alignment: .top)
                .overlay { overlay() }
                .overlay(alignment: .bottomTrailing) {
                    if !isFollowing {
                        JumpToLiveButton(action: jumpToLive)
                            .padding(PageMargin.horizontal)
                    }
                }
                .clipShape(shape)
                .contentShape(shape)
                .background {
                    shape.fill(background).glassEffect(.regular, in: shape)
                }
        }
        .padding(.bottom, TerminalAccessoryBar.height + keypadGap)
    }
}
