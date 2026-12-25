import Foundation
import Kanna

/// Turns the site's HTML into models. The selectors build on ek$ilik's parsers
/// (Emre Isik, MIT). See THIRD_PARTY_NOTICES.md.
enum PageParser {
    static func topics(in html: String) throws -> [TopicSummary] {
        guard let document = try? HTML(html: html, encoding: .utf8),
              document.at_css("ul[class*=topic-list]") != nil
        else { throw PageError.unexpectedPage }

        var seen = Set<SitePath>()
        // Ad slots are list items without a link, so asking for links skips them.
        return document.css("ul[class*=topic-list] > li > a[href]").compactMap { link in
            guard let href = link["href"], let path = SitePath(href: href), seen.insert(path).inserted
            else { return nil }
            // The number can also be part of the title ("formula 1"), so leave out only the counter.
            let title = link.xpath(".//text()[not(ancestor::small)]").compactMap(\.text).joined()
            return TopicSummary(
                title: title.collapsingWhitespace,
                count: link.at_css("small")?.text?.collapsingWhitespace ?? "",
                path: path
            )
        }
    }

    static func topicPage(in html: String) throws -> TopicPage {
        guard let document = try? HTML(html: html, encoding: .utf8),
              let heading = document.at_css("h1#title")
        else { throw PageError.unexpectedPage }

        let entries = document.css("ul#entry-item-list > li[data-id]").compactMap { item -> Entry? in
            guard let id = item["data-id"], let content = item.at_css("div.content") else { return nil }
            return Entry(
                id: id,
                author: item["data-author"] ?? "",
                date: item.at_css("a.entry-date")?.text?.collapsingWhitespace ?? "",
                favorites: Int(item["data-favorite-count"] ?? "") ?? 0,
                body: EntryText.render(content)
            )
        }
        let pager = document.at_css("div.pager")
        return TopicPage(
            title: (heading["data-title"] ?? heading.text ?? "").collapsingWhitespace,
            entries: entries,
            number: pager?["data-currentpage"].flatMap(Int.init) ?? 1,
            count: pager?["data-pagecount"].flatMap(Int.init) ?? 1
        )
    }
}

extension String {
    var collapsingWhitespace: String {
        split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
