import Foundation
import Kanna

/// What a whole page of the site says about who is reading it.
enum SignedInMarks: Equatable {
    case signedIn(String)
    case signedOut
    /// Parts of pages, checks and failed requests have neither mark, and prove nothing.
    case unknown

    static func read(_ html: String) -> SignedInMarks {
        guard let document = try? HTML(html: html, encoding: .utf8) else { return .unknown }
        if document.at_xpath("//*[@id='top-login-link']") != nil { return .signedOut }
        // Only in the site's own bar: everywhere else such a link leads to an author.
        for link in document.xpath("//*[@id='top-navigation']//a[starts-with(@href, '/biri/')]") {
            let title = link["title"]?.collapsingWhitespace ?? ""
            let name = title.isEmpty ? self.name(in: link["href"] ?? "") : title
            if !name.isEmpty { return .signedIn(name) }
        }
        return .unknown
    }

    /// The name as an author's address holds it, where "-" stands for a space.
    private static func name(in address: String) -> String {
        let last = address.dropFirst("/biri/".count).prefix { $0 != "?" && $0 != "#" && $0 != "/" }
        let decoded = String(last).removingPercentEncoding ?? String(last)
        return decoded.replacing("-", with: " ").collapsingWhitespace
    }
}
