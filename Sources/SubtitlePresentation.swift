import Foundation

// Apply model updates immediately. Revisions replace the current caption;
// a new segment preserves the final wording of the previous caption.
struct SubtitlePresentation: Equatable {
    struct Item: Equatable {
        let id: String
        let text: String
    }
    private(set) var current: Item?
    private(set) var previous = ""

    mutating func offer(_ item: Item) {
        guard item != current else { return }
        if item.id != current?.id { previous = current?.text ?? "" }
        current = item
    }
}
