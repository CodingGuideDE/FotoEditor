import Foundation
import Testing

@testable import Library

@Suite struct LibraryArrangementTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func asset(_ name: String, captured: Date?, imported: Date, edited: Bool = false) -> PhotoAsset {
        let asset = PhotoAsset(
            bookmarkData: Data(), originalPath: "/photos/\(name)", fileName: name, importDate: imported,
            captureDate: captured, isRAW: false)
        if edited { asset.recipeData = Data("{}".utf8) }
        return asset
    }

    @Test func dateOrderGroupsByDayNewestFirst() {
        let a = asset("a.jpg", captured: date(3, 9), imported: date(8))
        let b = asset("b.jpg", captured: date(5, 10), imported: date(8))
        let c = asset("c.jpg", captured: date(5, 18), imported: date(8))
        let sections = LibraryArrangement.sections(of: [a, b, c], sortedBy: .date, calendar: calendar)
        #expect(sections.map { $0.assets.map(\.fileName) } == [["c.jpg", "b.jpg"], ["a.jpg"]])
        #expect(sections.first?.day == calendar.startOfDay(for: date(5)))
    }

    /// Newest import first, one group per import day; within an import in capture order.
    @Test func importDateOrderGroupsByImportDay() {
        let old = asset("old.jpg", captured: date(20), imported: date(2, 9))
        let first = asset("first.jpg", captured: date(1, 8), imported: date(9, 14))
        let second = asset("second.jpg", captured: date(1, 9), imported: date(9, 14))
        let noExif = asset("plain.png", captured: nil, imported: date(9, 14))
        let sections = LibraryArrangement.sections(
            of: [old, second, noExif, first], sortedBy: .importDate, calendar: calendar)
        #expect(sections.map { $0.assets.map(\.fileName) } == [["first.jpg", "second.jpg", "plain.png"], ["old.jpg"]])
        #expect(sections.first?.day == calendar.startOfDay(for: date(9)))
    }

    @Test func missingCaptureDateFallsBackToImportDate() {
        let withExif = asset("exif.jpg", captured: date(1), imported: date(8))
        let withoutExif = asset("plain.png", captured: nil, imported: date(7))
        let sections = LibraryArrangement.sections(of: [withExif, withoutExif], sortedBy: .date, calendar: calendar)
        #expect(sections.map { $0.assets.map(\.fileName) } == [["plain.png"], ["exif.jpg"]])
    }

    @Test func nameOrderIsOneSectionInFinderOrder() {
        let photos = ["IMG_10.jpg", "img_2.jpg", "Alt.jpg"].map { asset($0, captured: date(1), imported: date(1)) }
        let sections = LibraryArrangement.sections(of: photos, sortedBy: .name, calendar: calendar)
        #expect(sections.count == 1)
        #expect(sections[0].day == nil)
        #expect(sections[0].assets.map(\.fileName) == ["Alt.jpg", "img_2.jpg", "IMG_10.jpg"])
    }

    @Test func sectionIDsStayStableWhenPhotosAreAdded() {
        let a = asset("a.jpg", captured: date(5), imported: date(8))
        let before = LibraryArrangement.sections(of: [a], sortedBy: .date, calendar: calendar)
        let b = asset("b.jpg", captured: date(5, 8), imported: date(8))
        let after = LibraryArrangement.sections(of: [a, b], sortedBy: .date, calendar: calendar)
        #expect(before.map(\.id) == after.map(\.id))
    }

    @Test func displayOrderAndNeighbors() {
        let old = asset("old.jpg", captured: date(1), imported: date(2), edited: true)
        let mid = asset("mid.jpg", captured: date(4), imported: date(5))
        let new = asset("new.jpg", captured: date(7), imported: date(8), edited: true)
        let ordered = LibraryArrangement.displayOrder(
            of: [old, new, mid], in: .all, sortedBy: .date, calendar: calendar)
        #expect(ordered.map(\.fileName) == ["new.jpg", "mid.jpg", "old.jpg"])
        #expect(LibraryArrangement.neighbor(of: mid.id, offset: 1, in: ordered)?.fileName == "old.jpg")
        #expect(LibraryArrangement.neighbor(of: mid.id, offset: -1, in: ordered)?.fileName == "new.jpg")
        #expect(LibraryArrangement.neighbor(of: new.id, offset: -1, in: ordered) == nil)
        #expect(LibraryArrangement.neighbor(of: old.id, offset: 1, in: ordered) == nil)
        let edited = LibraryArrangement.displayOrder(
            of: [old, new, mid], in: .edited, sortedBy: .name, calendar: calendar)
        #expect(edited.map(\.fileName) == ["new.jpg", "old.jpg"])
        #expect(LibraryArrangement.neighbor(of: mid.id, offset: 1, in: edited) == nil)
    }

    @Test func collections() {
        let old = asset("old.jpg", captured: nil, imported: date(1), edited: true)
        let new1 = asset("new1.jpg", captured: nil, imported: date(8))
        let new2 = asset("new2.jpg", captured: nil, imported: date(8), edited: true)
        let all = [old, new1, new2]
        #expect(LibraryArrangement.filter(all, by: .all).count == 3)
        #expect(Set(LibraryArrangement.filter(all, by: .lastImport).map(\.fileName)) == ["new1.jpg", "new2.jpg"])
        #expect(Set(LibraryArrangement.filter(all, by: .edited).map(\.fileName)) == ["old.jpg", "new2.jpg"])
        #expect(LibraryArrangement.filter([], by: .lastImport).isEmpty)
        #expect(LibraryArrangement.sections(of: [], sortedBy: .date).isEmpty)
    }
}
