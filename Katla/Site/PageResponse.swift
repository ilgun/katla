import Foundation

/// What the hidden browser got back for one request.
struct PageResponse {
    let status: Int
    let body: String
    let isChallenge: Bool

    init(status: Int, mitigation: String?, body: String) {
        self.status = status
        self.body = body
        // Only blocked responses count: an entry may well quote this marker.
        isChallenge = mitigation?.lowercased() == "challenge"
            || ((status == 403 || status == 503) && body.contains("_cf_chl_opt"))
    }

    func html() throws -> String {
        switch status {
        case 200...299: return body
        case 403 where body.contains("open-subscription-popup"): throw PageError.subscriptionWall
        case 404: throw PageError.notFound
        case 429: throw PageError.tooManyRequests
        default: throw PageError.server(status)
        }
    }
}
