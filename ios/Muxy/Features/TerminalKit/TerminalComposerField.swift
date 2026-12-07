import SwiftUI

struct TerminalComposerField: View {
    @Bindable var composer: TerminalComposer
    @Binding var isFocused: Bool
    let onSend: () -> Void

    @FocusState private var fieldFocused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Write a prompt…", text: $composer.draft, axis: .vertical)
                .lineLimit(1...6)
                .font(.body)
                .textInputAutocapitalization(.sentences)
                .focused($fieldFocused)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityLabel("Composer")
            sendButton
        }
        .padding(.horizontal, PageMargin.horizontal)
        .padding(.top, 10)
        .task { fieldFocused = isFocused }
        .onChange(of: isFocused) { _, focused in fieldFocused = focused }
        .onChange(of: fieldFocused) { _, focused in isFocused = focused }
    }

    private var sendButton: some View {
        Button(action: onSend) {
            Image(systemName: "arrow.up")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color(uiColor: .systemBackground))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.primary).interactive(), in: Circle())
        .disabled(!composer.canSend)
        .opacity(composer.canSend ? 1 : 0.45)
        .accessibilityLabel("Send to Terminal")
    }
}
