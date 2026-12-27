import Foundation
import Kanna

/// olay, the fourth list: the followed topics that have something new.
enum OlayPage {
    static let path = SitePath(href: "/basliklar/olay")!

    /// The rows with something new, with their numbers, in the site's order. The other followed
    /// topics are on the page too, without a number.
    static func rows(in html: String) throws -> [TopicSummary] {
        guard let document = try? HTML(html: html, encoding: .utf8),
              document.at_xpath("//ul[contains(@class, 'topic-list')]") != nil
        else { throw PageError.unexpectedPage }
        let new = "//ul[contains(@class, 'topic-list')]/li[contains(concat(' ', normalize-space(@class), ' '), ' new-update ')]/a[@href]"
        var seen = Set<SitePath>()
        return document.xpath(new).compactMap { link in
            guard let path = link["href"].flatMap(SitePath.init(href:)), seen.insert(path).inserted else { return nil }
            let title = link.xpath(".//text()[not(ancestor::small)]").compactMap(\.text).joined()
            return TopicSummary(
                title: title.collapsingWhitespace,
                count: link.at_xpath(".//small")?.text?.collapsingWhitespace ?? "",
                path: path
            )
        }
    }

    /// A count as the site writes it, such as "3" or "2,1b" for two thousand one hundred.
    static func number(_ count: String) -> Int {
        let isThousands = count.hasSuffix("b")
        let digits = (isThousands ? String(count.dropLast()) : count).replacing(",", with: ".")
        guard let value = Double(digits) else { return 1 }
        return Int((value * (isThousands ? 1000 : 1)).rounded())
    }

    /// What counts as seen: for each topic, how many new entries the list showed.
    static func counts(of rows: [TopicSummary]) -> [String: Int] {
        Dictionary(rows.map { ($0.path.listed.value, number($0.count)) }, uniquingKeysWith: max)
    }

    /// Whether the list holds a topic the reader has not seen there, or a higher number.
    static func isNew(_ rows: [TopicSummary], after seen: [String: Int]) -> Bool {
        counts(of: rows).contains { $0.value > seen[$0.key, default: 0] }
    }
}

/// What asking for the list quietly gives.
enum OlayAnswer: Equatable {
    case rows([TopicSummary])
    /// The page says that nobody is signed in.
    case signedOut
    case unknown

    static func read(_ html: String) -> OlayAnswer {
        if SignedInMarks.read(html) == .signedOut { return .signedOut }
        guard let rows = try? OlayPage.rows(in: html) else { return .unknown }
        return .rows(rows)
    }
}
