import Foundation
import Observation

/// The saved topics, on this device and nowhere else, and the one being saved.
@Observable
final class SavedStore {
    struct Progress: Equatable {
        let address: String
        var done: Int
        var total: Int
    }

    /// The latest first.
    private(set) var topics: [SavedTopic] = []
    private(set) var progress: Progress?
    /// Why the last save stopped short, until another begins.
    private(set) var failure: (address: String, message: String)?

    @ObservationIgnored private let folder: URL
    /// Between one page and the next: the site is asked gently.
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var task: Task<Void, Never>?

    init(folder: URL, pause: Duration = .seconds(2)) {
        self.folder = folder
        self.pause = pause
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let folders = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        // A copy that never got as far as the one it was to replace.
        folders.filter { $0.pathExtension == "new" }.forEach { try? files.removeItem(at: $0) }
        // Only what the list shows is read now; a page is read when it is opened.
        topics = folders.filter { $0.pathExtension != "new" }
            .compactMap { try? JSONDecoder().decode(SavedTopic.self, from: Data(contentsOf: $0.appending(path: "topic.json"))) }
            .sorted { $0.savedAt > $1.savedAt }
    }

    func topic(at address: String) -> SavedTopic? {
        topics.first { $0.address == address }
    }

    /// A page of a saved topic, from 1.
    func page(_ number: Int, of address: String) -> [Entry]? {
        let file = directory(address).appending(path: "\(number).json")
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode([SavedTopic.Kept].self, from: data).map(\.entry)
    }

    func remove(_ address: String) {
        if progress?.address == address { cancel() }
        if failure?.address == address { failure = nil }
        topics.removeAll { $0.address == address }
        try? FileManager.default.removeItem(at: directory(address))
    }

    func cancel() {
        task?.cancel()
        task = nil
        progress = nil
    }

    /// Saves every page of a topic, one after another. One save at a time. It stops at the first
    /// thing that goes wrong and never asks again by itself; what arrived whole is kept.
    func save(_ path: SitePath, from library: Library) {
        guard progress == nil else { return }
        let address = path.unfiltered
        failure = nil
        progress = Progress(address: address.value, done: 0, total: 0)
        task = Task { await fetch(address, from: library) }
    }

    /// For tests: the save that is running.
    func finished() async {
        await task?.value
    }

    private func fetch(_ address: SitePath, from library: Library) async {
        let key = address.value
        // The copy already there stays until the new one holds as many pages, or all of them.
        let old = topic(at: key)?.kept ?? 0
        let place = directory(key)
        var target = old > 0 ? place.appendingPathExtension("new") : place
        var copy: SavedTopic?
        do {
            var number = 1
            repeat {
                // Quietly: a site's check or "too many requests" ends the save.
                let page = try await library.quietTopicPage(at: number == 1 ? address : address.page(number))
                try Task.checkCancellation()
                if copy == nil {
                    try? FileManager.default.removeItem(at: target)
                    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                    copy = SavedTopic(address: key, title: page.title, savedAt: .now, total: max(page.count, 1), kept: 0)
                }
                // Only the new page is written, however long the topic is.
                try JSONEncoder().encode(page.entries.map(SavedTopic.Kept.init))
                    .write(to: target.appending(path: "\(number).json"), options: .atomic)
                copy!.kept = number
                try JSONEncoder().encode(copy!).write(to: target.appending(path: "topic.json"), options: .atomic)
                if target != place, copy!.kept >= old || copy!.isComplete {
                    try FileManager.default.removeItem(at: place)
                    try FileManager.default.moveItem(at: target, to: place)
                    target = place
                }
                if target == place {
                    topics.removeAll { $0.address == key }
                    topics.insert(copy!, at: 0)
                }
                progress = Progress(address: key, done: number, total: copy!.total)
                number += 1
                if number <= copy!.total { try await Task.sleep(for: pause) }
            } while number <= copy!.total
        } catch {
            if target != place { try? FileManager.default.removeItem(at: target) }
            // Cancelled: whoever cancelled has cleared the progress, and nothing went wrong.
            if Task.isCancelled || error is CancellationError { return }
            failure = (key, Self.message(for: error))
        }
        progress = nil
        task = nil
    }

    private static func message(for error: any Error) -> String {
        switch error as? PageError {
        case .tooManyRequests: String(localized: "Site çok sık istek gönderildiğini söyledi; kayıt durdu.")
        case .verificationCancelled: String(localized: "Site doğrulama istedi; kayıt durdu.")
        default: error.localizedDescription
        }
    }

    private func directory(_ address: String) -> URL {
        folder.appending(path: Self.name(address))
    }

    fileprivate static func name(_ address: String) -> String {
        let name = Data(address.utf8).base64EncodedString()
            .replacing("/", with: "_").replacing("+", with: "-")
        // A very long address still needs a name the file system takes.
        return String(name.suffix(200))
    }
}

extension SavedStore {
    /// The device's own store, or with the invented pages of a debug build one that starts empty.
    static func forLaunch() -> SavedStore {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sample") {
            let folder = URL.temporaryDirectory.appending(path: "sample-saved")
            try? FileManager.default.removeItem(at: folder)
            if arguments.contains("-saved") { Self.writeSamples(into: folder) }
            return SavedStore(folder: folder, pause: .seconds(arguments.contains("-slow-save") ? 4 : 1))
        }
        #endif
        return SavedStore(folder: URL.applicationSupportDirectory.appending(path: "saved"))
    }

    #if DEBUG
    /// The invented list of design/screens/saved.png.
    private static func writeSamples(into folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let samples = [
            ("katlanan telefonla kitap okumak", 24, 13), ("evde ekmek yapmanın püf noktaları", 22, 7),
            ("bir kitabı yarıda bırakmanın verdiği suçluluk duygusu", 19, 6),
            ("defterin ilk sayfasına yazamamak", 11, 4), ("komşudan gelen piyano sesi", 5, 2)
        ]
        for (index, sample) in samples.enumerated() {
            let entry = Entry(id: "90\(index)", author: "ornek yazar", date: "25.12.2026 09:14", favorites: 42,
                              body: AttributedString("açınca iki sayfa, kapatınca cep kitabı."))
            let day = DateComponents(calendar: .current, year: 2026, month: 12, day: sample.1, hour: 12).date!
            let topic = SavedTopic(address: "/ornek-baslik--\(index + 1)", title: sample.0, savedAt: day,
                                   total: sample.2, kept: sample.2)
            let place = folder.appending(path: name(topic.address))
            try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try? JSONEncoder().encode(topic).write(to: place.appending(path: "topic.json"))
            for number in 1...sample.2 {
                try? JSONEncoder().encode([SavedTopic.Kept(entry)]).write(to: place.appending(path: "\(number).json"))
            }
        }
    }
    #endif
}
