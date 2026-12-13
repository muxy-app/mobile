import SwiftUI

extension EnvironmentValues {
    @Entry var isActiveTabPage = false
    @Entry var terminalKeyboardVisible: Binding<Bool> = .constant(false)
    @Entry var terminalKeyboardOffset: CGFloat = 0
}

struct TerminalTabPager<Item: Identifiable, Page: View>: View where Item.ID == UUID {
    let tabs: [Item]
    let selectedTabID: UUID?
    let onSelect: (Item) -> Void
    let accessory: (Item) -> TerminalAccessoryModel?
    @ViewBuilder let page: (Item) -> Page

    @AppStorage(AppSettingKey.autoFocusTerminal) private var autoFocus = false
    @State private var keyboardOverride: Bool?

    private var keyboardVisible: Binding<Bool> {
        Binding(get: { keyboardOverride ?? autoFocus }, set: { keyboardOverride = $0 })
    }

    var body: some View {
        GeometryReader { visible in
            GeometryReader { full in
                TabView(selection: selection) {
                    ForEach(tabs) { tab in
                        page(tab)
                            .padding(.horizontal, PageMargin.horizontal)
                            .padding(.top, 8)
                            .environment(\.isActiveTabPage, tab.id == selectedTabID)
                            .tag(Optional(tab.id))
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .environment(\.terminalKeyboardVisible, keyboardVisible)
                .environment(\.terminalKeyboardOffset, max(0, full.size.height - visible.size.height))
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .overlay(alignment: .bottom) {
            if let selected = tabs.first(where: { $0.id == selectedTabID }), let model = accessory(selected) {
                TerminalAccessoryBar(model: model, keyboardVisible: keyboardVisible.wrappedValue) {
                    keyboardVisible.wrappedValue.toggle()
                }
            }
        }
    }

    private var selection: Binding<UUID?> {
        Binding(
            get: { selectedTabID },
            set: { id in
                guard id != selectedTabID, let tab = tabs.first(where: { $0.id == id }) else { return }
                onSelect(tab)
            }
        )
    }
}
