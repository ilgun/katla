import Foundation
import Observation

/// What Katla asks the site about the reader's session. The live site, or an invented one in
/// debug builds.
protocol AccountSite: AnyObject {
    /// Never shows the reader anything. A failed connection or a check proves nothing.
    func whoIsSignedIn() async -> SignedInMarks
    /// Asks the site to end the session, and whatever comes of it removes the site's data here.
    func endSession() async
    /// Done once what a sign-out of an earlier launch left behind has been removed.
    func finishLeaving() async
    /// The list of followed topics, never showing the reader anything.
    func olay() async -> OlayAnswer
    /// Follows a topic or stops. Without a link the topic's page is asked for one.
    func setFollowed(_ followed: Bool, topic: SitePath, link: FollowLink?) async -> FollowResult
    func makeSignInPage() -> SignInPage
}

/// Whether the reader is signed in, kept outside the views. Of the account, only the name the
/// site shows and whether its session is over are stored.
@Observable
final class Account {
    enum State: Equatable {
        case signedOut
        case signedIn(String)
        /// The site has said that the session of this name is over.
        case ended(String)

        var isSignedIn: Bool {
            if case .signedIn = self { true } else { false }
        }
    }

    private(set) var state: State {
        didSet {
            store()
            if case .signedIn = state {} else { hasNew = false }
            if state != oldValue { onChange?(state) }
        }
    }
    /// Called at the change itself, before any view has seen it.
    @ObservationIgnored var onChange: ((State) -> Void)?

    /// The dot: olay has something the reader has not seen in the list.
    private(set) var hasNew = false

    /// The topic whose following did not change, until the line about it has been shown.
    var followFailure: SitePath?
    /// Followed on coming back from the sign-in page, whose pages were loaded before.
    private(set) var followedSinceSignIn: Set<SitePath> = []
    /// To be followed once the reader is signed in.
    @ObservationIgnored private(set) var topicToFollow: SitePath?

    /// The lists there are: olay only with an account, also one whose session has ended.
    var feeds: [Feed] {
        state == .signedOut ? Feed.allCases.filter { $0 != .olay } : Feed.allCases
    }

    /// The site's sign-in page while the reader is on it. Held here, so that folding cannot make a
    /// new one.
    private(set) var page: SignInPage?

    @ObservationIgnored private var site: (any AccountSite)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private(set) var isAsking = false
    @ObservationIgnored private var asksAgain = false
    /// Goes up when an answer still on its way no longer counts.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var hasAskedAtOpening = false
    /// The sign-in page has led elsewhere.
    @ObservationIgnored private var hasPassedSignIn = false
    /// The site has not yet said who came out of the sign-in page.
    @ObservationIgnored private var isOwedAnswer = false
    @ObservationIgnored private var signOuts = 0
    @ObservationIgnored private var isChecking = false
    /// Done when the last sign-out is.
    @ObservationIgnored private(set) var leaving: Task<Void, Never>?

    /// Set from the tap on Çıkış yap until the site's data is gone, so that a launch after an app
    /// that ended in between removes it.
    static let leavingKey = "account.leaving"
    private static let nameKey = "account.name"
    private static let endedKey = "account.ended"
    private static let seenKey = "olay.seen"

    init(site: (any AccountSite)? = nil, defaults: UserDefaults = LaunchDefaults.current) {
        self.site = site
        self.defaults = defaults
        if let name = defaults.string(forKey: Self.nameKey) {
            state = defaults.bool(forKey: Self.endedKey) ? .ended(name) : .signedIn(name)
        } else {
            state = .signedOut
        }
    }

    static func forLaunch() -> Account {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let account = Account(site: arguments.contains("-sample") ? SampleAccountSite() : nil)
        switch arguments.firstIndex(of: "-account").flatMap({ arguments.dropFirst($0 + 1).first }) {
        case "signed-in": account.state = .signedIn(SampleAccountSite.name)
        case "ended": account.state = .ended(SampleAccountSite.name)
        default: break
        }
        return account
        #else
        return Account()
        #endif
    }

    /// The live site, once the app has its session.
    func attach(_ session: WebSession?) {
        // An invented site has nothing to open.
        if session == nil, site != nil { siteOpened() }
        guard site == nil, let session else { return }
        site = session
        session.onOpen = { [weak self] in self?.siteOpened() }
    }

    /// Once a launch, and only when a name is stored: whether its session still holds.
    func siteOpened() {
        guard !hasAskedAtOpening else { return }
        hasAskedAtOpening = true
        if state != .signedOut { ask() }
        Task { await checkOlay() }
    }

    /// Whether olay has something new: asked when the app has opened the site, after signing in and
    /// when a list is refreshed. Never by a timer.
    func checkOlay() async {
        guard case .signedIn = state, let site, !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        let asked = generation
        let answer = await site.olay()
        guard asked == generation else { return }
        switch answer {
        case .rows(let rows):
            if case .signedIn = state { hasNew = OlayPage.isNew(rows, after: seen) }
        case .signedOut:
            sessionEnded()
        case .unknown:
            break
        }
    }

    /// The reader has the list in front of them.
    func saw(_ rows: [TopicSummary]) {
        guard state != .signedOut else { return }
        defaults.set(OlayPage.counts(of: rows), forKey: Self.seenKey)
        hasNew = false
    }

    /// Whether the site took it.
    func setFollowed(_ followed: Bool, topic: SitePath, link: FollowLink?) async -> Bool {
        guard let site else { return false }
        let result = await site.setFollowed(followed, topic: topic, link: link)
        if result == .signedOut { sessionEnded() }
        if result == .done, !followed { followedSinceSignIn.remove(topic) }
        return result == .done
    }

    private func followAfterSignIn() {
        guard let topic = topicToFollow else { return }
        topicToFollow = nil
        Task {
            if await setFollowed(true, topic: topic, link: nil) {
                followedSinceSignIn.insert(topic)
            } else {
                followFailure = topic
            }
        }
    }

    /// A page of the site says that nobody is signed in.
    func sessionEnded() {
        take(.signedOut)
    }

    private var seen: [String: Int] {
        defaults.dictionary(forKey: Self.seenKey) as? [String: Int] ?? [:]
    }

    /// `following` is the topic the reader tapped to follow, which is followed once signed in.
    func openSignInPage(following: SitePath? = nil) {
        guard page == nil, let site else { return }
        topicToFollow = following
        let page = site.makeSignInPage()
        page.onPage = { [weak self] in self?.pageArrived() }
        hasPassedSignIn = false
        self.page = page
        Task {
            // A sign-out still on its way would remove the new session.
            await leaving?.value
            await site.finishLeaving()
            if self.page === page { page.start() }
        }
    }

    /// Vazgeç. A reader who got past the sign-in page may be signed in, so the site is asked once
    /// more; otherwise nothing changes, also not by an answer that is still on its way.
    func closeSignInPage() {
        forgetQuestions()
        page?.stop()
        page = nil
        if hasPassedSignIn {
            hasPassedSignIn = false
            isOwedAnswer = true
            ask()
        } else {
            topicToFollow = nil
        }
    }

    /// The reader is back in the app: a question that failed is asked again.
    func cameBack() {
        if isOwedAnswer { ask() }
    }

    func signOut() {
        forgetQuestions()
        isOwedAnswer = false
        topicToFollow = nil
        followedSinceSignIn = []
        defaults.set(true, forKey: Self.leavingKey)
        defaults.removeObject(forKey: Self.seenKey)
        state = .signedOut
        signOuts += 1
        let mine = signOuts
        leaving = Task { [site] in
            guard let site else { return }
            await site.endSession()
            // Not while a later sign-out is still on its way.
            if mine == signOuts { defaults.removeObject(forKey: Self.leavingKey) }
        }
    }

    private func pageArrived() {
        hasPassedSignIn = true
        isOwedAnswer = true
        ask()
    }

    /// Neither the answer on its way counts nor a question waiting to follow it.
    private func forgetQuestions() {
        generation += 1
        asksAgain = false
    }

    /// One question at a time; one asked for meanwhile follows the answer.
    private func ask() {
        guard let site else { return }
        guard !isAsking else {
            asksAgain = true
            return
        }
        isAsking = true
        Task {
            repeat {
                asksAgain = false
                let asked = generation
                let marks = await site.whoIsSignedIn()
                if asked == generation { take(marks) }
            } while asksAgain
            isAsking = false
        }
    }

    private func take(_ marks: SignedInMarks) {
        if marks != .unknown { isOwedAnswer = false }
        switch marks {
        case .signedIn(let name):
            state = .signedIn(name)
            page?.stop()
            page = nil
            followAfterSignIn()
            Task { await checkOlay() }
        case .signedOut:
            // Only a page that says so ends a session.
            if case .signedIn(let name) = state { state = .ended(name) }
        case .unknown:
            break
        }
    }

    private func store() {
        switch state {
        case .signedOut:
            defaults.removeObject(forKey: Self.nameKey)
            defaults.removeObject(forKey: Self.endedKey)
        case .signedIn(let name):
            defaults.set(name, forKey: Self.nameKey)
            defaults.set(false, forKey: Self.endedKey)
        case .ended(let name):
            defaults.set(name, forKey: Self.nameKey)
            defaults.set(true, forKey: Self.endedKey)
        }
    }
}
