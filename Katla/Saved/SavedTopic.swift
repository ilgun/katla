import Foundation

/// A topic kept on this device as text.
struct SavedTopic: Codable, Identifiable {
    struct Kept: Codable {
        let id: String
        let author: String
        let date: String
        let favorites: Int
        let body: AttributedString

        init(_ entry: Entry) {
            id = entry.id
            author = entry.author
            date = entry.date
            favorites = entry.favorites
            body = entry.body
        }

        var entry: Entry { Entry(id: id, author: author, date: date, favorites: favorites, body: body) }
    }

    /// The topic's address on the site, without page or filter.
    let address: String
    let title: String
    let savedAt: Date
    /// The pages there were on the site when the copy was begun.
    let total: Int
    /// The pages kept, from the first on.
    var pages: [[Kept]]

    var id: String { address }

    /// Never true of a copy that lacks a page.
    var isComplete: Bool { pages.count >= total }

    var date: String { savedAt.formatted(.verbatim("\(day: .twoDigits).\(month: .twoDigits).\(year: .defaultDigits)", timeZone: .current, calendar: .current)) }

    /// What the list says under the title.
    var summary: String {
        isComplete
            ? String(localized: "\(date), \(pages.count) sayfa")
            : String(localized: "\(date), \(pages.count) / \(total) sayfa (eksik)")
    }
}
