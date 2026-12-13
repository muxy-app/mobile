import PhotosUI
import SwiftUI

struct TerminalScreenView: View {
    let controller: TerminalController
    let settings: AppSettings
    let isDisconnected: Bool

    @Environment(\.appTheme) private var theme
    @State private var isPickingImages = false
    @State private var pickedImages: [PhotosPickerItem] = []

    var body: some View {
        TerminalIsland(
            background: ThemeColor(rgb: theme.terminalPalette.background).color,
            isFollowing: controller.mode == .live && controller.isFollowing,
            jumpToLive: controller.returnToLive
        ) {
            TerminalSurfaceRepresentable(
                controller: controller,
                palette: theme.terminalPalette,
                useNerdFont: settings.useNerdFont,
                onPickImages: { isPickingImages = true }
            )
        } overlay: {
            overlay
            notices
        }
        .photosPicker(
            isPresented: $isPickingImages,
            selection: $pickedImages,
            maxSelectionCount: TerminalImageLoader.pickerSelectionLimit,
            matching: .images
        )
        .onChange(of: pickedImages) { _, items in
            guard !items.isEmpty else { return }
            pickedImages = []
            sendPickedImages(items)
        }
    }

    private var notices: some View {
        VStack(spacing: 8) {
            if controller.canFitToPhone, !isDisconnected {
                FitToPhoneButton(action: controller.fitToPhone)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if controller.showsHistoryStart {
                noticeView("Start of history")
            }
            if let notice = controller.sendingImagesNotice {
                noticeView(notice)
            }
            if let notice = controller.notice {
                noticeView(notice)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func sendPickedImages(_ items: [PhotosPickerItem]) {
        controller.sendImages { await TerminalImageLoader.images(from: items) }
    }

    @ViewBuilder
    private var overlay: some View {
        if isDisconnected {
            ThemedEmptyState(
                title: "Disconnected",
                systemImage: "wifi.slash",
                message: "Reconnect to continue using this terminal."
            )
            .background(theme.groupedBackground)
        } else {
            phaseOverlay
        }
    }

    @ViewBuilder
    private var phaseOverlay: some View {
        switch controller.phase {
        case .waiting, .creating, .attaching:
            if controller.cachedScreen == nil {
                loadingState
            }
        case let .failed(message):
            ThemedEmptyState(title: "Terminal Unavailable", systemImage: "exclamationmark.triangle", message: message) {
                Button("Try Again", action: controller.retry)
                    .buttonStyle(ThemedBorderedButtonStyle())
            }
            .background(theme.groupedBackground)
        case .live, .ended:
            EmptyView()
        }
    }

    private var loadingState: some View {
        ProgressView()
            .tint(theme.accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.groupedBackground)
    }

    private func noticeView(_ text: String) -> some View {
        TerminalNotice(text: text)
            .padding(.top, 12)
            .allowsHitTesting(false)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

private struct TerminalSurfaceRepresentable: UIViewRepresentable {
    let controller: TerminalController
    let palette: ThemePalette
    let useNerdFont: Bool
    let onPickImages: () -> Void

    func makeUIView(context: Context) -> TerminalSurfaceView {
        TerminalSurfaceView(controller: controller, theme: palette, useNerdFont: useNerdFont)
    }

    func updateUIView(_ view: TerminalSurfaceView, context: Context) {
        view.onPickImages = onPickImages
        let keyboard = context.environment.terminalKeyboardVisible
        view.update(
            theme: palette,
            useNerdFont: useNerdFont,
            keyboardVisible: keyboard.wrappedValue,
            isActive: context.environment.isActiveTabPage,
            onKeyboardDismissed: { keyboard.wrappedValue = false }
        )
        let offset = context.environment.terminalKeyboardOffset
        context.animate { view.setKeyboardOffset(offset) }
    }

    static func dismantleUIView(_ view: TerminalSurfaceView, coordinator: ()) {
        view.detachFromController()
    }
}
