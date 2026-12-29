import Foundation

// One pending replacement, never a playback queue. History retains the full text.
struct SubtitlePresentation: Equatable {
    struct Item: Equatable {
        let id: String
        let text: String
    }
    private(set) var current: Item?
    private(set) var previous = ""
    private(set) var isHeld = false
    private(set) var isRevision = false
    private(set) var skippedUpdates = 0
    private var pending: Item?
    private var correctedCurrent: Item?
    private var shownAt = -Double.infinity
    static let readingInterval = 3.0

    mutating func offer(_ item: Item) {
        if item == current {
            if pending?.id == item.id { pending = nil }
            correctedCurrent = nil
            return
        }
        guard item != pending else { return }
        if item.id == current?.id {
            // If newer speech supersedes this revision, retain corrected previous
            // context instead of carrying an obsolete negation into the overlay.
            correctedCurrent = item
            if pending == nil || pending?.id == item.id { pending = item }
            return
        }
        if pending != nil { skippedUpdates += 1 }
        pending = item
    }

    mutating func setHeld(_ held: Bool) { isHeld = held }

    mutating func tick(at now: Double) {
        guard !isHeld, let next = pending,
              now - shownAt >= Self.readingInterval else { return }
        isRevision = current?.id == next.id
        if !isRevision { previous = (correctedCurrent ?? current)?.text ?? "" }
        current = next
        pending = nil
        correctedCurrent = nil
        shownAt = now
    }
}
