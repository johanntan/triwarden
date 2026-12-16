import AppKit
import Observation

/// Whether the vault window shows its item list and sidebar as standard macOS lists (AppKit tables and outlines)
/// instead of the app's own drawn ones.
///
/// The drawn lists carry the app's motion (groups folding like an accordion, rows slipping out), but VoiceOver can't
/// read them as a table: it never hears how many items there are, and it doesn't follow the arrow keys. The standard
/// lists read like Mail's message list and Finder's sidebar. So they come on by themselves while VoiceOver or Switch
/// Control runs (and go again when it stops), and anyone can keep them on in Settings › General.
@MainActor @Observable
final class AssistiveTech {
    static let shared = AssistiveTech()

    /// VoiceOver or Switch Control is running right now.
    private(set) var assistiveTechRunning = false

    /// The user's own choice in Settings (stored under `Pref.systemLists`).
    var userPrefersSystemLists: Bool {
        didSet { UserDefaults.standard.set(userPrefersSystemLists, forKey: Pref.systemLists) }
    }

    /// `--native-lists` forces them on and `--drawn-lists` off (UI tests, comparing the two).
    private let forcedOn = CommandLine.arguments.contains("--native-lists")
    private let forcedOff = CommandLine.arguments.contains("--drawn-lists")

    /// Show the standard lists.
    var prefersNativeLists: Bool { !forcedOff && (forcedOn || assistiveTechRunning || userPrefersSystemLists) }

    @ObservationIgnored private var observers: [NSKeyValueObservation] = []

    private init() {
        userPrefersSystemLists = UserDefaults.standard.bool(forKey: Pref.systemLists)
        refresh()
        // Both are KVO-observable, so turning VoiceOver on (⌘F5) mid-session swaps the lists right away.
        let workspace = NSWorkspace.shared
        observers = [
            workspace.observe(\.isVoiceOverEnabled) { _, _ in Task { @MainActor in AssistiveTech.shared.refresh() } },
            workspace.observe(\.isSwitchControlEnabled) { _, _ in Task { @MainActor in AssistiveTech.shared.refresh() } },
        ]
    }

    private func refresh() {
        let workspace = NSWorkspace.shared
        let running = workspace.isVoiceOverEnabled || workspace.isSwitchControlEnabled
        if running != assistiveTechRunning { assistiveTechRunning = running }
    }
}
