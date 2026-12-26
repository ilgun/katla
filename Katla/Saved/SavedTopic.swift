import Foundation

/// A topic kept on this device as text: this much about it, and a file for each page.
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
    /// How many are kept, from the first on.
    var kept: Int

    var id: String { address }

    /// Never true of a copy that lacks a page.
    var isComplete: Bool { kept >= total }

    var date: String { savedAt.formatted(.verbatim("\(day: .twoDigits).\(month: .twoDigits).\(year: .defaultDigits)", timeZone: .current, calendar: .current)) }

    /// What the list says under the title.
    var summary: String {
        isComplete
            ? String(localized: "\(date), \(kept) sayfa")
            : String(localized: "\(date), \(kept) / \(total) sayfa (eksik)")
    }
}
