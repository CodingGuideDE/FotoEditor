import DesignSystem
import EditModel
import Library
import RenderEngine
import SwiftUI

/// Where an opened photo starts its zoom into the editor: the visible thumbnail's frame in
/// window coordinates and the thumbnail itself.
public struct PhotoOpenOrigin {
    public let frame: CGRect
    public let image: CGImage?
}

/// One thumbnail in the library grid. It fills its grid cell, square (cropped) or in the
/// photo's own aspect ratio. A click opens the photo; ⌘-click or the round button that appears
/// on hover selects it (like in Finder). The file name shows on hover.
struct PhotoTile: View {
    let asset: PhotoAsset
    let thumbnails: ThumbnailCache
    let isSelected: Bool
    let isSquare: Bool
    /// Edge length (points) to decode the thumbnail at; one of `DS.Size.libraryThumbnailDecodeSizes`.
    let decodeSize: CGFloat
    /// Number of photos the "Remove" menu item applies to (the selection, if this tile is in it).
    let removalCount: Int
    /// A closing photo zooms into this tile: its picture is hidden and its frame reported.
    var isZoomTarget = false
    var onZoomTargetFrame: (CGRect) -> Void = { _ in }
    let onOpen: (PhotoOpenOrigin) -> Void
    let onToggleSelection: () -> Void
    let onRemove: () -> Void

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: CGImage?
    @State private var didFail = false
    @State private var isHovered = false
    /// Last measured frame of the visible picture. A plain reference, so scrolling doesn't
    /// re-render the tile; only read when the photo is opened.
    @State private var frameBox = FrameBox()

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { picture }
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .highPriorityGesture(TapGesture().modifiers(.command).onEnded(onToggleSelection))
            .contextMenu { menu }
            .onHover { isHovered = $0 }
            .animation(DS.Motion.standard, value: isHovered)
            .animation(DS.Motion.standard, value: isSelected)
            .animation(reduceMotion ? nil : DS.Motion.gridReflow, value: isSquare)
            .help(asset.fileName)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(asset.fileName)
            .accessibilityValue(accessibilityValue)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityHint(String(localized: "Opens the photo in the editor", bundle: .module))
            .accessibilityAction(.default, open)
            .accessibilityAction(named: selectTitle, onToggleSelection)
            .accessibilityAction(named: String(localized: "Remove from Library", bundle: .module), onRemove)
            // Re-runs when the edit changes. The cache keeps the unedited thumbnail; the edit is
            // rendered on top so a changed recipe never shows a stale image.
            .task(id: ThumbnailKey(id: asset.id, recipeData: asset.recipeData, decodeSize: decodeSize)) {
                await load()
            }
    }

    /// The visible picture: square or in the photo's aspect ratio, with ring, badges and name.
    private var picture: some View {
        Color.thumbnailPlaceholder
            .aspectRatio(isSquare ? 1 : imageAspect, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: displayScale)
                        .resizable()
                        .scaledToFill()
                        .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace))
                } else if didFail {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(Color.textSecondary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.thumbnail))
            .overlay(alignment: .bottom) { fileName }
            .overlay(alignment: .bottomTrailing) { badges }
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.thumbnail)
                    .strokeBorder(
                        Color.accentColor,
                        lineWidth: isSelected ? DS.Size.selectionStroke : DS.Size.highlightStroke
                    )
                    .opacity(isHovered || isSelected ? 1 : 0)
            }
            .overlay(alignment: .topLeading) { selectButton }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                frameBox.rect = $0
                if isZoomTarget { onZoomTargetFrame($0) }
            }
            .scaleEffect(scale)
            .opacity(isZoomTarget ? 0 : 1)
            .onChange(of: isZoomTarget, initial: true) {
                if isZoomTarget, frameBox.rect != .zero { onZoomTargetFrame(frameBox.rect) }
            }
    }

    private var scale: CGFloat {
        if isSelected { return DS.Motion.thumbnailSelectedScale }
        return isHovered && !reduceMotion ? DS.Motion.thumbnailHoverScale : 1
    }

    private var imageAspect: CGFloat {
        guard let image, image.height > 0 else { return 1 }
        return CGFloat(image.width) / CGFloat(image.height)
    }

    /// File name on a dark scrim, sliding in on hover. Replaces the always-visible caption.
    private var fileName: some View {
        Text(asset.fileName)
            .font(.captionText)
            .foregroundStyle(Color.badgeText)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Spacing.s)
            .padding(.top, DS.Spacing.xl)
            .padding(.bottom, DS.Spacing.s)
            .background(LinearGradient(colors: [.clear, .thumbnailScrim], startPoint: .top, endPoint: .bottom))
            .clipShape(
                UnevenRoundedRectangle(
                    bottomLeadingRadius: DS.Radius.thumbnail, bottomTrailingRadius: DS.Radius.thumbnail)
            )
            .opacity(isHovered ? 1 : 0)
            .offset(y: isHovered || reduceMotion ? 0 : DS.Spacing.xs)
            .allowsHitTesting(false)
    }

    /// Round button to select without ⌘; shown on hover and while selected.
    private var selectButton: some View {
        Button(action: onToggleSelection) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.badgeText, Color.accentColor)
                .font(.thumbnailSelectSymbol)
                .shadow(color: .thumbnailScrim, radius: DS.Spacing.xxs)
                .frame(width: DS.Size.thumbnailSelectButton, height: DS.Size.thumbnailSelectButton)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(DS.Spacing.xxs)
        .opacity(isHovered || isSelected ? 1 : 0)
        .scaleEffect(isHovered || isSelected || reduceMotion ? 1 : 0.8)
        .help(selectTitle)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var badges: some View {
        HStack(spacing: DS.Spacing.xs) {
            if asset.isEdited {
                badge(Image(systemName: "slider.horizontal.3"))
            }
            if let count = asset.versionCount, count > 1 {
                badge(Label("\(count)", systemImage: "square.stack").labelStyle(.titleAndIcon))
                    .help(String(localized: "\(count) versions", bundle: .module))
            }
            if asset.isRAW {
                badge(Text(verbatim: "RAW"))
            }
        }
        .padding(DS.Spacing.s)
        .opacity(isHovered ? 0 : 1)
        .allowsHitTesting(false)
    }

    private func badge(_ content: some View) -> some View {
        content
            .font(.captionText.weight(.semibold))
            .foregroundStyle(Color.badgeText)
            .padding(.horizontal, DS.Spacing.xs)
            .padding(.vertical, DS.Spacing.xxs)
            .background(Color.badgeBackground, in: RoundedRectangle(cornerRadius: DS.Radius.small))
    }

    @ViewBuilder private var menu: some View {
        Button(String(localized: "Open", bundle: .module), action: open)
        Button(selectTitle, action: onToggleSelection)
        Divider()
        Button(role: .destructive, action: onRemove) {
            Text(
                removalCount > 1
                    ? String(localized: "Remove \(removalCount) Photos from Library", bundle: .module)
                    : String(localized: "Remove from Library", bundle: .module))
        }
    }

    private var selectTitle: String {
        isSelected ? String(localized: "Deselect", bundle: .module) : String(localized: "Select", bundle: .module)
    }

    private var accessibilityValue: String {
        var parts: [String] = []
        if asset.isEdited { parts.append(String(localized: "Edited", bundle: .module)) }
        if let count = asset.versionCount, count > 1 {
            parts.append(String(localized: "\(count) versions", bundle: .module))
        }
        if asset.isRAW { parts.append("RAW") }
        return parts.joined(separator: ", ")
    }

    private func open() {
        onOpen(PhotoOpenOrigin(frame: frameBox.rect, image: image))
    }

    private func load() async {
        let original = await thumbnails.thumbnail(
            id: asset.id, bookmarkData: asset.bookmarkData, maxPixelSize: decodeSize * displayScale)
        guard !Task.isCancelled else { return }
        didFail = original == nil
        guard let original else {
            image = nil
            return
        }
        let rendered = await ThumbnailRenderer.render(original, recipe: savedRecipe) ?? original
        guard !Task.isCancelled else { return }
        if image == nil {
            withAnimation(DS.Motion.thumbnailAppear) { image = rendered }
        } else {
            image = rendered
        }
    }

    private struct ThumbnailKey: Hashable {
        let id: UUID
        let recipeData: Data?
        let decodeSize: CGFloat
    }

    /// The saved edit; neutral if there is none or it cannot be read.
    private var savedRecipe: EditRecipe {
        guard let data = asset.recipeData else { return EditRecipe() }
        return (try? RecipeCoder.decode(data)) ?? EditRecipe()
    }
}

/// Holds a frame without making the view depend on it.
private final class FrameBox {
    var rect: CGRect = .zero
}
