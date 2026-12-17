import AppKit
import Observation

/// Whether the vault window shows its item list and sidebar as standard macOS lists (AppKit tables and outlines)
/// instead of the app's own drawn ones.
///
/// The drawn lists carry the app's motion (groups folding like an accordion, rows slipping out), but VoiceOver can't
/// read them as a table: it never hears how many items there are, and it doesn't follow the arrow keys. The standard
/// lists read like Mail's message list and Finder's sidebar. So they come on by themselves when VoiceOver or Switch
/// Control starts (and go again when it stops), and anyone can keep them on, or turn them off, in Settings › General.
@MainActor @Observable
final class AssistiveTech {
    static let shared = AssistiveTech()

    /// VoiceOver or Switch Control is running right now.
    private(set) var assistiveTechRunning = false

    /// The user's own choice in Settings (stored under `Pref.systemLists`).
    var userPrefersSystemLists: Bool {
        didSet { UserDefaults.standard.set(userPrefersSystemLists, forKey: Pref.systemLists) }
    }

    /// The user turned the standard lists off while VoiceOver or Switch Control was running. Kept until the next time
    /// one of them starts, so the switch in Settings always does what it says.
    private var userOptedOut = false

    /// What the switch in Settings shows.
    var systemListsOn: Bool {
        get { (assistiveTechRunning && !userOptedOut) || userPrefersSystemLists }
        set {
            userPrefersSystemLists = newValue
            userOptedOut = !newValue && assistiveTechRunning
        }
    }

    /// `--native-lists` forces them on and `--drawn-lists` off (UI tests, comparing the two).
    private let forcedOn = CommandLine.arguments.contains("--native-lists")
    private let forcedOff = CommandLine.arguments.contains("--drawn-lists")

    /// Show the standard lists.
    var prefersNativeLists: Bool { !forcedOff && (forcedOn || systemListsOn) }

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
        // `isVoiceOverEnabled` can stay true after VoiceOver has quit (seen when it was quit through AppleScript), so
        // VoiceOver only counts while its process is running too. It's a background agent, so the workspace's launch
        // notifications skip it; `runningApplications` (KVO-observable) does include it.
        observers.append(workspace.observe(\.runningApplications) { _, _ in
            Task { @MainActor in AssistiveTech.shared.refresh() }
        })
    }

    private static let voiceOverID = "com.apple.VoiceOver"

    private func refresh() {
        let workspace = NSWorkspace.shared
        let voiceOver = workspace.isVoiceOverEnabled
            && !NSRunningApplication.runningApplications(withBundleIdentifier: Self.voiceOverID).isEmpty
        let running = voiceOver || workspace.isSwitchControlEnabled
        guard running != assistiveTechRunning else { return }
        if running { userOptedOut = false }  // a fresh start turns them back on
        assistiveTechRunning = running
    }
}
