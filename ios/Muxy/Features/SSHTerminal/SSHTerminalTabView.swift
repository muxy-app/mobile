import SwiftUI

struct SSHTerminalTabView: View {
    @Bindable var session: SSHTerminalSession

    @Environment(\.appTheme) private var appTheme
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
                attachViewport: attachViewport
            )
            .padding(TerminalViewportState.contentInset)
            .overlay { overlay }
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch session.state {
        case .connecting, .idle:
            ProgressView()
                .tint(appTheme.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(appTheme.groupedBackground)
        case .disconnected:
            stateOverlay(
                title: "Disconnected",
                systemImage: "wifi.slash",
                message: "The SSH session ended."
            )
        case let .failed(error):
            stateOverlay(
                title: "Connection Failed",
                systemImage: "exclamationmark.triangle",
                message: error.message
            )
        case .connected:
            EmptyView()
        }
    }

    private func stateOverlay(title: String, systemImage: String, message: String) -> some View {
        ThemedEmptyState(title: title, systemImage: systemImage, message: message) {
            Button("Retry") { session.retry() }
                .buttonStyle(ThemedBorderedButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(appTheme.groupedBackground)
    }
}
