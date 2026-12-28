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

    var list = Listing.feed(.popular) {
        didSet {
            guard list != oldValue else { return }
            restoreList()
            // Its list is made anew, at the top. A place still waiting was the other one's.
            listTops[list] = nil
            listPlace = nil
        }
    }

    /// A sheet over everything. Here, so that a split view made anew cannot take it down.
    enum Sheet: Identifiable, Hashable {
        case pages(Screen)
        case share(URL)
        case report(Entry.ID, author: String)
        case signIn
        /// Signing in is asked for to follow this topic.
        case follow(SitePath)

        var id: Self { self }

        var topicToFollow: SitePath? {
            if case .follow(let topic) = self { topic } else { nil }
        }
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

    /// A channel picked from the channel screen: its list takes the place of the one on screen,
    /// at the top.
    func showChannel(_ channel: Channel) {
        let chosen = Listing.channel(channel)
        // The list on screen is not made anew, so it is sent there.
        if chosen == list { listPlace = lists[chosen]?.topics.first?.path }
        listTops[chosen] = nil
        list = chosen
        panels = []
        // Closed, a topic the panel was over would still lie over the list.
        if !isWide, panelsCoverTopic {
            selection = nil
            detailPath = []
        }
    }

    /// Whom the reader has been asked about blocking. Here for the same reason as the sheet.
    var blockAsked: String?
    /// Whether the reader has been asked about signing out.
    var signOutAsked = false

    let blocks: BlockList

    init(blocks: BlockList = BlockList()) {
        self.blocks = blocks
        #if DEBUG
        // For pictures and tests of the invented pages: "-channel spor" starts in that channel.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sample"), let at = arguments.firstIndex(of: "-channel"),
           let channel = SampleSource.channels.first(where: { $0.name == "#" + (arguments.dropFirst(at + 1).first ?? "") }) {
            list = .channel(channel)
        }
        #endif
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
            guard let selection else { return }
            // The row tapped again in another list that has the same address: walk that one now.
            guard selection != oldValue else { return adopt(selection) }
            open(selection)
        }
    }

    /// The topic last opened. It stays marked in the list and on screen after `selection` is cleared.
    private(set) var currentTopic: SitePath?

    /// Goes up every time a topic is opened, so that it starts fresh.
    private(set) var visit = 0

    /// Topics pushed over the current one by links.
    var detailPath: [Screen] = []

    /// What has been loaded of each list. Only a channel has a next page.
    private(set) var lists: [Listing: ChannelPage] = [:]
    /// The lists whose next page is on its way.
    private(set) var loadingMore: Set<Listing> = []
    /// Why a list's next page did not come. It is not asked for again until the reader does.
    private(set) var moreFailures: [Listing: String] = [:]
    /// Goes up when a list starts again with its first page, so that an older answer is dropped.
    @ObservationIgnored private var refreshes: [Listing: Int] = [:]

    /// The list the current topic was picked from; next and previous topic walk down it.
    private var origin: [TopicSummary] = []
    @ObservationIgnored private var originList: Listing?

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

    /// A list's first page, also after a refresh.
    func setList(_ page: ChannelPage, in list: Listing) {
        lists[list] = page
        refreshes[list, default: 0] += 1
        loadingMore.remove(list)
        moreFailures[list] = nil
    }

    func setTopics(_ topics: [TopicSummary], in list: Listing) {
        setList(ChannelPage(topics: topics, next: nil), in: list)
    }

    /// What is kept of olay belongs to the session it came with, and without an account there is no
    /// such list. Called at the change itself: a view that saw to this could come after the list of
    /// the new session had loaded, and threw that one away.
    func sessionChanged(to state: Account.State) {
        let olay = Listing.feed(.olay)
        lists[olay] = nil
        listTops[olay] = nil
        if state == .signedOut, list == olay { list = .feed(.popular) }
    }

    /// Adds the next page, if there is one, one request at a time.
    func loadMore(_ list: Listing, from library: Library) async {
        guard let next = lists[list]?.next, moreFailures[list] == nil, loadingMore.insert(list).inserted
        else { return }
        let refresh = refreshes[list]
        do {
            let page = try await library.channelPage(at: next)
            guard refreshes[list] == refresh else { return }
            loadingMore.remove(list)
            lists[list]?.add(page)
            guard originList == list else { return }
            var walked = Set(origin.map(\.path.listed))
            origin += (lists[list]?.topics ?? []).filter { walked.insert($0.path.listed).inserted }
        } catch {
            guard refreshes[list] == refresh else { return }
            loadingMore.remove(list)
            moreFailures[list] = error.localizedDescription
        }
    }

    /// "Tekrar dene" under the list.
    func retryMore(_ list: Listing, from library: Library) async {
        moreFailures[list] = nil
        await loadMore(list, from: library)
    }

    /// So that next topic does not end where a page does: one of the last five loaded is being read.
    func loadMoreAhead(from library: Library) async {
        guard let originList, let index = origin.firstIndex(where: { $0.path == currentTopic }),
              index >= origin.count - 5
        else { return }
        await loadMore(originList, from: library)
    }

    /// Whether a row is the topic last opened, in whichever list.
    func isCurrent(_ path: SitePath) -> Bool {
        currentTopic?.listed == path.listed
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

    func step(_ offset: Int) {
        guard let path = neighbor(offset) else { return }
        selection = path
        reveal = path
        // A list made anew shows this one too.
        if lists[list]?.topics.contains(where: { $0.path == path }) == true { listTops[list] = path }
    }

    func revealed() {
        reveal = nil
    }

    /// The topic at the top of each list when the reader last scrolled it.
    @ObservationIgnored var listTops: [Listing: SitePath] = [:]
    /// Set for a list that is about to be made anew, so that it can go where it was.
    private(set) var listPlace: SitePath?

    func keepListPlace() {
        // The list that was being touched is going away.
        isListBusy = false
        listPlace = listTops[list]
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
        isWide = true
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
        isWide = false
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

    @ObservationIgnored private var isWide = false
    @ObservationIgnored private var isRestoring = false
    /// Set while the topic is open only because there is room for it.
    @ObservationIgnored private var isOnlyRestored = false

    private func open(_ path: SitePath) {
        guard !isRestoring else { return }
        isOnlyRestored = false
        // The topic now lies over whatever panel it was opened from.
        panelsCoverTopic = false
        restoreList()
        adopt(path)
        currentTopic = path
        detailPath = []
        screens = [:]
        authors = [:]
        visit += 1
    }

    /// Takes the list on screen as the one to walk, if the topic is in it.
    private func adopt(_ path: SitePath) {
        guard !isRestoring, let topics = lists[list]?.topics, topics.contains(where: { $0.path == path })
        else { return }
        origin = topics
        originList = list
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
    /// Whether the reader follows the topic, as last tapped; a page loaded anew says it itself.
    var followed: Bool?
    @ObservationIgnored var followTurn = 0
    @ObservationIgnored var followSending: Task<Void, Never>?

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
        followed = nil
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
