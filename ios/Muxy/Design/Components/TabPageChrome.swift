import SwiftUI

nonisolated enum SurfaceCorner {
    static let card: CGFloat = 24
    static let cardPadding: CGFloat = 11
    static let row: CGFloat = card - cardPadding
    static let segment: CGFloat = 4
    static let segmentGap: CGFloat = 2
    static let popover: CGFloat = 18
    static let popoverPadding: CGFloat = 8
    static let popoverRow: CGFloat = popover - popoverPadding
    static let thumbnail: CGFloat = 8
    static let appIcon: CGFloat = 36
}

nonisolated enum PageMargin {
    static let horizontal: CGFloat = 16
}

extension EnvironmentValues {
    @Entry var isActiveTabPage = true
}

extension View {
    func tabPage(isActive: Bool) -> some View {
        padding(.horizontal, PageMargin.horizontal)
            .padding(.top, 8)
            .environment(\.isActiveTabPage, isActive)
    }

    func tabPageChrome(_ theme: AppTheme) -> some View {
        background(theme.groupedBackground.ignoresSafeArea())
            .toolbarBackground(theme.groupedBackground, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
    }
}
