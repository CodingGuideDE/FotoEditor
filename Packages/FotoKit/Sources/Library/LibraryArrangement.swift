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
    /// Newest first, grouped by day.
    case date
    /// File name, A to Z, without groups.
    case name

    public var id: String { rawValue }
}

/// One group of the library grid: the photos of one day, or all photos when sorted by name.
public struct LibrarySection: Identifiable {
    /// Stable per day, so SwiftUI keeps headers and tiles in place when photos are added.
    public let id: String
    /// Start of the day the photos were taken; `nil` for the ungrouped name order.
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

    /// `assets` sorted by `order`, as sections. Sorting by date groups the photos by calendar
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
        case .date:
            let sorted = assets.sorted { lhs, rhs in
                if lhs.displayDate != rhs.displayDate { return lhs.displayDate > rhs.displayDate }
                return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
            }
            var sections: [LibrarySection] = []
            var current: (day: Date, assets: [PhotoAsset])?
            for asset in sorted {
                let day = calendar.startOfDay(for: asset.displayDate)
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

    private static func section(_ day: Date, _ assets: [PhotoAsset]) -> LibrarySection {
        LibrarySection(id: "day-\(Int(day.timeIntervalSinceReferenceDate))", day: day, assets: assets)
    }
}
