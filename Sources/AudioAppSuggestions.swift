import Foundation

// A picker convenience, not a claim that an app is playing audio or that capture
// is supported. The full macOS-provided list remains available in Settings.
enum AudioAppSuggestions {
    private static let browsers: Set<String> = [
        "com.google.chrome", "com.apple.safari", "com.apple.safaritechnologypreview",
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly",
        "com.microsoft.edgemac", "com.brave.browser", "company.thebrowser.browser",
        "com.operasoftware.opera", "com.operasoftware.operagx", "com.vivaldi.vivaldi",
        "com.kagi.kagimacos", "app.zen-browser.zen"
    ]
    private static let meetings: Set<String> = [
        "us.zoom.xos", "com.microsoft.teams", "com.microsoft.teams2",
        "com.cisco.webexmeetingsapp", "com.webex.meetingmanager", "com.cisco.webex",
        "com.tinyspeck.slackmacgap", "com.hnc.discord", "com.apple.facetime",
        "com.tencent.meeting", "com.tencent.wemeet", "com.tencent.xinwechat",
        "com.bytedance.feishu", "com.electron.lark", "com.alibaba.dingtalkmac"
    ]
    private static let media: Set<String> = [
        "com.apple.quicktimeplayerx", "org.videolan.vlc", "com.colliderli.iina",
        "com.apple.music", "com.spotify.client", "com.apple.podcasts", "com.apple.tv",
        "com.firecore.infuse", "tv.plex.desktop"
    ]

    static func priority(for identifier: String) -> Int? {
        let id = identifier.lowercased()
        if browsers.contains(id) { return 0 }
        // Include browser release channels without exposing renderer/helper apps.
        for channel in [".beta", ".dev", ".canary", ".nightly"] where id.hasSuffix(channel) {
            if browsers.contains(String(id.dropLast(channel.count))) { return 0 }
        }
        if meetings.contains(id) { return 1 }
        if media.contains(id) { return 2 }
        return nil
    }
}
