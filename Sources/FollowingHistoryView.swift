import AppKit
import SwiftUI

// macOS 14 doesn't expose SwiftUI's newer scroll-phase callbacks. AppKit user
// scroll events let us distinguish deliberate scrollback from content resizing.
@MainActor
struct FollowingHistoryView: NSViewRepresentable {
    let entries: [ConversationEntry]
    let translationActive: Bool
    let jumpRequest: Int
    let onFollowingChanged: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> HistoryScrollView {
        let scroll = HistoryScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.horizontalScrollElasticity = .none
        scroll.verticalScrollElasticity = .none
        context.coordinator.attach(scroll)
        return scroll
    }

    func updateNSView(_ scroll: HistoryScrollView, context: Context) {
        context.coordinator.update(self)
    }

    @MainActor
    final class Coordinator: NSObject {
        private weak var scroll: HistoryScrollView?
        private let host = FlippedHistoryHost(rootView: AnyView(EmptyView()))
        private var policy = HistoryFollowPolicy()
        private var parent: FollowingHistoryView?
        private var displayedEntries: [ConversationEntry] = []
        private var displayedActive = false
        private var lastJump = 0
        private var lastSize = NSSize.zero
        private var isRendering = false
        private var relayoutPending = false

        func attach(_ scroll: HistoryScrollView) {
            self.scroll = scroll
            host.isFlipped = true
            scroll.documentView = host
            host.onContentSizeChange = { [weak self] in self?.queueRelayout() }
            scroll.onUserScroll = { [weak self] in self?.userScrolled() }
            scroll.onViewportResize = { [weak self] in self?.renderIfNeeded(force: true) }
            NotificationCenter.default.addObserver(self, selector: #selector(didLiveScroll(_:)),
                name: NSScrollView.didLiveScrollNotification, object: scroll)
            NotificationCenter.default.addObserver(self, selector: #selector(didLiveScroll(_:)),
                name: NSScrollView.didEndLiveScrollNotification, object: scroll)
        }

        deinit { NotificationCenter.default.removeObserver(self) }

        func update(_ parent: FollowingHistoryView) {
            self.parent = parent
            if parent.jumpRequest != lastJump {
                lastJump = parent.jumpRequest
                policy.jumpToLive()
                renderIfNeeded(force: true)
            } else {
                renderIfNeeded(force: false)
            }
        }

        @objc private func didLiveScroll(_ notification: Notification) { userScrolled() }

        private func queueRelayout() {
            guard !relayoutPending else { return }
            relayoutPending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.relayoutPending = false
                self.layoutDocument()
            }
        }

        private func layoutDocument() {
            guard !isRendering, let scroll else { return }
            let height = max(scroll.contentSize.height, host.fittingSize.height)
            guard abs(host.frame.height - height) > 0.5 else { return }
            isRendering = true
            defer { isRendering = false }
            let heldOrigin = scroll.contentView.bounds.origin
            host.setFrameSize(NSSize(width: scroll.contentSize.width, height: height))
            scroll.contentView.scroll(to: NSPoint(x: 0,
                y: policy.isFollowing ? max(0, height - scroll.contentSize.height)
                    : min(heldOrigin.y, max(0, height - scroll.contentSize.height))))
            scroll.reflectScrolledClipView(scroll.contentView)
        }

        private func userScrolled() {
            guard !isRendering, let scroll else { return }
            let previous = policy.isFollowing
            let distance = max(0, host.bounds.height - scroll.documentVisibleRect.maxY)
            policy.userScrolled(distanceFromBottom: distance)
            if previous != policy.isFollowing {
                parent?.onFollowingChanged(policy.isFollowing)
                if policy.isFollowing { renderIfNeeded(force: true) }
            }
        }

        private func renderIfNeeded(force: Bool) {
            guard !isRendering, let scroll, let parent else { return }
            let size = scroll.contentSize
            guard size.width > 0, size.height > 0 else { return }
            let entries = policy.shouldApplyUpdates ? parent.entries : displayedEntries
            let active = policy.shouldApplyUpdates ? parent.translationActive : displayedActive
            guard force || entries != displayedEntries || active != displayedActive || size != lastSize else { return }
            isRendering = true
            defer { isRendering = false }
            let heldOrigin = scroll.contentView.bounds.origin
            displayedEntries = entries
            displayedActive = active
            lastSize = size
            host.rootView = AnyView(ConversationHistoryRows(entries: entries, translationActive: active)
                .padding(8).frame(width: size.width, alignment: .topLeading))
            host.layoutSubtreeIfNeeded()
            let height = max(size.height, host.fittingSize.height)
            host.setFrameSize(NSSize(width: size.width, height: height))
            if policy.isFollowing {
                scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, height - size.height)))
            } else {
                // Frozen history keeps both text and its pixel position stable.
                scroll.contentView.scroll(to: NSPoint(x: 0, y: min(heldOrigin.y, max(0, height - size.height))))
            }
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
}

@MainActor
final class HistoryScrollView: NSScrollView {
    var onUserScroll: (() -> Void)?
    var onViewportResize: (() -> Void)?
    private var viewportSize = NSSize.zero

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        if event.scrollingDeltaY != 0 { onUserScroll?() }
    }

    override func keyDown(with event: NSEvent) {
        super.keyDown(with: event)
        if [49, 115, 116, 119, 121, 125, 126].contains(event.keyCode) { onUserScroll?() }
    }

    override func layout() {
        super.layout()
        if contentSize != viewportSize {
            viewportSize = contentSize
            onViewportResize?()
        }
    }
}

@MainActor
private final class FlippedHistoryHost: NSHostingView<AnyView> {
    var onContentSizeChange: (() -> Void)?
    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        onContentSizeChange?()
    }
}
