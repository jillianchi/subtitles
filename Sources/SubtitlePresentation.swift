import Foundation

// Display immediately unless the user holds captions. While held, retain only
// the newest replacement, never a playback queue. History retains the full text.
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

    mutating func offer(_ item: Item) {
        defer { if !isHeld { displayPending() } }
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

    mutating func setHeld(_ held: Bool) {
        isHeld = held
        if !held { displayPending() }
    }

    private mutating func displayPending() {
        guard let next = pending else { return }
        isRevision = current?.id == next.id
        if !isRevision { previous = (correctedCurrent ?? current)?.text ?? "" }
        current = next
        pending = nil
        correctedCurrent = nil
    }
}
