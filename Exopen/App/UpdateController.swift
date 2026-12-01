import AppKit
import Sparkle

/// Updates through Sparkle. The appcast is an asset of the latest GitHub release (`SUFeedURL` in
/// project.yml), signed with the EdDSA key whose public half is `SUPublicEDKey` (Config/Exopen.xcconfig).
///
/// Exopen lives in the menu bar and is rarely the active app, so an update found by a scheduled check
/// isn't put in front of whatever the user is doing (Sparkle's gentle reminders): the menu bar menu
/// offers it until the user looks at it.
@MainActor
@Observable
final class UpdateController: NSObject {
    /// The version of an update that a scheduled check found and the user hasn't looked at yet.
    private(set) var pendingVersion: String?
    /// Called before Sparkle shows a window, which needs Exopen to act as a regular app to stay in front.
    @ObservationIgnored var windowWillShow: (() -> Void)?
    @ObservationIgnored private var controller: SPUStandardUpdaterController!

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
    }

    func start() {
        controller.startUpdater()
    }

    /// Sparkle keeps this in Exopen's defaults; reading it here keeps a single source.
    var automaticallyChecks: Bool {
        get {
            access(keyPath: \.automaticallyChecks)
            return controller.updater.automaticallyChecksForUpdates
        }
        set {
            withMutation(keyPath: \.automaticallyChecks) {
                controller.updater.automaticallyChecksForUpdates = newValue
            }
        }
    }

    @objc func checkForUpdates(_ sender: Any?) {
        windowWillShow?()
        controller.checkForUpdates(sender)
    }
}

extension UpdateController: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action != #selector(checkForUpdates(_:)) || controller.updater.canCheckForUpdates
    }
}

extension UpdateController: SPUUpdaterDelegate {
    #if DEBUG
    // A Debug build only checks when asked: on its own it would offer to replace build/debug with the
    // latest release.
    func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool { false }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if updateCheck == .updatesInBackground { throw CocoaError(.userCancelled) }
    }
    #endif
}

// Sparkle calls the user driver's delegate on the main thread, but its protocol isn't annotated.
extension UpdateController: @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        // Sparkle shows it right away only when Exopen is in front anyway, such as with Settings open.
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if handleShowingUpdate {
            windowWillShow?()
        } else {
            pendingVersion = update.displayVersionString
        }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        pendingVersion = nil
    }

    func standardUserDriverWillFinishUpdateSession() {
        pendingVersion = nil
    }
}
