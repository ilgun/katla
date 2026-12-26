import Foundation

enum ReportReason: CaseIterable, Identifiable {
    case insult, hate, violence, obscene, spam, other

    var id: Self { self }

    var title: String {
        switch self {
        case .insult: String(localized: "Hakaret veya taciz")
        case .hate: String(localized: "Nefret söylemi")
        case .violence: String(localized: "Şiddet veya tehdit")
        case .obscene: String(localized: "Müstehcen içerik")
        case .spam: String(localized: "Spam")
        case .other: String(localized: "Başka bir neden")
        }
    }
}

struct Report: Equatable {
    let entry: Entry.ID
    let author: String
    let reason: ReportReason
}

/// What became of a report. There is no way to have sent one yet, so there is no case for it: whoever
/// adds a place to send to adds the case, and the compiler then asks what the reader is told.
enum ReportOutcome: Equatable {
    case notSent
}

protocol ReportSender: Sendable {
    func send(_ report: Report) async -> ReportOutcome
}

/// Where reports go is not decided (issue #2). Nothing leaves the device.
struct UndecidedReportSender: ReportSender {
    func send(_ report: Report) async -> ReportOutcome { .notSent }
}
