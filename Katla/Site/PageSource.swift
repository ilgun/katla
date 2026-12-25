import Foundation

protocol PageSource: AnyObject {
    func html(for path: SitePath) async throws -> String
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
        case .offline: "Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene."
        case .notFound: "Bu sayfa bulunamadı. Silinmiş olabilir."
        case .tooManyRequests: "Çok sık istek gönderildi. Biraz bekleyip tekrar dene."
        case .verificationCancelled: "Doğrulama tamamlanmadı."
        case .subscriptionWall: "Site bu sayfa için reklamsız üyelik istiyor."
        case .unexpectedPage: "Sayfa okunamadı. Sitenin yapısı değişmiş olabilir."
        case .server(let status): "Site şu an yanıt vermiyor (\(status))."
        }
    }
}
