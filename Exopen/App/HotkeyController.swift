import AppKit
import ExopenCore
import ExopenPlatform
import KeyboardShortcuts

// KeyboardShortcuts.Name isn't Sendable; the names are only used on the main actor.
@MainActor
extension KeyboardShortcuts.Name {
    static let openInTerminal = Self("openInTerminal")
    static let openInEditor = Self("openInEditor")
    static let copyPath = Self("copyPath")

    static let all: [Self] = [.openInTerminal, .openInEditor, .copyPath]
}

/// Global shortcuts. With "Only in Finder" they are registered only while Finder is the active app, so
/// the same keys keep working in other apps.
@MainActor
final class HotkeyController {
    private let model: AppModel
    private let performer: ActionPerformer
    private var activationObserver: (any NSObjectProtocol)?

    init(model: AppModel, performer: ActionPerformer) {
        self.model = model
        self.performer = performer
    }

    func start() {
        bind(.openInTerminal, to: .defaultTerminal)
        bind(.openInEditor, to: .defaultEditor)
        bind(.copyPath, to: .copyPath)
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateAvailability() }
        }
        updateAvailability()
    }

    func updateAvailability() {
        let finderIsActive = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == FinderSelection.finderBundleIdentifier
        if !model.settings.shortcutsOnlyInFinder || finderIsActive {
            KeyboardShortcuts.Name.all.forEach { KeyboardShortcuts.enable($0) }
        } else {
            KeyboardShortcuts.Name.all.forEach { KeyboardShortcuts.disable($0) }
        }
    }

    private func bind(_ name: KeyboardShortcuts.Name, to action: ActionID) {
        KeyboardShortcuts.onKeyUp(for: name) { [weak self] in
            guard let self else { return }
            Task { await self.performer.perform(action) }
        }
    }
}
