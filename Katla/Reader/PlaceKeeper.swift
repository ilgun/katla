import SwiftUI

/// Keeps the line at the top of the screen where it is when the width changes. It notes the
/// place while the reader scrolls, and after a new width scrolls until that line is back.
@Observable
final class PlaceKeeper {
    /// The words to mark, after the place has been put back.
    private(set) var marked: Place?
    var position = ScrollPosition()

    /// The column's own coordinates, which scrolling does not change.
    nonisolated static let column = "column"

    /// What can be seen: the top edge in the window, the scroll offset and the width.
    struct Viewport: Equatable {
        var edge: CGFloat = 0
        var offset: CGFloat = 0
        var width: CGFloat = 0
    }

    /// Lines with their tops inside their text, and where each text is in the column.
    @ObservationIgnored private var lines: [Entry.ID: [TextLine]] = [:]
    @ObservationIgnored private var tops: [Entry.ID: CGFloat] = [:]
    @ObservationIgnored private var viewport = Viewport()
    /// The width that came with the last offset.
    @ObservationIgnored private var scrollWidth: CGFloat?
    @ObservationIgnored private var isScrolling = false
    /// Scrolls still allowed to put the place back; none when there is nothing to do.
    @ObservationIgnored private var tries = 0
    /// Set by a step, whose scroll no phase reports.
    @ObservationIgnored private var hasStepped = false
    /// Putting back after a block, which moves nothing the reader did and so marks nothing.
    @ObservationIgnored private var isQuiet = false
    /// Where the last of those scrolls went.
    @ObservationIgnored private var asked: CGFloat?
    /// The page the lines and the offset belong to.
    @ObservationIgnored private var shown: SitePath?
    @ObservationIgnored private var state: TopicState?
    @ObservationIgnored private var pending: Task<Void, Never>?

    var isRestoring: Bool { tries > 0 }

    func watch(_ state: TopicState) {
        self.state = state
    }

    func report(_ new: [TextLine], of entry: Entry.ID) {
        turn()
        // A text of another width has reflowed: the place to put back is the one from before it, even
        // if the reader was still coasting when the phone folded.
        // Another size or typeface does it too, at the same width.
        let reflowed = lines[entry]?.first.map { old in
            new.first.map { abs(old.width - $0.width) > 1 || old.style != $0.style } ?? false
        } ?? false
        lines[entry] = new
        if reflowed, state?.place != nil { arm() }
        if tries > 0 { restoreSoon() } else { note() }
    }

    func move(_ entry: Entry.ID, to frame: CGRect) {
        turn()
        tops[entry] = frame.minY
        // Moved and of another width, the new lines still to come.
        if let width = lines[entry]?.first?.width { fold(from: width, to: frame.width) }
        if tries > 0 { restoreSoon() } else { note() }
    }

    /// The offset alone, as on every frame of a scroll: nothing here may cost more than a look.
    /// Returns how far the reader moved: nothing for a new layout or for putting the place back.
    @discardableResult
    func see(offset: CGFloat, width: CGFloat) -> CGFloat {
        turn()
        // A fold may show first as an offset the narrower or wider page was clamped to.
        if let scrollWidth { fold(from: scrollWidth, to: width) }
        scrollWidth = width
        let moved = isScrolling && tries == 0 ? abs(offset - viewport.offset) : 0
        viewport.offset = offset
        guard viewport.width > 0 else { return moved }
        if tries > 0 {
            restoreSoon()
        } else if hasStepped {
            hasStepped = false
            note(evenWhenStill: true)
        } else {
            note()
        }
        return moved
    }

    /// A screen on or back, keeping one line of the one before. `visible` is the height that can be
    /// read, `end` the last offset there is.
    func step(_ direction: CGFloat, visible: CGFloat, end: CGFloat) {
        tries = 0
        pending?.cancel()
        hasStepped = true
        position.scrollTo(y: Self.offset(after: viewport.offset, direction, visible: visible, line: linePitch, end: end))
    }

    static func offset(after offset: CGFloat, _ direction: CGFloat, visible: CGFloat, line: CGFloat, end: CGFloat) -> CGFloat {
        min(max(offset + direction * max(visible - line, line), 0), max(end, 0))
    }

    /// From one line to the next, as the entries are set.
    private var linePitch: CGFloat {
        lines.values.lazy.compactMap { own in
            zip(own, own.dropFirst()).first { $0.paragraph == $1.paragraph }.map { $1.top - $0.top }
        }.first ?? 28
    }

    func see(edge: CGFloat, width: CGFloat) {
        turn()
        see(Viewport(edge: edge, offset: viewport.offset, width: width))
    }

    func see(_ new: Viewport) {
        turn()
        guard new.width > 0 else { return }
        let old = viewport
        viewport = new
        // Also a screen made anew for the other pose finds the width it left behind.
        if let width = state?.width, abs(width - new.width) > 1, state?.place != nil { arm() }
        if old.width != new.width { state?.width = new.width }
        if tries > 0 { restoreSoon() } else { note() }
    }

    func scrolling(_ phase: ScrollPhase) {
        // The reader's own finger ends any putting back, right after a fold too.
        if phase == .interacting {
            tries = 0
            pending?.cancel()
        }
        let isScrolling = phase != .idle && tries == 0
        if self.isScrolling, !isScrolling, tries == 0 { note(evenWhenStill: true) }
        self.isScrolling = isScrolling
    }

    /// Entries have left the page or come back to it. The line being read keeps its height; if
    /// its entry has gone, the first line of the next one takes that height, or the last line of
    /// the one before when none follows.
    func entriesChanged() {
        guard let state, let place = state.place else { return }
        let shown = Set(state.entries.map(\.id))
        // With everything hidden there is nothing to move; the place waits for an entry to return.
        guard !shown.isEmpty else { return }
        if !shown.contains(place.anchor.entry) {
            let all = (state.page?.entries ?? []).map(\.id)
            guard let gone = all.firstIndex(of: place.anchor.entry) else { return }
            let next = all[gone...].first(where: shown.contains)
            let taking = next.flatMap { lines[$0]?.first } ?? all[..<gone].last(where: shown.contains).flatMap { lines[$0]?.last }
            guard var line = taking else { return }
            line.top = place.top
            state.place = Place(first: [line], below: -.greatestFiniteMagnitude)
            state.place?.edge = place.edge
        }
        arm()
        isQuiet = true
        restoreSoon()
    }

    /// Another page in the same screen starts at its top, with nothing carried over.
    private func turn() {
        guard let path = state?.page?.path, path != shown else { return }
        if shown != nil {
            pending?.cancel()
            tries = 0
            marked = nil
            viewport.offset = 0
            position = ScrollPosition()
        }
        shown = path
    }

    /// Arms before anything can be noted from a layout that is half one width and half another.
    private func fold(from old: CGFloat, to new: CGFloat) {
        if tries == 0, abs(old - new) > 1, state?.place != nil { arm() }
    }

    private func arm() {
        isQuiet = false
        tries = 6
        asked = nil
        marked = nil
        isScrolling = false
    }

    /// Only scrolling changes the place: a new layout moves lines without the reader moving.
    private func note(evenWhenStill: Bool = false) {
        guard isScrolling || evenWhenStill || state?.place == nil else { return }
        // At the top there is no place to keep: the page stays at its top, also through the sizes
        // the first layout passes through.
        guard viewport.offset > 0.5 else {
            state?.place = nil
            return
        }
        // Only the page on screen: lines of another page may still be held.
        for entry in state?.page?.entries ?? [] {
            guard let own = lines[entry.id], let start = start(of: entry.id), let last = own.last,
                  start + last.top >= viewport.edge - 0.5,
                  // Asked last and of few: this runs on every frame of a scroll.
                  state?.hides(entry) != true
            else { continue }
            guard var line = own.first(where: { start + $0.top >= viewport.edge - 0.5 }) else { continue }
            line.top += start
            state?.place = Place(first: [line], below: viewport.edge)
            return
        }
    }

    /// Where a text begins in the window now.
    private func start(of entry: Entry.ID) -> CGFloat? {
        tops[entry].map { viewport.edge - viewport.offset + $0 }
    }

    /// Lines and width arrive in no fixed order, and a fold passes through other sizes on the way.
    /// So wait until the layout has been still for a moment.
    private func restoreSoon() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            self?.restore()
        }
    }

    private func restore() {
        guard tries > 0 else { return }
        guard let place = state?.place, let held = lines[place.anchor.entry] else { return }
        guard let line = held.first(where: { $0.holds(place.anchor) }) else {
            tries = 0
            return
        }
        // As far below the top of what can be read as it was, whatever bar is over it now.
        guard let start = start(of: place.anchor.entry) else { return }
        let error = start + line.top - (viewport.edge + max(place.top - place.edge, 0))
        tries -= 1
        let target = max(viewport.offset + error, 0)
        // Asking for the same offset again moves nothing: the page cannot go further that way.
        if abs(error) > 0.5, tries > 0, asked.map({ abs($0 - target) > 0.5 }) ?? true {
            asked = target
            position.scrollTo(y: target)
            // A scroll that does not move reports nothing, so look again anyway.
            restoreSoon()
        } else {
            tries = 0
            if !isQuiet { marked = place }
        }
    }

    func fade() {
        marked = nil
    }
}
