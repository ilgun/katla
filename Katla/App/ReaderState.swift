import Foundation
import Observation

/// Where the reader is. It lives outside the views, so that a change of pose cannot lose it.
@Observable
final class ReaderState {
    var tab: Feed = .popular

    /// What the split view has open. The system clears it when the reader goes back on a closed phone.
    var selection: SitePath? {
        didSet {
            guard let selection, selection != oldValue else { return }
            open(selection)
        }
    }

    /// The topic last opened. It stays marked in the list and on screen after `selection` is cleared.
    private(set) var currentTopic: SitePath?

    /// Goes up every time a topic is opened, so that it starts fresh.
    private(set) var visit = 0

    /// Topics pushed over the current one by links.
    var detailPath: [SitePath] = []

    private(set) var lists: [Feed: [TopicSummary]] = [:]

    /// The list the current topic was picked from; next and previous topic walk down it.
    private var origin: [TopicSummary] = []

    @ObservationIgnored private var screens: [SitePath: TopicState] = [:]

    func setTopics(_ topics: [TopicSummary], in feed: Feed) {
        lists[feed] = topics
    }

    /// The page and contents of a topic on screen.
    func screen(for path: SitePath) -> TopicState {
        if let screen = screens[path] { return screen }
        let screen = TopicState(path: path)
        screens[path] = screen
        return screen
    }

    var currentTitle: String? {
        origin.first { $0.path == currentTopic }?.title
    }

    /// The topic `offset` places further down the list, if there is one.
    func neighbor(_ offset: Int) -> SitePath? {
        guard let index = origin.firstIndex(where: { $0.path == currentTopic }),
              origin.indices.contains(index + offset)
        else { return nil }
        return origin[index + offset].path
    }

    func step(_ offset: Int) {
        if let path = neighbor(offset) { selection = path }
    }

    /// With room for both columns, the topic last read is open again.
    func widen() {
        if selection == nil, let currentTopic {
            // Not a new visit: the page and its contents stay as they were.
            restoring = true
            selection = currentTopic
            restoring = false
        }
    }

    @ObservationIgnored private var restoring = false

    private func open(_ path: SitePath) {
        guard !restoring else { return }
        if let list = lists[tab], list.contains(where: { $0.path == path }) { origin = list }
        currentTopic = path
        detailPath = []
        screens = [:]
        visit += 1
    }
}

/// One topic screen: which page it asks for and what came back.
@Observable
final class TopicState {
    /// Changing this loads a page; `attempt` lets a failed page be asked for again.
    struct Request: Hashable {
        var path: SitePath
        var attempt = 0
    }

    var request: Request
    private(set) var page: TopicPage?
    private(set) var failure: String?
    @ObservationIgnored private var shown: Request?

    init(path: SitePath) {
        request = Request(path: path)
    }

    /// The address of what is on screen, or else of what was asked for.
    var address: SitePath { page?.path ?? request.path }

    func turn(to number: Int) {
        request = Request(path: address.page(number))
    }

    func showAll() {
        request = Request(path: address.unfiltered)
    }

    func retry() {
        request.attempt += 1
    }

    func load(from library: Library) async {
        // This also runs when the screen comes back; keep the reader's place then.
        let wanted = request
        guard shown != wanted else { return }
        failure = nil
        page = nil
        shown = nil
        do {
            let loaded = try await library.topicPage(at: wanted.path)
            guard !Task.isCancelled, wanted == request else { return }
            page = loaded
            shown = wanted
        } catch {
            guard !Task.isCancelled, wanted == request else { return }
            failure = error.localizedDescription
        }
    }
}
