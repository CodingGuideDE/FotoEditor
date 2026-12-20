import Foundation

/// The collections in the library sidebar (DESIGN_GUIDELINES.md §2.2).
// SPEC: Favorites and albums need catalog fields that don't exist yet (PRODUCT_SPEC §10, P1);
// the sidebar shows them once they do.
public enum LibraryCollection: String, CaseIterable, Identifiable, Sendable {
    case all
    /// The photos of the most recent import (one import shares one `importDate`).
    case lastImport
    case edited

    public var id: String { rawValue }
}

/// Order of the library grid (PRODUCT_SPEC §10).
// SPEC: Sorting by rating follows once ratings exist (PRODUCT_SPEC §9, P1).
public enum LibrarySortOrder: String, CaseIterable, Identifiable, Sendable {
    /// Most recently imported first, grouped by the day of the import. The default.
    case importDate
    /// Newest capture first (import date without EXIF date), grouped by day.
    case date
    /// File name, A to Z, without groups.
    case name

    public var id: String { rawValue }
}

/// One group of the library grid: the photos of one day, or all photos when sorted by name.
public struct LibrarySection: Identifiable {
    /// Stable per day, so SwiftUI keeps headers and tiles in place when photos are added.
    public let id: String
    /// Start of the day the photos were taken or imported (by sort order); `nil` for the
    /// ungrouped name order.
    public let day: Date?
    public let assets: [PhotoAsset]
}

extension PhotoAsset {
    /// The date the library sorts and groups by: when the photo was taken, or, without EXIF
    /// date, when it was imported.
    public var displayDate: Date { captureDate ?? importDate }
}

/// Filters, sorts and groups catalog entries for the library grid. Pure, so it is testable
/// without a store.
public enum LibraryArrangement {
    /// The photos of `assets` in `collection`.
    public static func filter(_ assets: [PhotoAsset], by collection: LibraryCollection) -> [PhotoAsset] {
        switch collection {
        case .all:
            return assets
        case .edited:
            return assets.filter(\.isEdited)
        case .lastImport:
            guard let latest = assets.map(\.importDate).max() else { return [] }
            return assets.filter { $0.importDate == latest }
        }
    }

    /// `assets` sorted by `order`, as sections. Sorting by a date groups the photos by calendar
    /// day, newest first; sorting by name gives a single section.
    public static func sections(
        of assets: [PhotoAsset], sortedBy order: LibrarySortOrder, calendar: Calendar = .current
    ) -> [LibrarySection] {
        guard !assets.isEmpty else { return [] }
        switch order {
        case .name:
            let sorted = assets.sorted { lhs, rhs in
                let result = lhs.fileName.localizedStandardCompare(rhs.fileName)
                return result == .orderedSame ? lhs.id.uuidString < rhs.id.uuidString : result == .orderedAscending
            }
            return [LibrarySection(id: "name", day: nil, assets: sorted)]
        case .date, .importDate:
            let date: (PhotoAsset) -> Date = order == .date ? { $0.displayDate } : { $0.importDate }
            let sorted = assets.sorted { lhs, rhs in
                if date(lhs) != date(rhs) { return date(lhs) > date(rhs) }
                // Within one import (same date), in capture order, then by name.
                if lhs.displayDate != rhs.displayDate { return lhs.displayDate < rhs.displayDate }
                return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
            }
            var sections: [LibrarySection] = []
            var current: (day: Date, assets: [PhotoAsset])?
            for asset in sorted {
                let day = calendar.startOfDay(for: date(asset))
                if current?.day == day {
                    current?.assets.append(asset)
                } else {
                    if let current { sections.append(section(current.day, current.assets)) }
                    current = (day, [asset])
                }
            }
            if let current { sections.append(section(current.day, current.assets)) }
            return sections
        }
    }

    /// The photos in the order the library grid shows them: filtered by `collection`, sorted
    /// and grouped like `sections(of:sortedBy:)`, as one flat list (filmstrip, next/previous photo).
    public static func displayOrder(
        of assets: [PhotoAsset], in collection: LibraryCollection, sortedBy order: LibrarySortOrder,
        calendar: Calendar = .current
    ) -> [PhotoAsset] {
        sections(of: filter(assets, by: collection), sortedBy: order, calendar: calendar).flatMap(\.assets)
    }

    /// The photo `offset` places after the one with `id` in `ordered` (negative: before), or
    /// `nil` at either end or when `id` isn't in the list.
    public static func neighbor(of id: UUID, offset: Int, in ordered: [PhotoAsset]) -> PhotoAsset? {
        guard let index = ordered.firstIndex(where: { $0.id == id }) else { return nil }
        let target = index + offset
        return ordered.indices.contains(target) ? ordered[target] : nil
    }

    private static func section(_ day: Date, _ assets: [PhotoAsset]) -> LibrarySection {
        LibrarySection(id: "day-\(Int(day.timeIntervalSinceReferenceDate))", day: day, assets: assets)
    }
}
