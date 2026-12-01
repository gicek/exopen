import AppKit
import ExopenCore
import ExopenPlatform
import SwiftUI

/// The setup guide window. Opens by itself until the guide is finished or closed once; afterwards from the
/// menu bar ("Finish Setup", while setup is incomplete) and from General settings.
@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let model: AppModel
    var openSettings: () -> Void = {}

    init(model: AppModel) {
        self.model = model
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: OnboardingView.size.height),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.title = String(localized: "Welcome to Exopen")
        super.init(window: window)
        window.delegate = self
        let host = NSHostingController(rootView: OnboardingView(
            finish: { [weak self] in self?.finish() },
            openSettings: { [weak self] in
                self?.finish()
                self?.openSettings()
            }
        ).environment(model))
        // The window has the guide's fixed size (set in show()); left to itself, the hosting controller
        // would add the title bar's height on top of it.
        host.sizingOptions = []
        window.contentViewController = host
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show() {
        if window?.isVisible != true { window?.center(contentSize: OnboardingView.size) }
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        model.settings.completedOnboarding = true
        window?.close()
    }

    /// Closing the guide counts as done: it doesn't come back by itself. What is still missing stays
    /// visible in the menu bar and in General settings.
    func windowWillClose(_ notification: Notification) {
        model.settings.completedOnboarding = true
    }
}

struct OnboardingView: View {
    enum Step: Int, CaseIterable {
        case welcome, finder, apps, toolbarButton, ready
    }

    static let size = CGSize(width: 620, height: 540)

    @Environment(AppModel.self) private var model
    @State private var step: Step
    let finish: () -> Void
    let openSettings: () -> Void

    init(initialStep: Step = .welcome, finish: @escaping () -> Void, openSettings: @escaping () -> Void) {
        _step = State(initialValue: initialStep)
        self.finish = finish
        self.openSettings = openSettings
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: WelcomeStep()
                case .finder: FinderStep()
                case .apps: AppsStep()
                case .toolbarButton: ToolbarButtonStep()
                case .ready: ReadyStep()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 48)
            .padding(.top, 36)

            Divider()
            HStack {
                StepDots(current: step)
                Spacer()
                if step != .welcome {
                    Button(String(localized: "Back")) { move(-1) }
                        .keyboardShortcut(.cancelAction)
                }
                if step == .ready {
                    Button(String(localized: "Open Settings"), action: openSettings)
                    Button(String(localized: "Done"), action: finish)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(step == .welcome ? String(localized: "Get Started") : String(localized: "Continue")) { move(1) }
                        .keyboardShortcut(.defaultAction)
                        // Everything Exopen does in Finder goes through the extension.
                        .disabled(step == .finder && !model.setup.extensionEnabled)
                }
            }
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        // The title bar is transparent and the content runs under it (fullSizeContentView): the window is
        // the guide's size, not that plus a title bar.
        .ignoresSafeArea()
        .task { await model.setup.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.setup.refresh() }
        }
    }

    private func move(_ offset: Int) {
        guard let next = Step(rawValue: step.rawValue + offset) else { return }
        withAnimation(.easeInOut(duration: 0.2)) { step = next }
    }
}

private struct StepDots: View {
    let current: OnboardingView.Step

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingView.Step.allCases, id: \.self) { step in
                Circle()
                    .fill(step == current ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Step \(current.rawValue + 1) of \(OnboardingView.Step.allCases.count)"))
    }
}

/// Title, explanation and content of one step.
private struct StepLayout<Content: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.tint)
                .frame(height: 48)
            Text(title).font(.title.weight(.semibold))
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            content()
                .padding(.top, 10)
        }
    }
}

// MARK: - Steps

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 14) {
            // Read from the bundle: NSApp.applicationIconImage can come from a stale system icon cache.
            Image(nsImage: Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
            Text("Welcome to Exopen").font(.largeTitle.weight(.semibold))
            Text("Open the folder you’re looking at in Finder in your terminal or editor, in one click.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        // Centered in the page, which the other steps fill from the top.
        .frame(maxHeight: .infinity)
        .padding(.bottom, 36)
    }
}

/// Where Exopen shows up in Finder, and the extension that puts it there: on before going on.
private struct FinderStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Exopen in Finder").font(.title.weight(.semibold))
                Text("Two places to open what you’re looking at.")
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 24) {
                FeatureCard(
                    image: .welcomeContextMenu,
                    title: String(localized: "Right-click in Finder"),
                    detail: String(localized: "On any folder or file, or on the window’s background.")
                )
                FeatureCard(
                    image: .welcomeToolbarMenu,
                    title: String(localized: "Finder toolbar button"),
                    detail: String(localized: "One click for the folder you have open.")
                )
            }
            ExtensionSwitch()
        }
    }
}

/// The Finder extension as one switch, with why it's needed.
private struct ExtensionSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Finder extension").font(.headline)
                Text("Both need it: only an extension can add items to Finder’s menu and toolbar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if model.setup.isEnablingExtension {
                ProgressView().controlSize(.small)
            } else {
                Toggle(String(localized: "Finder extension"), isOn: Binding {
                    model.setup.extensionEnabled
                } set: { isOn in
                    Task { isOn ? await model.setup.enableExtension() : await model.setup.disableExtension() }
                })
                .toggleStyle(.switch)
                .labelsHidden()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: FeatureCard.stageSize.width * 2 + 24)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.black.opacity(0.08)))
    }
}

/// An illustration from a real Finder screenshot on a white stage, with a title and a line of text.
private struct FeatureCard: View {
    let image: ImageResource
    let title: String
    let detail: String

    /// The illustrations are 480 × 300 px @2x, shown 1:1.
    static let stageSize = CGSize(width: 240, height: 150)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(image)
                .frame(width: Self.stageSize.width, height: Self.stageSize.height)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.black.opacity(0.08)))
                .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
        .frame(width: Self.stageSize.width)
    }
}

private struct AppsStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        StepLayout(
            symbol: "square.grid.2x2",
            title: String(localized: "Choose your apps"),
            message: String(localized: "Exopen lists the terminals and editors installed on this Mac. These are the ones “Open in Terminal” and “Open in Editor” use.")
        ) {
            VStack(spacing: 14) {
                Form {
                    DefaultAppPicker(title: String(localized: "Terminal"), kind: .terminal, selection: $model.settings.defaultTerminalID)
                    DefaultAppPicker(title: String(localized: "Editor"), kind: .editor, selection: $model.settings.defaultEditorID)
                }
                .formStyle(.grouped)
                .scrollDisabled(true)
                .frame(height: 130)
                Text("More apps, and commands such as Neovim or lazygit, can be added later in Settings › Apps.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

private struct ToolbarButtonStep: View {
    @Environment(AppModel.self) private var model
    @State private var phase = ToolbarAnimation.Phase.rightClick

    var body: some View {
        VStack(spacing: 12) {
            Text("Add the toolbar button").font(.title.weight(.semibold))
            Text("A one-time step in Finder: macOS doesn’t let apps add toolbar buttons themselves.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ToolbarAnimation(phase: $phase)
                .frame(maxWidth: 440)
                .padding(.top, 4)
            HStack(alignment: .top, spacing: 14) {
                Instruction(number: 1, text: String(localized: "Right-click an empty part of the Finder toolbar"), isActive: phase == .rightClick)
                Instruction(number: 2, text: String(localized: "Choose “Customize Toolbar…”"), isActive: phase == .chooseCustomize)
                Instruction(number: 3, text: String(localized: "Drag Exopen into the toolbar"), isActive: phase == .drag)
            }
            .frame(maxWidth: 500)
            Button(String(localized: "Open a Finder Window")) {
                NSWorkspace.shared.activateFileViewerSelecting([URL.homeDirectory])
            }
            .padding(.top, 4)
            if !model.setup.extensionEnabled {
                Text("Exopen is listed in Customize Toolbar only while the Finder extension is on.")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
    }
}

private struct Instruction: View {
    let number: Int
    let text: String
    let isActive: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: "\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(isActive ? .white : .secondary)
                .frame(width: 18, height: 18)
                .background(Circle().fill(isActive ? Color.accentColor : Color.secondary.opacity(0.18)))
            Text(text)
                .font(.callout)
                .foregroundStyle(isActive ? .primary : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.2), value: isActive)
    }
}

private struct ReadyStep: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = LoginItem.status == .enabled

    var body: some View {
        @Bindable var model = model
        StepLayout(
            symbol: model.setup.isComplete ? "checkmark.circle" : "exclamationmark.circle",
            title: model.setup.isComplete ? String(localized: "You’re all set") : String(localized: "Almost done"),
            message: model.setup.isComplete
                ? String(localized: "Try it: right-click a folder in Finder and choose “Open in \(defaultTerminalName)”.")
                : String(localized: "Some steps were skipped. Exopen works partly until they are done; “Finish Setup…” in the menu bar brings you back here.")
        ) {
            VStack(spacing: 10) {
                Form {
                    Toggle(String(localized: "Launch at login"), isOn: Binding {
                        launchAtLogin
                    } set: { enabled in
                        try? LoginItem.setEnabled(enabled)
                        launchAtLogin = LoginItem.status == .enabled || LoginItem.status == .requiresApproval
                    })
                    Toggle(String(localized: "Show in menu bar"), isOn: $model.settings.showsMenuBarIcon)
                }
                .formStyle(.grouped)
                .scrollDisabled(true)
                .frame(height: 130)
                Text("Shortcuts and the menu bar need Exopen running, so launching at login is recommended.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var defaultTerminalName: String {
        model.settings.defaultTerminalID.flatMap(model.catalog.app(id:))?.name ?? "Terminal"
    }
}

struct StatusBadge: View {
    let text: String
    let isDone: Bool

    var body: some View {
        Label(text, systemImage: isDone ? "checkmark.circle.fill" : "xmark.circle.fill")
            .foregroundStyle(isDone ? .green : .red)
            .font(.body.weight(.medium))
    }
}
