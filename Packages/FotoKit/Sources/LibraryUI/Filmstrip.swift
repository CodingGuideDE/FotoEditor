import DesignSystem
import EditModel
import Library
import RenderEngine
import SwiftUI

/// Strip of thumbnails below the editor canvas for jumping between photos without going back
/// to the library (DESIGN_GUIDELINES.md §2.1). Shows the photos in the library's order: the
/// collection and sorting chosen there. If the open photo isn't in that collection, it shows
/// all photos instead.
public struct Filmstrip: View {
    private let library: PhotoLibrary
    private let thumbnails: ThumbnailCache
    private let currentID: UUID?
    private let onSelect: (PhotoAsset) -> Void

    @AppStorage(LibraryDisplayOrder.collectionKey) private var collection: LibraryCollection = .all
    @AppStorage(LibraryDisplayOrder.sortOrderKey) private var sortOrder: LibrarySortOrder = .importDate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        library: PhotoLibrary, thumbnails: ThumbnailCache, currentID: UUID?,
        onSelect: @escaping (PhotoAsset) -> Void
    ) {
        self.library = library
        self.thumbnails = thumbnails
        self.currentID = currentID
        self.onSelect = onSelect
    }

    public var body: some View {
        let photos = LibraryDisplayOrder.photos(
            in: library, collection: collection, sortedBy: sortOrder, containing: currentID)
        let index = photos.firstIndex { $0.id == currentID }
        HStack(spacing: DS.Spacing.s) {
            stepButton(
                String(localized: "Previous Photo", bundle: .module), systemImage: "chevron.left",
                target: index.flatMap { photos.indices.contains($0 - 1) ? photos[$0 - 1] : nil })
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: DS.Spacing.s) {
                        ForEach(photos) { asset in
                            FilmstripThumbnail(
                                asset: asset, thumbnails: thumbnails, isCurrent: asset.id == currentID,
                                onSelect: { onSelect(asset) }
                            )
                            .id(asset.id)
                        }
                    }
                    .padding(.vertical, DS.Spacing.xxs)
                }
                .scrollIndicators(.never)
                .onAppear {
                    if let currentID { proxy.scrollTo(currentID, anchor: .center) }
                }
                .onChange(of: currentID) { _, newID in
                    guard let newID else { return }
                    withAnimation(reduceMotion ? nil : DS.Motion.standard) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }
            if let index {
                Text(String(localized: "\(index + 1) of \(photos.count)", bundle: .module))
                    .font(.captionText)
                    .monospacedDigit()
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize()
            }
            stepButton(
                String(localized: "Next Photo", bundle: .module), systemImage: "chevron.right",
                target: index.flatMap { photos.indices.contains($0 + 1) ? photos[$0 + 1] : nil })
        }
        .padding(.horizontal, DS.Spacing.m)
        .frame(height: DS.Filmstrip.height)
        .background(Color.panelBackground)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Filmstrip", bundle: .module))
    }

    private func stepButton(_ title: String, systemImage: String, target: PhotoAsset?) -> some View {
        Button {
            if let target { onSelect(target) }
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: DS.Size.toolTabHitArea, height: DS.Size.toolTabHitArea)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(target == nil)
        .help(title)
    }
}

/// The photo order shared by the library grid, the filmstrip and next/previous photo.
public enum LibraryDisplayOrder {
    static let collectionKey = "library.collection"
    static let sortOrderKey = "library.sortOrder"

    /// The photos in the library's current order, as chosen in the library (stored in user
    /// defaults). Falls back to all photos if `currentID` isn't in the chosen collection.
    @MainActor
    public static func photos(in library: PhotoLibrary, containing currentID: UUID?) -> [PhotoAsset] {
        let defaults = UserDefaults.standard
        let collection = defaults.string(forKey: collectionKey).flatMap(LibraryCollection.init) ?? .all
        let sortOrder = defaults.string(forKey: sortOrderKey).flatMap(LibrarySortOrder.init) ?? .importDate
        return photos(in: library, collection: collection, sortedBy: sortOrder, containing: currentID)
    }

    @MainActor
    static func photos(
        in library: PhotoLibrary, collection: LibraryCollection, sortedBy sortOrder: LibrarySortOrder,
        containing currentID: UUID?
    ) -> [PhotoAsset] {
        let available = library.availableAssets
        let ordered = LibraryArrangement.displayOrder(of: available, in: collection, sortedBy: sortOrder)
        guard let currentID, collection != .all, !ordered.contains(where: { $0.id == currentID }) else {
            return ordered
        }
        return LibraryArrangement.displayOrder(of: available, in: .all, sortedBy: sortOrder)
    }
}

/// One photo in the filmstrip: dimmed unless it is the open one.
private struct FilmstripThumbnail: View {
    let asset: PhotoAsset
    let thumbnails: ThumbnailCache
    let isCurrent: Bool
    let onSelect: () -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            Color.thumbnailPlaceholder
                .overlay {
                    if let image {
                        Image(decorative: image, scale: displayScale)
                            .resizable()
                            .scaledToFill()
                            .transition(.opacity)
                    }
                }
                .frame(width: DS.Filmstrip.thumbnail.width, height: DS.Filmstrip.thumbnail.height)
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.thumbnail))
                .overlay {
                    RoundedRectangle(cornerRadius: DS.Radius.thumbnail)
                        .strokeBorder(Color.accentColor, lineWidth: DS.Size.highlightStroke)
                        .opacity(isCurrent ? 1 : 0)
                }
                .opacity(isCurrent ? 1 : (isHovered ? DS.Filmstrip.hoverOpacity : DS.Filmstrip.inactiveOpacity))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(DS.Motion.standard, value: isHovered)
        .animation(DS.Motion.standard, value: isCurrent)
        .help(asset.fileName)
        .accessibilityLabel(asset.fileName)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .task(id: ThumbnailKey(id: asset.id, recipeData: asset.recipeData)) { await load() }
    }

    private struct ThumbnailKey: Hashable {
        let id: UUID
        let recipeData: Data?
    }

    /// Uses the library grid's smallest decode size, so thumbnails seen there come from the cache.
    private func load() async {
        let size = DS.Size.libraryThumbnailDecodeSizes.first ?? DS.Filmstrip.thumbnail.width
        guard
            let original = await thumbnails.thumbnail(
                id: asset.id, bookmarkData: asset.bookmarkData, maxPixelSize: size * displayScale)
        else { return }
        let recipe = asset.recipeData.flatMap { try? RecipeCoder.decode($0) } ?? EditRecipe()
        let rendered = await ThumbnailRenderer.render(original, recipe: recipe) ?? original
        guard !Task.isCancelled else { return }
        withAnimation(DS.Motion.standard) { image = rendered }
    }
}
