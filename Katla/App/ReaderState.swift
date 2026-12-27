import Foundation
import Observation

/// Where the reader is. It lives outside the views, so that a change of pose cannot lose it.
@Observable
final class ReaderState {
    /// One topic on screen. Each link followed gets its own, even to an address already open.
    struct Screen: Hashable {
        let id: Int
        let path: SitePath

        /// The topic picked from the list, as opposed to one pushed over it by a link.
        var isFromList: Bool { id == 0 }

        static func fromList(_ path: SitePath) -> Screen { Screen(id: 0, path: path) }
    }

    var tab: Feed = .popular {
        didSet {
            guard tab != oldValue else { return }
            restoreList()
            // Its list is made anew, at the top.
            listTops[tab] = nil
        }
    }

    /// A sheet over everything. Here, so that a split view made anew cannot take it down.
    enum Sheet: Identifiable, Hashable {
        case pages(Screen)
        case share(URL)
        case report(Entry.ID, author: String)

        var id: Self { self }
    }

    var sheet: Sheet?

    /// Screens about the app. Open, they take the list's column; closed, they go over whatever is
    /// on screen.
    enum Panel: Hashable {
        case search, saved, settings, blocked, channels
    }

    var panels: [Panel] = [] {
        // Leaving the channels, whichever way, ends putting them in order.
        didSet { if !panels.contains(.channels) { isSortingPins = false } }
    }
    /// Whether the channel screen is putting the pinned channels in order (Sırala).
    var isSortingPins = false
    /// Whether they were opened over the topic on screen. A topic opened from one lies over it.
    private(set) var panelsCoverTopic = false

    /// What is in the search field; here, so that folding cannot empty it.
    var searchText = ""

    func show(_ panel: Panel) {
        keepOpen()
        panelsCoverTopic = selection != nil
        if panel == .search { searchText = "" }
        panels = panel == .blocked ? [.settings, .blocked] : [panel]
    }

    /// A channel picked from the channel screen: its list takes the place of the one on screen.
    func showChannel(_ channel: Channel) {
        panels = []
    }

    /// Whom the reader has been asked about blocking. Here for the same reason as the sheet.
    var blockAsked: String?

    let blocks: BlockList

    init(blocks: BlockList = BlockList()) {
        self.blocks = blocks
    }

    /// The list's other rows recede while the reader reads.
    private(set) var isListFaded = false
    @ObservationIgnored private var readDistance: CGFloat = 0
    /// A finger is on the list, or it is still moving from one.
    @ObservationIgnored var isListBusy = false

    /// A topic reached without touching the list, which the list still has to show.
    private(set) var reveal: SitePath?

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
    var detailPath: [Screen] = []

    private(set) var lists: [Feed: [TopicSummary]] = [:]

    /// The list the current topic was picked from; next and previous topic walk down it.
    private var origin: [TopicSummary] = []

    @ObservationIgnored private var screens: [Screen: TopicState] = [:]
    @ObservationIgnored private var authors: [Screen: AuthorState] = [:]
    @ObservationIgnored private var pushes = 0

    /// A link in an entry leads on from the current topic.
    func push(_ path: SitePath) {
        // Forget the pages backed out of. Not when they are popped: they are still animating out.
        screens = screens.filter { $0.key.isFromList || detailPath.contains($0.key) }
        authors = authors.filter { $0.key.isFromList || detailPath.contains($0.key) }
        pushes += 1
        detailPath.append(Screen(id: pushes, path: path))
        keepOpen()
    }

    /// A link to the page on screen leads nowhere.
    func follow(_ path: SitePath, from address: SitePath) {
        if path != address { push(path) }
    }

    func setTopics(_ topics: [TopicSummary], in feed: Feed) {
        lists[feed] = topics
    }

    /// The page and contents of a topic on screen.
    func state(of screen: Screen) -> TopicState {
        if let state = screens[screen] { return state }
        let state = TopicState(path: screen.path, blocks: blocks)
        screens[screen] = state
        return state
    }

    /// What an author's page on screen holds.
    func author(of screen: Screen) -> AuthorState {
        if let state = authors[screen] { return state }
        let state = AuthorState(name: screen.path.authorName ?? "")
        authors[screen] = state
        return state
    }

    /// The author of an entry, over whatever it was read in.
    func showAuthor(_ name: String) {
        push(.author(name))
    }

    var currentTitle: String? {
        origin.first { $0.path == currentTopic }?.title ?? (asked?.path == currentTopic ? asked?.title : nil)
    }

    /// The title a topic was opened by, when it came from no list.
    private var asked: (path: SitePath, title: String)?

    /// A topic picked from the search.
    func open(_ path: SitePath, titled title: String) {
        asked = (path, title)
        if selection == path { open(path) } else { selection = path }
    }

    /// The topic `offset` places further down the list, if there is one.
    func neighbor(_ offset: Int) -> SitePath? {
        guard let index = origin.firstIndex(where: { $0.path == currentTopic }),
              origin.indices.contains(index + offset)
        else { return nil }
        return origin[index + offset].path
    }

    /// The topics after this one, in the list the reader came from.
    func upcoming(_ count: Int) -> [TopicSummary] {
        guard let index = origin.firstIndex(where: { $0.path == currentTopic }) else { return [] }
        return Array(origin[(index + 1)...].prefix(count))
    }

    func step(_ offset: Int) {
        guard let path = neighbor(offset) else { return }
        go(to: path)
    }

    /// Another topic of this list, taken from the topic itself: the list shows it too.
    func go(to path: SitePath) {
        selection = path
        reveal = path
        // A list made anew shows this one too.
        listTops[tab] = path
    }

    func revealed() {
        reveal = nil
    }

    /// The topic at the top of each list when the reader last scrolled it.
    @ObservationIgnored var listTops: [Feed: SitePath] = [:]
    /// Set for a list that is about to be made anew, so that it can go where it was.
    private(set) var listPlace: SitePath?

    func keepListPlace() {
        // The list that was being touched is going away.
        isListBusy = false
        listPlace = listTops[tab]
    }

    func placedList() {
        listPlace = nil
    }

    /// The reader moved this far through the entries.
    func read(_ distance: CGFloat) {
        // Written only when it changes, so that a scroll draws nothing again.
        guard !isListFaded, !isListBusy, distance > 0 else { return }
        readDistance += distance
        if readDistance >= 24 { isListFaded = true }
    }

    func restoreList() {
        readDistance = 0
        if isListFaded { isListFaded = false }
    }

    /// How many of today's entries the list counted for this topic: only for a filtered topic picked
    /// from that list. Never worked out from anything else.
    func todayCount(for screen: Screen) -> String? {
        guard screen.isFromList, screen.path.isFiltered,
              let count = origin.first(where: { $0.path == screen.path })?.count, !count.isEmpty
        else { return nil }
        return count
    }

    /// With room for both columns, the topic last read is open again.
    func widen() {
        restoreList()
        guard selection == nil, let currentTopic else { return }
        // Not a new visit: the page and its contents stay as they were.
        isRestoring = true
        selection = currentTopic
        isRestoring = false
        isOnlyRestored = true
    }

    /// One column again. A reader who only looked while it was open goes back to the list.
    func narrow() {
        restoreList()
        if isOnlyRestored { selection = nil }
        isOnlyRestored = false
    }

    /// The reader is using the topic, so it stays open when the phone closes. Selecting text
    /// does not reach this: SwiftUI reports nothing for it without a gesture over the text, which
    /// would compete with the back swipe.
    func keepOpen() {
        isOnlyRestored = false
    }

    @ObservationIgnored private var isRestoring = false
    /// Set while the topic is open only because there is room for it.
    @ObservationIgnored private var isOnlyRestored = false

    private func open(_ path: SitePath) {
        guard !isRestoring else { return }
        isOnlyRestored = false
        // The topic now lies over whatever panel it was opened from.
        panelsCoverTopic = false
        restoreList()
        if let list = lists[tab], list.contains(where: { $0.path == path }) { origin = list }
        currentTopic = path
        detailPath = []
        screens = [:]
        authors = [:]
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

    var request: Request {
        // Another page or filter has other lines.
        didSet { if request.path != oldValue.path { place = nil } }
    }
    /// The line at the top of the screen, and the width it was last seen in.
    @ObservationIgnored var place: Place?
    @ObservationIgnored var width: CGFloat?
    private(set) var page: TopicPage?
    private(set) var failure: String?
    /// Kept while another page of the same topic loads, or fails to.
    private(set) var title: String?
    @ObservationIgnored private var shown: Request?

    @ObservationIgnored private let blocks: BlockList?

    init(path: SitePath, blocks: BlockList? = nil) {
        request = Request(path: path)
        self.blocks = blocks
    }

    func hides(_ entry: Entry) -> Bool {
        blocks?.contains(entry.author) ?? false
    }

    /// The page's entries without those of blocked authors.
    var entries: [Entry] {
        (page?.entries ?? []).filter { !hides($0) }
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
            title = loaded.title
            shown = wanted
        } catch {
            guard !Task.isCancelled, wanted == request else { return }
            failure = error.localizedDescription
            // Not after a page turn: the line on the page before is gone with it.
            if error as? PageError == .offline, title == nil {
                failure? += " " + String(localized: "Kaldığın yer duruyor.")
            }
        }
    }
}
