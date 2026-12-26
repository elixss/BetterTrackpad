import AppKit
import Combine
import Sparkle

/// Updates über Sparkle. Welche Versionen es gibt, steht in der appcast.xml, die an jedem
/// Release auf GitHub hängt.
///
/// Die Adresse setzt nur `scripts/release.sh` ein. Eigene Builds und Forks haben keine und
/// ersetzen sich deshalb nie selbst.
@MainActor
final class Updater: NSObject, ObservableObject {
    /// Eine neue Version, auf die Sparkle noch nicht selbst hingewiesen hat.
    @Published private(set) var available: String?
    @Published private(set) var canCheck = false
    /// Meldet eine neue Version, während die App im Hintergrund ist.
    var onFound: ((String) -> Void)?
    private var controller: SPUStandardUpdaterController?

    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    var isSupported: Bool { controller != nil }

    var checksAutomatically: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }

    var installsAutomatically: Bool {
        get { controller?.updater.automaticallyDownloadsUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyDownloadsUpdates = newValue
        }
    }

    func start() {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        guard controller == nil, !feed.isEmpty else { return }
        let controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    /// Sparkle zeigt danach selbst, was es gefunden hat.
    func check() {
        // Ohne Dock-Symbol bliebe das Fenster sonst hinter den anderen.
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
}

/// Bei der täglichen Suche drängt sich kein Fenster vor eine andere App. Dann genügen eine
/// Einblendung, der Eintrag im Menü und die Karte im Hauptfenster.
extension Updater: SPUStandardUserDriverDelegate {
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { immediateFocus }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        let version = update.displayVersionString
        MainActor.assumeIsolated {
            available = version
            onFound?(version)
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { available = nil }
    }
}
