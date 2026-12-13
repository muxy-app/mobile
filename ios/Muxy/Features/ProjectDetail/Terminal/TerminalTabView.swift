import SwiftUI

struct TerminalTabView: View {
    @Bindable var session: TerminalSession

    @Environment(\.appTheme) private var appTheme
    @Environment(\.isActiveTabPage) private var isActive
    @AppStorage(AppSettingKey.autoFocusTerminal) private var autoFocusTerminal = false
    @State private var useNerdFont = AppSettings.storedUseNerdFont()
    @State private var fontSize = TerminalFont.defaultSize

    var body: some View {
        terminalSurface
            .onAppear { session.useClientTheme(ClientTerminalTheme(palette: appTheme.terminalPalette)) }
            .onChange(of: appTheme) { _, newValue in
                session.useClientTheme(ClientTerminalTheme(palette: newValue.terminalPalette))
            }
    }

    private var terminalSurface: some View {
        TerminalIsland(
            background: session.theme.background,
            jumpToLive: session.isFollowingBottom ? nil : { session.requestJumpToBottom() }
        ) { attachViewport in
            TerminalViewContainer(
                session: session,
                theme: session.theme,
                fontSize: fontSize,
                useNerdFont: useNerdFont,
                autoFocusTerminal: autoFocusTerminal,
                isActive: isActive,
                attachViewport: attachViewport
            )
            .padding(TerminalViewportState.contentInset)
            .overlay { overlay }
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
