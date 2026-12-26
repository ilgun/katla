import SwiftUI

/// Keeps the line at the top of the screen where it is when the width changes. It notes the
/// place while the reader scrolls, and after a new width scrolls until that line is back.
@Observable
final class PlaceKeeper {
    /// The words to mark, after the place has been put back.
    private(set) var marked: Place?
    var position = ScrollPosition()

    /// What can be seen: the top edge in the window, the scroll offset and the width.
    struct Viewport: Equatable {
        var edge: CGFloat = 0
        var offset: CGFloat = 0
        var width: CGFloat = 0
    }

    @ObservationIgnored private var lines: [Entry.ID: [TextLine]] = [:]
    @ObservationIgnored private var viewport = Viewport()
    @ObservationIgnored private var isScrolling = false
    /// Scrolls still allowed to put the place back; none when there is nothing to do.
    @ObservationIgnored private var tries = 0
    @ObservationIgnored private var state: TopicState?
    @ObservationIgnored private var pending: Task<Void, Never>?

    func watch(_ state: TopicState) {
        self.state = state
    }

    func report(_ new: [TextLine], of entry: Entry.ID) {
        // A text of another width has reflowed: the place to put back is the one from before it, even
        // if the reader was still coasting when the phone folded.
        let reflowed = lines[entry]?.first.map { old in new.first.map { abs(old.width - $0.width) > 1 } ?? false } ?? false
        lines[entry] = new
        if reflowed, state?.place != nil { arm() }
        if tries > 0 { restoreSoon() } else { note() }
    }

    func see(_ new: Viewport) {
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

    private func arm() {
        tries = 6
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
        let all = (state?.page?.entries ?? []).flatMap { lines[$0.id] ?? [] }
        if let place = Place(first: all, below: viewport.edge) { state?.place = place }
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
        guard let place = state?.place,
              let line = lines[place.anchor.entry]?.first(where: { $0.holds(place.anchor) })
        else { return }
        // Never above what can be read, should this width have more over the text.
        let error = line.top - max(place.top, viewport.edge)
        tries -= 1
        if abs(error) > 0.5, tries > 0 {
            position.scrollTo(y: max(viewport.offset + error, 0))
        } else {
            tries = 0
            marked = place
        }
    }

    func fade() {
        marked = nil
    }
}
