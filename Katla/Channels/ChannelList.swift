import Foundation
import Observation
import SwiftUI

/// What the site lists, and where the reader is in it. Outside the screen: a fold makes the views
/// anew, and that must not load again or lose the place.
@Observable
final class ChannelList {
    /// Nil until the site has answered once.
    private(set) var channels: [Channel]?
    /// Why the last load failed.
    private(set) var failure: String?
    /// A later load failed and the channels of an earlier one are still shown.
    var isRefreshFailed = false

    /// The first channel wholly on screen, and the point of the screen it is at.
    @ObservationIgnored var place: (channel: Channel.ID, point: UnitPoint)?
    /// Not the screen's own task, which a fold would cancel.
    @ObservationIgnored private var loading: Task<Void, Never>?

    /// The screen is closed: opened again it starts at the top, and a load that failed is tried
    /// again. Not on a fold, which leaves it open.
    func leave() {
        place = nil
        failure = nil
    }

    func load(from library: Library, pins: PinList) async {
        if let loading { return await loading.value }
        failure = nil
        let task = Task {
            do {
                let listed = try await library.channels()
                channels = listed
                pins.update(from: listed)
            } catch {
                failure = error.localizedDescription
                isRefreshFailed = channels != nil
            }
            loading = nil
        }
        loading = task
        await task.value
    }
}
