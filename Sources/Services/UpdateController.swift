import Foundation
import Observation
import Sparkle

/// Wraps Sparkle's updater so views and `AppState` never import Sparkle directly.
///
/// Sparkle owns the appcast feed, EdDSA signature checks, download, atomic bundle
/// replacement and relaunch. This type exposes only what the UI needs: start the
/// scheduled checks, check on demand, and read/write the auto-check preference.
@MainActor
@Observable
final class UpdateController {

    private let controller: SPUStandardUpdaterController
    private var canCheckObservation: NSKeyValueObservation?
    private var hasStarted = false

    /// False while a check or an install is already in flight.
    private(set) var canCheckForUpdates = false

    /// Sparkle persists this in UserDefaults; `SUEnableAutomaticChecks` in Info.plist
    /// seeds the first launch.
    var automaticallyChecksForUpdates: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )

        canCheckObservation = controller.updater.observe(
            \.canCheckForUpdates, options: [.initial, .new]
        ) { [weak self] updater, _ in
            let canCheck = updater.canCheckForUpdates
            Task { @MainActor in
                self?.canCheckForUpdates = canCheck
            }
        }
    }

    /// Sparkle must not begin checking before the app has finished launching, so the
    /// caller starts it from the first window's `onAppear`.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        controller.startUpdater()
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var currentBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }
}
