import SwiftUI

extension EnvironmentValues {
    @Entry var terminalKeyboardVisible: Binding<Bool> = .constant(false)
}

struct TerminalTabPager<Item: Identifiable, Page: View>: View where Item.ID == UUID {
    let tabs: [Item]
    let selectedTabID: UUID?
    let onSelect: (Item) -> Void
    let accessory: (Item) -> TerminalAccessoryModel?
    @ViewBuilder let page: (Item) -> Page

    @AppStorage(AppSettingKey.autoFocusTerminal) private var autoFocus = false
    @State private var keyboardOverride: Bool?

    var selectedAccessory: TerminalAccessoryModel? {
        tabs.first { $0.id == selectedTabID }.flatMap(accessory)
    }

    private var keyboard: Binding<Bool> {
        let preference = $keyboardOverride
        let defaultValue = autoFocus
        return Binding(get: { preference.wrappedValue ?? defaultValue }, set: { preference.wrappedValue = $0 })
    }

    var body: some View {
        GeometryReader { geometry in
            TabView(selection: selection) {
                ForEach(tabs) { tab in
                    page(tab)
                        .tabPage(isActive: tab.id == selectedTabID)
                        .tag(Optional(tab.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .environment(\.terminalKeyboardVisible, keyboard)
        .overlay {
            if let model = selectedAccessory {
                TerminalKeypad(model: model, keyboardVisible: keyboard)
                    .padding(.horizontal, PageMargin.horizontal)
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
