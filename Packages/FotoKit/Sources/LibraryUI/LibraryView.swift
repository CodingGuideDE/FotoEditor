import DesignSystem
import Library
import SwiftUI

/// Start screen: a sidebar with the library's collections and the photos as a thumbnail grid,
/// grouped by day. Clicking a thumbnail opens it, ⌘-click or the round button on a hovered
/// thumbnail selects it; dropping files only imports them (the drop itself is handled by the
/// window, see RootView). Photos whose original is unreachable (disconnected drive) are not shown.
public struct LibraryView: View {
    private let library: PhotoLibrary
    private let thumbnails: ThumbnailCache
    private let isDropTargeted: Bool
    @Binding private var selection: Set<UUID>
    @Binding private var thumbnailSize: CGFloat
    private let scrollTarget: UUID?
    /// Photo whose thumbnail a closing photo zooms into: hidden meanwhile, its frame reported.
    private let zoomTarget: UUID?
    private let onZoomTargetFrame: (CGRect) -> Void
    private let onImport: () -> Void
    private let onOpen: (PhotoAsset, PhotoOpenOrigin) -> Void
    private let onRemove: (Set<UUID>) -> Void

    @AppStorage("library.collection") private var collection: LibraryCollection = .all
    @AppStorage("library.sortOrder") private var sortOrder: LibrarySortOrder = .importDate
    @AppStorage("library.squareThumbnails") private var isSquare = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - thumbnailSize: Minimum edge length of a grid cell, in `DS.Size.libraryThumbnailRange`.
    ///   - scrollTarget: Photo to scroll to when the library appears (the one just closed).
    ///   - zoomTarget: Photo whose thumbnail is hidden while the closing photo zooms into it;
    ///     `onZoomTargetFrame` receives its frame in global coordinates.
    ///   - onRemove: Asks to remove the photos with these IDs from the library (the caller
    ///     confirms first). The original files are never touched.
    public init(
        library: PhotoLibrary, thumbnails: ThumbnailCache, isDropTargeted: Bool = false,
        selection: Binding<Set<UUID>>, thumbnailSize: Binding<CGFloat>, scrollTarget: UUID? = nil,
        zoomTarget: UUID? = nil, onZoomTargetFrame: @escaping (CGRect) -> Void = { _ in },
        onImport: @escaping () -> Void, onOpen: @escaping (PhotoAsset, PhotoOpenOrigin) -> Void,
        onRemove: @escaping (Set<UUID>) -> Void
    ) {
        self.library = library
        self.thumbnails = thumbnails
        self.isDropTargeted = isDropTargeted
        self._selection = selection
        self._thumbnailSize = thumbnailSize
        self.scrollTarget = scrollTarget
        self.zoomTarget = zoomTarget
        self.onZoomTargetFrame = onZoomTargetFrame
        self.onImport = onImport
        self.onOpen = onOpen
        self.onRemove = onRemove
    }

    public var body: some View {
        NavigationSplitView {
            LibrarySidebar(library: library, collection: $collection)
                .navigationSplitViewColumnWidth(
                    min: DS.Size.librarySidebarMin, ideal: DS.Size.librarySidebarIdeal, max: DS.Size.librarySidebarMax)
        } detail: {
            detail
        }
        // SPEC: DESIGN_GUIDELINES.md §3.1 lets the library follow the system appearance;
        // until the light theme exists it matches the (dark) editor.
        .preferredColorScheme(.dark)
    }

    private var detail: some View {
        let shown = LibraryArrangement.filter(library.availableAssets, by: collection)
        let sections = LibraryArrangement.sections(of: shown, sortedBy: sortOrder)
        return ZStack {
            Color.canvasBackground
            // Until the first availability check finished, show neither the grid nor the empty
            // state, so the empty state never flashes up for a full library.
            if library.availableIDs == nil {
                EmptyView()
            } else if library.availableAssets.isEmpty {
                LibraryEmptyView(onImport: onImport)
            } else if sections.isEmpty {
                ContentUnavailableView(
                    collection.emptyTitle, systemImage: collection.systemImage,
                    description: Text(collection.emptyMessage))
            } else {
                grid(sections)
            }
            if isDropTargeted {
                dropZone.transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if !selection.isEmpty {
                selectionBar
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(DS.Motion.standard, value: isDropTargeted)
        .animation(DS.Motion.selectionBar, value: selection.isEmpty)
        .navigationTitle(collection.title)
        .navigationSubtitle(String(localized: "\(shown.count) photos", bundle: .module))
        .toolbar { toolbar }
    }

    // MARK: Grid

    private func grid(_ sections: [LibrarySection]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: thumbnailSize), spacing: DS.Size.libraryGridSpacing)],
                    spacing: DS.Size.libraryGridSpacing,
                    pinnedViews: [.sectionHeaders]
                ) {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.assets) { asset in
                                tile(asset)
                                    .id(asset.id)
                                    .transition(
                                        reduceMotion
                                            ? .opacity
                                            : .scale(scale: DS.Motion.tileRemovalScale).combined(with: .opacity))
                            }
                        } header: {
                            if let day = section.day {
                                SectionHeading(day: day, count: section.assets.count)
                            }
                        }
                    }
                }
                .padding(.horizontal, DS.Spacing.xl)
                .padding(.top, sortOrder == .name ? DS.Spacing.l : 0)
                .padding(.bottom, DS.Size.selectionBarClearance)
            }
            .onAppear {
                if let scrollTarget { proxy.scrollTo(scrollTarget, anchor: .center) }
            }
        }
        .animation(reduceMotion ? nil : DS.Motion.gridReflow, value: sections.map { $0.assets.map(\.id) })
        .animation(reduceMotion ? nil : DS.Motion.gridReflow, value: thumbnailSize)
        // Esc clears the selection (in the editor, Esc closes the photo instead).
        .onExitCommand { selection = [] }
    }

    private func tile(_ asset: PhotoAsset) -> some View {
        let ids = selection.contains(asset.id) ? selection : [asset.id]
        return PhotoTile(
            asset: asset, thumbnails: thumbnails, isSelected: selection.contains(asset.id), isSquare: isSquare,
            decodeSize: decodeSize, removalCount: ids.count, isZoomTarget: zoomTarget == asset.id,
            onZoomTargetFrame: onZoomTargetFrame,
            onOpen: { onOpen(asset, $0) },
            onToggleSelection: { toggle(asset.id) },
            onRemove: { onRemove(ids) })
    }

    /// The smallest decode size that covers the current cell size.
    private var decodeSize: CGFloat {
        let sizes = DS.Size.libraryThumbnailDecodeSizes
        return sizes.first { $0 >= thumbnailSize } ?? sizes.last ?? thumbnailSize
    }

    private func toggle(_ id: UUID) {
        if selection.contains(id) {
            selection.remove(id)
        } else {
            selection.insert(id)
        }
    }

    // MARK: Overlays

    /// Floating bar for the selection: count, deselect, remove (DESIGN_GUIDELINES.md §2.2).
    private var selectionBar: some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(String(localized: "\(selection.count) selected", bundle: .module))
                .font(.controlLabel.weight(.semibold))
                .monospacedDigit()
                .padding(.horizontal, DS.Spacing.m)
            Button(String(localized: "Deselect All", bundle: .module)) { selection = [] }
                .keyboardShortcut(.cancelAction)
            Button(String(localized: "Remove from Library…", bundle: .module), role: .destructive) {
                onRemove(selection)
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .padding(DS.Spacing.xs)
        .glassEffect(.regular, in: Capsule())
        .padding(.bottom, DS.Spacing.xl)
    }

    private var dropZone: some View {
        RoundedRectangle(cornerRadius: DS.Radius.large)
            .fill(Color.dropTargetFill)
            .strokeBorder(
                Color.accentColor,
                style: StrokeStyle(lineWidth: DS.Size.highlightStroke, dash: DS.Size.dropTargetDash)
            )
            .overlay {
                Label(String(localized: "Add to Library", bundle: .module), systemImage: "plus.circle.fill")
                    .font(.controlLabel.weight(.semibold))
                    .padding(.horizontal, DS.Spacing.l)
                    .padding(.vertical, DS.Spacing.s)
                    .glassEffect(.regular, in: Capsule())
            }
            .padding(DS.Spacing.xl)
            .allowsHitTesting(false)
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Picker(String(localized: "Thumbnails", bundle: .module), selection: $isSquare) {
                Image(systemName: "square.grid.2x2")
                    .accessibilityLabel(String(localized: "Square Thumbnails", bundle: .module))
                    .help(String(localized: "Square Thumbnails", bundle: .module))
                    .tag(true)
                Image(systemName: "aspectratio")
                    .accessibilityLabel(String(localized: "Original Aspect Ratio", bundle: .module))
                    .help(String(localized: "Original Aspect Ratio", bundle: .module))
                    .tag(false)
            }
            .pickerStyle(.segmented)
        }
        ToolbarItem(placement: .primaryAction) {
            Slider(
                value: $thumbnailSize, in: DS.Size.libraryThumbnailRange
            ) {
                Text(String(localized: "Thumbnail Size", bundle: .module))
            } minimumValueLabel: {
                Image(systemName: "photo").imageScale(.small)
                    .frame(width: DS.Size.libraryThumbnailSliderIcon, height: DS.Size.libraryThumbnailSliderIcon)
            } maximumValueLabel: {
                Image(systemName: "photo").imageScale(.large)
                    .frame(width: DS.Size.libraryThumbnailSliderIcon, height: DS.Size.libraryThumbnailSliderIcon)
            }
            .labelsHidden()
            // The toolbar capsule is rounded: keep the icons clear of its ends.
            .padding(.horizontal, DS.Spacing.s)
            .frame(width: DS.Size.libraryThumbnailSlider)
            .help(String(localized: "Thumbnail Size", bundle: .module))
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker(String(localized: "Sort By", bundle: .module), selection: $sortOrder) {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label(String(localized: "Sort By", bundle: .module), systemImage: "arrow.up.arrow.down")
            }
            .help(String(localized: "Sort By", bundle: .module))
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            if library.isImporting {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(String(localized: "Importing…", bundle: .module))
                    .help(String(localized: "Importing…", bundle: .module))
            } else {
                Button(action: onImport) {
                    Label(String(localized: "Import Photos…", bundle: .module), systemImage: "plus")
                }
                .help(String(localized: "Import Photos…", bundle: .module))
            }
        }
    }
}

/// Pinned day heading above a group of thumbnails ("Today", "3 December 2026").
private struct SectionHeading: View {
    let day: Date
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
            Text(title)
                .font(.librarySectionTitle)
            Text(String(localized: "\(count) photos", bundle: .module))
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
            Spacer()
        }
        .padding(.horizontal, DS.Spacing.xl)
        .padding(.top, DS.Spacing.m)
        .padding(.bottom, DS.Spacing.s)
        .background(Color.libraryHeaderBackground)
        .background(.ultraThinMaterial)
        // Spans the whole width although the grid has side padding.
        .padding(.horizontal, -DS.Spacing.xl)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today", bundle: .module) }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday", bundle: .module) }
        return day.formatted(.dateTime.day().month(.wide).year())
    }
}

/// Sidebar of the library: its collections with photo counts.
private struct LibrarySidebar: View {
    let library: PhotoLibrary
    @Binding var collection: LibraryCollection

    var body: some View {
        List(selection: Binding<LibraryCollection?>(get: { collection }, set: { if let new = $0 { collection = new } }))
        {
            Section(String(localized: "Library", bundle: .module)) {
                ForEach(LibraryCollection.allCases) { item in
                    Label(item.title, systemImage: item.systemImage)
                        .badge(LibraryArrangement.filter(library.availableAssets, by: item).count)
                        .tag(item)
                }
            }
        }
        .listStyle(.sidebar)
    }
}

extension LibraryCollection {
    var title: String {
        switch self {
        case .all: String(localized: "All Photos", bundle: .module)
        case .lastImport: String(localized: "Last Import", bundle: .module)
        case .edited: String(localized: "Edited", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .all: "photo.on.rectangle"
        case .lastImport: "clock.arrow.circlepath"
        case .edited: "slider.horizontal.3"
        }
    }

    var emptyTitle: String {
        switch self {
        case .all, .lastImport: String(localized: "No Photos", bundle: .module)
        case .edited: String(localized: "No Edited Photos", bundle: .module)
        }
    }

    var emptyMessage: String {
        switch self {
        case .all, .lastImport: String(localized: "Imported photos appear here.", bundle: .module)
        case .edited: String(localized: "Photos you edit appear here.", bundle: .module)
        }
    }
}

extension LibrarySortOrder {
    var title: String {
        switch self {
        case .importDate: String(localized: "Import Date", bundle: .module)
        case .date: String(localized: "Capture Date", bundle: .module)
        case .name: String(localized: "Name", bundle: .module)
        }
    }
}

#Preview("Empty") {
    if let library = try? PhotoLibrary.inMemory() {
        LibraryView(
            library: library, thumbnails: ThumbnailCache(), selection: .constant([]), thumbnailSize: .constant(170),
            onImport: {}, onOpen: { _, _ in }, onRemove: { _ in }
        )
        .frame(width: 1024, height: 700)
    }
}
