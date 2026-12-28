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
    /// Where the page offers following.
    var follow: FollowLink?
}

enum Feed: String, CaseIterable, Identifiable {
    // In the order every switch shows them.
    case today, popular, debe
    /// Only with an account.
    case olay

    var id: Self { self }

    var title: String {
        switch self {
        case .popular: "gündem"
        case .today: "bugün"
        case .debe: "debe"
        case .olay: "olay"
        }
    }

    var symbol: String {
        switch self {
        case .popular: "flame"
        case .today: "clock"
        case .debe: "star"
        case .olay: "bell"
        }
    }

    var path: SitePath {
        switch self {
        case .popular: SitePath(href: "/basliklar/gundem")!
        case .today: SitePath(href: "/basliklar/bugun/1")!
        case .debe: SitePath(href: "/debe")!
        case .olay: OlayPage.path
        }
    }
}

/// What the list shows: one of the site's lists or a channel.
enum Listing: Hashable {
    case feed(Feed)
    case channel(Channel)

    var title: String {
        switch self {
        case .feed(let feed): feed.title
        case .channel(let channel): channel.name
        }
    }

    var feed: Feed? {
        if case .feed(let feed) = self { feed } else { nil }
    }

    var channel: Channel? {
        if case .channel(let channel) = self { channel } else { nil }
    }

    /// A channel is the same one whatever the site now calls it.
    static func == (one: Listing, other: Listing) -> Bool {
        one.feed == other.feed && one.channel?.id == other.channel?.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(feed)
        hasher.combine(channel?.id)
    }
}
