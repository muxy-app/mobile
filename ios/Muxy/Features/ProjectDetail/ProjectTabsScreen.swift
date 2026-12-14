import SwiftUI

nonisolated enum ProjectTabsStatus: Equatable, Sendable {
    case loading
    case ready
    case disconnected
}

struct ProjectTabsScreen<Item: TabStripItem, Page: View>: View where Item.ID == UUID {
    let title: String
    let connectionName: String
    let tabs: [Item]
    let selectedTabID: Item.ID?
    let status: ProjectTabsStatus
    let onSelect: (Item) -> Void
    let onClose: (Item) -> Void
    let onCreate: () -> Void
    let accessory: (Item) -> TerminalAccessoryModel?
    @ViewBuilder let page: (Item) -> Page

    @Environment(\.appTheme) private var theme
    @Environment(\.activeTabReporter) private var activeTabReporter

    var body: some View {
        VStack(spacing: 0) {
            if !tabs.isEmpty {
                TabStripView(
                    tabs: tabs,
                    selectedTabID: selectedTabID,
                    onSelect: onSelect,
                    onClose: onClose,
                    onCreate: onCreate
                )
            }

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tabPageChrome(theme)
        .ignoresSafeArea(.keyboard)
        .screenTitle(title)
        .onChange(of: selectedTabID, initial: true) { previous, current in
            report(previous: previous, current: current)
        }
        .onDisappear {
            selectedTabID.map(activeTabReporter.clear)
        }
    }

    private func report(previous: UUID?, current: UUID?) {
        if let current {
            activeTabReporter.select(current)
            return
        }
        previous.map(activeTabReporter.clear)
    }

    @ViewBuilder
    private var content: some View {
        if tabs.isEmpty {
            emptyState
        } else {
            TerminalTabPager(
                tabs: tabs,
                selectedTabID: selectedTabID,
                onSelect: onSelect,
                accessory: accessory,
                page: page
            )
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch status {
        case .loading:
            loadingState
        case .ready:
            ThemedEmptyState(
                title: "No Tabs",
                systemImage: "macwindow",
                message: "Create a tab to get started."
            ) {
                Button("New Tab", action: onCreate)
                    .buttonStyle(ThemedProminentButtonStyle())
            }
        case .disconnected:
            ThemedEmptyState(
                title: "Not Connected",
                systemImage: "wifi.slash",
                message: "Reconnect to \(connectionName) to see this project."
            )
        }
    }

    private var loadingState: some View {
        ProgressView()
            .tint(theme.accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
