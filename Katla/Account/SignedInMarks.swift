import Foundation
import Kanna

/// What a whole page of the site says about who is reading it. The marks are the ones ek$ilik's
/// AuthParser looks for (Emre Isik, MIT). See THIRD_PARTY_NOTICES.md.
enum SignedInMarks: Equatable {
    case signedIn(String)
    case signedOut
    /// Parts of pages, checks and failed requests have neither mark, and prove nothing.
    case unknown

    static func read(_ html: String) -> SignedInMarks {
        guard let document = try? HTML(html: html, encoding: .utf8) else { return .unknown }
        if document.at_xpath("//*[@id='top-login-link']") != nil { return .signedOut }
        let buddy = "//li[contains(concat(' ', normalize-space(@class), ' '), ' buddy ')]"
        for link in document.xpath(buddy + "//a[starts-with(@href, '/biri/')]") {
            for text in [link["title"], link.text] {
                let name = text?.collapsingWhitespace ?? ""
                if !name.isEmpty { return .signedIn(name) }
            }
        }
        return .unknown
    }
}
