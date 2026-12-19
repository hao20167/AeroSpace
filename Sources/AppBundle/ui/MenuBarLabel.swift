import Common
import Foundation
import SwiftUI

@MainActor
struct MenuBarLabel: View {
    @Environment(\.colorScheme) var menuColorScheme: ColorScheme
    @EnvironmentObject var viewModel: TrayMenuModel
    let color: Color?
    let style: MenuBarStyle?

    let hStackSpacing = CGFloat(6)
    let itemSize = CGFloat(40)
    let itemBorderSize = CGFloat(3)
    let itemCornerRadius = CGFloat(6)

    private var finalColor: Color {
        return color ?? (menuColorScheme == .dark ? Color.white : Color.black)
    }

    init(style: MenuBarStyle? = nil, color: Color? = nil) {
        self.style = style
        self.color = color
    }

    var body: some View {
        if #available(macOS 14, *) { // https://github.com/nikitabobko/AeroSpace/issues/1122
            switch menuBarImage {
                case let image?: Image(nsImage: image)

                // In case image can't be rendered fallback to plain text
                case nil: Text(viewModel.trayText)
            }
        } else { // #macos13 and lower
            Text(viewModel.trayText)
        }
    }

    /// menuBarContent is twice as big as the menu bar item.
    /// Draw it separately for every kind of connected displays, because downscaled text is blurry on non-Retina displays
    private var menuBarImage: NSImage? {
        let renderer = ImageRenderer(content: menuBarContent)
        let image = NSImage()
        for displayScale in NSScreen.screens.map(\.backingScaleFactor).toSet() {
            renderer.scale = displayScale / 2
            guard let cgImage = renderer.cgImage else { return nil }
            let representation = NSBitmapImageRep(cgImage: cgImage)
            representation.size = NSSize(width: CGFloat(cgImage.width) / displayScale, height: CGFloat(cgImage.height) / displayScale)
            image.addRepresentation(representation)
            image.size = representation.size
        }
        image.accessibilityDescription = viewModel.trayText
        return image.representations.isEmpty ? nil : image
    }

    var menuBarContent: some View {
        return HStack(spacing: hStackSpacing) {
            if viewModel.lastReloadConfigContainedWarnings {
                Image(systemName: "exclamationmark.triangle.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(finalColor)
                    .frame(width: itemSize, height: itemSize)
            }
            let style = style ?? viewModel.experimentalUISettings.displayStyle
            switch style {
                case .monospacedText: getText(for: .monospaced)
                case .systemText: getText(for: .default)
                case .squares: squares
                case .i3:
                    squares
                    let workspaces = viewModel.workspaces.filter { !$0.isEffectivelyEmpty && !$0.isVisible }
                    if !workspaces.isEmpty {
                        otherWorkspaces(with: workspaces)
                    }
                case .i3Ordered:
                    modeView
                    ForEach(orderedWorkspaces, id: \.name) { item in
                        let trayItem = TrayItem(
                            type: .workspace,
                            name: item.name,
                            isActive: item.isFocused,
                            hasFullscreenWindows: item.hasFullscreenWindows,
                        )
                        itemView(for: trayItem)
                            .opacity(item.isVisible ? 1 : 0.5)
                    }
                case .minimal:
                    modeView
                    HStack(spacing: 2) {
                        ForEach(orderedWorkspaces, id: \.name) { minimalItemView(for: $0) }
                    }
            }
        }
    }

    private func getText(for design: Font.Design) -> some View {
        Text(viewModel.trayText)
            .font(.system(.largeTitle, design: design))
            .foregroundStyle(finalColor)
    }

    private var orderedWorkspaces: [WorkspaceViewModel] {
        viewModel.workspaces.filter { !$0.isEffectivelyEmpty || $0.isVisible }
    }

    @ViewBuilder
    private var modeView: some View {
        if let modeItem = viewModel.trayItems.first(where: { $0.type == .mode }) {
            itemView(for: modeItem)
            modeSeparator(with: .monospaced)
        }
    }

    /// Looks like regular menu bar text. Only the focused workspace has a background
    private func minimalItemView(for item: WorkspaceViewModel) -> some View {
        Text(item.hasFullscreenWindows ? "[\(item.name)]" : item.name)
            .font(.system(.largeTitle, weight: item.isFocused ? .semibold : .medium))
            .foregroundStyle(finalColor.opacity(item.isVisible ? 1 : 0.55))
            .padding(.horizontal, 9)
            .frame(minWidth: 38, minHeight: 36, maxHeight: 36)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(finalColor.opacity(item.isFocused ? 0.18 : 0))
            }
    }

    private var squares: some View {
        ForEach(viewModel.trayItems, id: \.id) { item in
            itemView(for: item)
            if item.type == .mode {
                modeSeparator(with: .monospaced)
            }
        }
    }

    private func otherWorkspaces(with otherWorkspaces: [WorkspaceViewModel]) -> some View {
        Group {
            Text("|")
                .font(.system(.largeTitle))
                .foregroundStyle(finalColor)
                .bold()
                .padding(.bottom, 6)
            ForEach(otherWorkspaces, id: \.name) { item in
                itemView(for: TrayItem(type: .workspace, name: item.name, isActive: false, hasFullscreenWindows: item.hasFullscreenWindows))
            }
        }
        .opacity(0.6)
    }

    private func modeSeparator(with design: Font.Design) -> some View {
        Text(":")
            .font(.system(.largeTitle, design: design))
            .foregroundStyle(finalColor)
            .bold()
    }

    @ViewBuilder
    fileprivate func itemView(for item: TrayItem) -> some View {
        let view = itemSubView(for: item)
        if item.hasFullscreenWindows {
            let strokeStyle = StrokeStyle(lineWidth: 2, lineCap: .square, lineJoin: .miter, miterLimit: 10, dash: [10, 5], dashPhase: 3)
            view
                .padding(4)
                .overlay {
                    RoundedRectangle(cornerRadius: itemCornerRadius, style: .continuous)
                        .strokeBorder(finalColor, style: strokeStyle)
                }
        } else {
            view
        }
    }

    @ViewBuilder
    fileprivate func itemSubView(for item: TrayItem) -> some View {
        // If workspace name contains emojis we use the plain emoji in text to avoid visibility issues scaling the emoji to fit the squares
        if item.name.containsEmoji() {
            Text(item.name)
                .font(.system(.largeTitle))
                .foregroundStyle(finalColor)
                .frame(height: itemSize)
        } else {
            if let imageName = item.systemImageName {
                Image(systemName: imageName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(finalColor)
                    .frame(width: itemSize, height: itemSize)
            } else {
                let text = Text(item.name)
                    .font(.system(.largeTitle))
                    .bold()
                    .padding(.horizontal, itemBorderSize * 2)
                    .frame(height: itemSize)
                if item.isActive {
                    ZStack {
                        text.background {
                            RoundedRectangle(cornerRadius: itemCornerRadius, style: .circular)
                        }
                        text.blendMode(.destinationOut)
                    }
                    .compositingGroup()
                    .foregroundStyle(finalColor)
                    .frame(height: itemSize)
                } else {
                    text.background {
                        RoundedRectangle(cornerRadius: itemCornerRadius, style: .continuous)
                            .strokeBorder(lineWidth: itemBorderSize)
                    }
                    .foregroundStyle(finalColor)
                    .frame(height: itemSize)
                }
            }
        }
    }
}

extension String {
    fileprivate func containsEmoji() -> Bool {
        unicodeScalars.contains { $0.properties.isEmoji && $0.properties.isEmojiPresentation }
    }
}
