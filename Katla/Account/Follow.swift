import Foundation
import Kanna

/// A topic page's way to follow the topic or to stop.
struct FollowLink: Equatable {
    let isFollowed: Bool
    let follow: SitePath
    let unfollow: SitePath

    static func read(_ document: HTMLDocument) -> FollowLink? {
        guard let link = document.at_xpath("//a[@id='track-topic-link']"),
              let follow = address(link["data-trackurl"]),
              let unfollow = address(link["data-untrackurl"])
        else { return nil }
        return FollowLink(isFollowed: link["data-tracked"] == "1", follow: follow, unfollow: unfollow)
    }

    /// Only the site's own two addresses for this: a page must not send Katla's request elsewhere.
    private static func address(_ href: String?) -> SitePath? {
        guard let path = href.flatMap(SitePath.init(href:)), path.value.hasPrefix("/baslik/takip-") else { return nil }
        return path
    }
}

enum FollowResult: Equatable {
    case done
    case refused
    case signedOut
}

extension TopicState {
    /// What the menu shows: the reader's last tap, else what was followed after signing in, else
    /// what the page said.
    func isFollowed(_ account: Account) -> Bool {
        followed ?? (account.followedSinceSignIn.contains(address.unfiltered) || page?.follow?.isFollowed == true)
    }

    /// The label changes at once, and back if the site does not take it.
    func toggleFollowed(_ account: Account) {
        let topic = address.unfiltered
        let link = page?.follow
        let was = isFollowed(account)
        followed = !was
        followTurn += 1
        let turn = followTurn
        let previous = followSending
        followSending = Task {
            // One request at a time, in the order of the taps.
            await previous?.value
            let done = await account.setFollowed(!was, topic: topic, link: link)
            if !done, turn == followTurn {
                followed = was
                account.followFailure = topic
            }
        }
    }
}
