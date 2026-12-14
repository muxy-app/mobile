import SwiftUI

struct SSHTerminalView: View {
    @Environment(\.appTheme) private var theme
    @State var viewModel: SSHTerminalViewModel

    var body: some View {
        VStack(spacing: 0) {
            if !viewModel.tabs.isEmpty {
                TabStripView(
                    tabs: viewModel.tabs,
                    selectedTabID: viewModel.selectedTabID,
                    onSelect: { viewModel.select($0) },
                    onClose: { viewModel.closeTab($0) },
                    onCreate: { viewModel.createTab() }
                )
            }

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tabPageChrome(theme)
        .ignoresSafeArea(.keyboard)
        .screenTitle(viewModel.connectionName)
        .task { viewModel.start() }
        .onDisappear { viewModel.teardown() }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.tabs.isEmpty {
            emptyState
        } else {
            TerminalTabPager(
                tabs: viewModel.tabs,
                selectedTabID: viewModel.selectedTabID,
                onSelect: viewModel.select,
                accessory: { viewModel.terminalSession(for: $0).accessory }
            ) { tab in
                SSHTerminalTabView(session: viewModel.terminalSession(for: tab))
            }
        }
    }

    private var emptyState: some View {
        ThemedEmptyState(
            title: "No Tabs",
            systemImage: "terminal",
            message: "Create a tab to open a shell."
        ) {
            Button("New Tab") { viewModel.createTab() }
                .buttonStyle(ThemedProminentButtonStyle())
        }
    }
}
