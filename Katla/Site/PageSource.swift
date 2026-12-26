import Foundation

protocol PageSource: AnyObject {
    func page(at path: SitePath) async throws -> SourcePage
    /// The same, but the reader is not asked anything: a check of the site's is an error.
    func quietPage(at path: SitePath) async throws -> SourcePage
}

extension PageSource {
    func quietPage(at path: SitePath) async throws -> SourcePage {
        try await page(at: path)
    }
}

struct SourcePage {
    /// Where the page really is; searches such as "/?q=..." redirect to a topic.
    let path: SitePath
    let html: String
}

enum PageError: LocalizedError, Equatable {
    case offline
    case notFound
    case tooManyRequests
    case verificationCancelled
    case subscriptionWall
    case unexpectedPage
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .offline: "Bağlantını kontrol edip yeniden dene."
        case .notFound: "Bu sayfa bulunamadı. Silinmiş olabilir."
        case .tooManyRequests: "Çok sık istek gönderildi. Biraz bekleyip tekrar dene."
        case .verificationCancelled: "Doğrulama tamamlanmadı."
        case .subscriptionWall: "Site bu sayfa için reklamsız üyelik istiyor."
        case .unexpectedPage: "Sayfa okunamadı. Sitenin yapısı değişmiş olabilir."
        case .server(let status): "Site şu an yanıt vermiyor (\(status))."
        }
    }
}
