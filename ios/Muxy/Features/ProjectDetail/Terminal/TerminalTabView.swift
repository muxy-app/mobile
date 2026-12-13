import SwiftUI

struct TerminalTabView: View {
    @Bindable var session: TerminalSession

    @Environment(\.appTheme) private var appTheme

    var body: some View {
        terminalSurface
            .onAppear { session.useClientTheme(ClientTerminalTheme(palette: appTheme.terminalPalette)) }
            .onChange(of: appTheme) { _, newValue in
                session.useClientTheme(ClientTerminalTheme(palette: newValue.terminalPalette))
            }
    }

    private var terminalSurface: some View {
        TerminalIsland(
            background: Color(session.theme.background),
            isFollowing: session.isFollowingBottom,
            jumpToLive: session.requestJumpToBottom
        ) {
            TerminalViewContainer(session: session, theme: session.theme)
        } overlay: {
            overlay
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch session.ownership {
        case let .controlledElsewhere(deviceName):
            controlledElsewhere(deviceName: deviceName)
        case .disconnected:
            ThemedEmptyState(
                title: "Disconnected",
                systemImage: "wifi.slash",
                message: "Reconnect to continue using this terminal."
            )
            .background(appTheme.groupedBackground)
        case .idle, .takingOver, .owned:
            EmptyView()
        }
    }

    private func controlledElsewhere(deviceName: String) -> some View {
        ThemedEmptyState(
            title: "Controlled on \(deviceName)",
            systemImage: "desktopcomputer",
            message: "This terminal is active on your Mac."
        ) {
            Button("Take Control", action: session.takeControl)
                .buttonStyle(ThemedProminentButtonStyle())
        }
        .background(appTheme.groupedBackground)
    }
}
