import Foundation

struct TopicSummary: Identifiable, Hashable {
    let title: String
    let count: String
    let path: SitePath

    var id: SitePath { path }
}

struct Entry: Identifiable {
    let id: String
    let author: String
    let date: String
    let favorites: Int
    let body: AttributedString
}

struct TopicPage {
    let path: SitePath
    let title: String
    let entries: [Entry]
    let number: Int
    let count: Int
    /// Set for a page read from a saved copy: what the screen says about it.
    var copy: String?
}

enum Feed: String, CaseIterable, Identifiable {
    case popular, today, debe

    var id: Self { self }

    var title: String {
        switch self {
        case .popular: "gündem"
        case .today: "bugün"
        case .debe: "debe"
        }
    }

    var symbol: String {
        switch self {
        case .popular: "flame"
        case .today: "clock"
        case .debe: "star"
        }
    }

    var path: SitePath {
        switch self {
        case .popular: SitePath(href: "/basliklar/gundem")!
        case .today: SitePath(href: "/basliklar/bugun/1")!
        case .debe: SitePath(href: "/debe")!
        }
    }
}
