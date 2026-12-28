import Foundation
import Kanna

/// Turns the site's HTML into models. The selectors build on ek$ilik's parsers
/// (Emre Isik, MIT). See THIRD_PARTY_NOTICES.md.
///
/// Queries are XPath because Kanna misreads CSS selectors with more than one attribute.
enum PageParser {
    private static let topicList = "//ul[contains(@class, 'topic-list')]"

    static func topics(in html: String) throws -> [TopicSummary] {
        guard let document = try? HTML(html: html, encoding: .utf8),
              document.at_xpath(topicList) != nil
        else { throw PageError.unexpectedPage }

        var seen = Set<SitePath>()
        // Ad slots are list items without a link, so asking for links skips them.
        return document.xpath(topicList + "/li/a[@href]").compactMap { link in
            guard let href = link["href"], let path = SitePath(href: href), seen.insert(path).inserted
            else { return nil }
            // The number can also be part of the title ("formula 1"), so leave out only the counter.
            let title = link.xpath(".//text()[not(ancestor::small)]").compactMap(\.text).joined()
            return TopicSummary(
                title: title.collapsingWhitespace,
                count: link.at_xpath(".//small")?.text?.collapsingWhitespace ?? "",
                path: path
            )
        }
    }

    /// The list at "/kanallar". Never empty: a page without the list, or with none that can be
    /// opened, is one that was not understood.
    static func channels(in html: String) throws -> [Channel] {
        guard let document = try? HTML(html: html, encoding: .utf8) else { throw PageError.unexpectedPage }
        var seen = Set<SitePath>()
        // The follow buttons are for people with an account.
        let channels = document.xpath("//ul[@id='channel-follow-list']/li").compactMap { item -> Channel? in
            guard let link = item.at_xpath("./h3/a[@href]"),
                  let path = link["href"].flatMap(SitePath.init(href:)), path.isChannel,
                  let name = link.text?.collapsingWhitespace, !name.isEmpty,
                  seen.insert(path.channelKey).inserted
            else { return nil }
            return Channel(name: name, description: item.at_xpath("./p")?.text?.collapsingWhitespace ?? "", path: path)
        }
        guard !channels.isEmpty else { throw PageError.unexpectedPage }
        return channels
    }

    /// One page of a channel's topics. An empty list is an empty channel; no list is an error.
    static func channelPage(in html: String) throws -> ChannelPage {
        let rows = try topics(in: html)
        let link = (try? HTML(html: html, encoding: .utf8))?.at_xpath("//a[@id='quick-index-continue-link']")
        let next = link?["href"].flatMap(SitePath.init(href:))
        return ChannelPage(topics: rows, next: next?.isChannel == true ? next : nil)
    }

    static func topicPage(in page: SourcePage) throws -> TopicPage {
        guard let document = try? HTML(html: page.html, encoding: .utf8),
              let heading = document.at_xpath("//h1[@id='title']")
        else { throw PageError.unexpectedPage }

        let entries = document.xpath("//ul[@id='entry-item-list']/li[@data-id]").compactMap(entry(in:))
        let pager = document.at_xpath("//div[\(hasClass("pager"))]")
        return TopicPage(
            path: page.path,
            title: (heading["data-title"] ?? heading.text ?? "").collapsingWhitespace,
            entries: entries,
            number: pager?["data-currentpage"].flatMap(Int.init) ?? 1,
            count: pager?["data-pagecount"].flatMap(Int.init) ?? 1,
            follow: FollowLink.read(document)
        )
    }

    /// One entry's list item, on a topic page and on an author's.
    static func entry(in item: Kanna.XMLElement) -> Entry? {
        guard let id = item["data-id"], let content = item.at_xpath(".//div[\(hasClass("content"))]") else { return nil }
        return Entry(
            id: id,
            author: item["data-author"] ?? "",
            date: item.at_xpath(".//a[\(hasClass("entry-date"))]")?.text?.collapsingWhitespace ?? "",
            favorites: Int(item["data-favorite-count"] ?? "") ?? 0,
            body: EntryText.render(content)
        )
    }

    private static func hasClass(_ name: String) -> String {
        "contains(concat(' ', normalize-space(@class), ' '), ' \(name) ')"
    }
}

extension String {
    var collapsingWhitespace: String {
        split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
