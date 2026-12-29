import Foundation

// Only user scroll events can pause following. Content growth and translation
// revisions must not be mistaken for the user choosing to read older turns.
struct HistoryFollowPolicy {
    private(set) var isFollowing = true

    mutating func userScrolled(distanceFromBottom: Double) {
        isFollowing = distanceFromBottom <= 28
    }

    mutating func jumpToLive() { isFollowing = true }

    var shouldApplyUpdates: Bool { isFollowing }
}
