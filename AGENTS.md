# Repository Rules

Rules for everyone changing this repository, human or agent. What the app does and how it fits together
is in [README.md](README.md); this file holds the rules that keep it that way.

## Project

| Item | Value |
|---|---|
| Product | Exopen, a macOS menu bar app that opens Finder folders and files in terminals and editors |
| Targets | `Exopen` (app, `Exopen/`), `ExopenFinderExtension` (`FinderExtension/`) |
| Library | `Packages/ExopenKit`: `ExopenCore` (pure logic) and `ExopenPlatform` (AppKit); tests in `Packages/ExopenKit/Tests/ExopenCoreTests` |
| App tests | `Tests/ExopenTests` (hosted in the app, run by `make test`) |
| Platform | macOS 14+, Swift 6 language mode with complete strict concurrency, Xcode 26+ |
| Languages | `en` (source), `zh-Hans`, `zh-Hant` |
| Dependencies | KeyboardShortcuts and Sparkle (pinned in `project.yml`). Nothing else |
| Distribution | Developer ID-signed, notarized DMG and zip on GitHub Releases (`make dist`, `make publish`); updates through Sparkle |
| License | MIT |

## Names and Identifiers

- Bundle IDs: `com.gicek.exopen`, `com.gicek.exopen.FinderExtension`. Logger subsystem `com.gicek.exopen`.
  URL scheme `exopen`.
- The app group is `$(EXOPEN_APP_GROUP)` (`Config/Exopen.xcconfig`): team-prefixed, used in entitlements and
  in the `ExopenAppGroup` Info.plist key that code reads through `AppGroup.identifier(in:)`. Never hardcode
  it.
- Stored formats are public contracts: `ActionID.rawValue` (`terminal`, `editor`, `copy-path`, `app:<id>`,
  `command:<id>`), built-in `AppDescriptor.id`s and edition ids `<id>@<bundle id>`, the `settings.v1`
  defaults key and the `exopen://open` query. Renaming any of them breaks saved settings, shortcuts or
  users' scripts; add, don't rename.
- `SUFeedURL` and `SPARKLE_PUBLIC_ED_KEY` are compiled into every release. Changing either strands the
  copies already installed: they never see another update.

## Build

- Use the `Makefile` (`make help`). Output goes to `build/`, never committed.
- `project.yml` is the source of the Xcode project, Info.plists and entitlements. Change it and run
  `make project`; never edit `Exopen.xcodeproj`, the generated `Info.plist` or `.entitlements` files by
  hand. All of them are generated and not committed.
- Signing comes from `Config/Exopen.local.xcconfig` (not committed; template `.example`). Without it, builds
  are ad-hoc signed with no app group, and the Finder extension can't read settings.

## Architecture Rules

- **Adding an app is data, not code.** A new terminal or editor is one `AppDescriptor` in
  `BuiltInCatalog.swift`. If an app seems to need code (a switch on its id, a special case in the launcher),
  extend `LaunchRecipe` or the templates generically instead, with tests. Code never checks an app id.
- **Catalog entries need evidence.** Bundle identifiers and launch arguments come from the app's Homebrew
  cask, source or Info.plist, never from memory. Editions of one product (preview, EAP, open-source,
  regional) are extra bundle identifiers of one entry, preferred first; a bundle identifier belongs to one
  entry only. Built-in ids are never renamed, even when the product is (`windsurf` is named Devin).
- **Editions and discovery are derived.** `Catalog` expands editions (`<id>@<bundle id>`) from
  `InstalledEditions`, and `app(id:)` resolves edition ids even without that information. Discovery only
  suggests: a discovered app becomes a custom app after the user confirms it.
- **Layering.** `ExopenCore` imports only Foundation (and `os`): no AppKit, no side effects beyond
  `SettingsStore`. Decisions (resolution, targets, templates, launch plans) live there as pure, tested
  functions. `ExopenPlatform` only carries out `LaunchPlan`s and talks to the system. The targets are thin.
- **One way in.** The Finder extension never launches apps; it sends an `exopen://`
  request to the main app (`ExopenRequest`). The menu bar and shortcuts call `ActionPerformer` directly.
  Keep a single path from `ActionID` to launch.
- **Single writer.** Only the main app writes settings (`AppModel.settings`, saved on every change). The
  extension only reads. Settings decode field by field with defaults (`ExopenSettings.init(from:)`); a
  new field needs a default there.
- **Concurrency.** UI, `AppModel`, `Launcher` and `AppleScriptRunner` are `@MainActor`. `FIFinderSync` isn't
  isolated, so `FinderSync` forwards plain values to the `@MainActor` `FinderMenuController`.
- **Extension health.** Finder doesn't restart a Finder Sync extension whose process was killed (force
  quitting Exopen's process group does that): it stays "on" but leaves Finder's menus and toolbar.
  `SetupStatus` treats "on but no process" as broken, repairs it (off and on again, as System Settings
  would) on launch and when a watched extension process exits, at most twice in ten minutes, and offers
  Repair in Settings and the menu bar. Keep that path when changing setup code.
- **Sidebar icons.** Finder offers the context menu only on volumes whose root the extension registers,
  and draws the containing app's icon in the sidebar for every registered folder, unless the app's
  Info.plist names a symbol (`CFBundleIcons` > `CFBundlePrimaryIcon` > `CFBundleSymbolName`), which it
  draws instead. So the extension registers every mounted volume and the app names `externaldrive`.
  Remove neither without the other: without the symbol, external drives show Exopen's icon in the sidebar.
- **Drag detection** (`FileDragDetector`): a global mouse monitor only wakes the check; a change of the drag
  pasteboard holding file URLs decides. Mouse monitors need no permission, keyboard monitors would: don't
  add one. A finger drag on a touch screen sends no mouse events, so a timer also watches the drag
  pasteboard (a change with no button down) and the window list's dragging-level window marks how long it
  lasts. Touches reach only an app's own gesture recognizers, never event monitors or
  `pressedMouseButtons` (TN3212), so where a finger drag began is unknown without a permission: the panel
  goes beside Finder's front window while Finder is active, which misplaces drags from the Desktop or a
  back window. Don't add a permission (an event tap) to fix that. The drop panel never activates, so the drag's source app stays frontmost. Finder's
  window frame comes from the window list (`FinderWindows`), which needs no permission; never ask Finder
  through Apple events for it.
- **Menus are rebuilt when opened** from settings and the installed-apps snapshot; don't cache menu state
  elsewhere. Finder keeps only a menu item's title, tag and action, so actions are looked up by tag.
- Log with `Logger` (subsystem `com.gicek.exopen`), never `print`. Never log paths or commands as public;
  `.public` is for app names, action ids and counts.

## Design Assets

- `Scripts/make_marks.py` is the single source of the mark: the cursor outline (traced from the original
  drawing), the menu bar and toolbar template images in the asset catalogs, the Icon Composer app icons
  (`AppIcon.icon`), and `design/logo/*.svg`. Change the script and run
  `make marks`; never edit the generated SVGs or `icon.json` by hand.
- The small template images have their own stroke weights (optical sizing); scaling the master down is not
  a substitute.
- The setup guide's illustrations (`Onboarding*` image sets) are crops of real Finder screenshots at @2x.
  Crops never include the Finder sidebar or anything else personal: take them right of the sidebar, and
  never commit the full screenshots. The toolbar animation's coordinates (`ToolbarAnimation`) are in the
  crops' pixels; a retaken crop must keep the toolbar at y = 35 px.
- README screenshots live in `docs/screenshots`, named for what they show (`context-menu.png`), in English
  and with metadata stripped. Like the guide's crops, they show nothing personal: no user name, home
  folder or private file names.
- The DMG background (`design/dmg`) is the drop panel drawn around the Applications icon, rendered from
  `DMGBackground` with the panel's own measurements (`DropPanelStyle`) by `make dmg-art`, which also
  draws the volume icon (`DMGVolumeIcon`: the system's removable disk with the app icon on it). Never
  edit those files by hand. After changing the panel's look, run it again. `DMGBackground.Layout` and
  `Scripts/dmg_settings.py` share the window size and icon positions.
- `make onboarding` renders every guide page and animation frames to `build/onboarding` (Debug builds
  only); check them there after changing the guide.

## Security

- Paths are never put into a shell string or AppleScript source. They travel as separate `NSWorkspace`
  arguments, documents or Apple event parameters. The only shell text Exopen composes is the `cd` before a
  command in a scripted terminal, quoted with `ShellQuoting.quote`. New code follows the same rule.
- AppleScripts are fixed source in `ExopenPlatform` and take values only as handler parameters.
- `exopen://` requests with paths must pass `ExopenRequest.authorization(expectedToken:)`. Requests from
  outside Exopen may only act on the Finder selection.
- The extension's sandbox grants only the app group. The main app is not sandboxed (arguments and Apple
  events need that) and keeps the hardened runtime. Adding an entitlement needs a stated reason in
  `project.yml`.
- Never commit certificates, notary credentials or `Config/*.local.xcconfig`.

## Tests and Done

- Logic belongs in `ExopenCore` with Swift Testing tests (`make test`). Tests never touch the real
  defaults domain, launch apps or talk to Finder; use `FakeLocator`, `FakeInspector` and a throwaway
  `UserDefaults` suite.
- A catalog change must pass `CatalogTests` unchanged. Don't loosen a catalog test to admit an entry.
- Labels never end in "…" (menu items and buttons alike), except where they quote a macOS label that has
  one, such as Finder's "Customize Toolbar…".
- User-visible strings are English literals in code, with `zh-Hans` and `zh-Hant` translations in the
  target's `Localizable.xcstrings` in the same change (app: `Exopen/Resources`, extension:
  `FinderExtension`). Strings shared by both live in `Shared/` and need an entry in both catalogs. App and
  product names use "Don't translate". `zh-Hant` follows macOS's Traditional Chinese terms (Finder,
  檔案夾, 設定, 工具列).
- String catalogs stay in Xcode's own JSON format, which `make check` verifies; after editing one with a
  script, run `Scripts/check_strings.py --fix`.
- The languages besides English are listed once, in `Scripts/languages.py`; the string check, the
  release notes and `make bump` read them from there.
- Release notes (`docs/release-notes/<version>`) are written in English and translated into every
  language, with the app's own terms for its settings and menus (`设置 > 通用`, `設定 > 一般`).
- Done means `make check` passes: tests, a warning-free build, and `Scripts/check_strings.py`.
- Changes to the extension or launching also need a manual run (`make run`, then the Finder menu, the
  toolbar button and a shortcut), since none of that is covered by unit tests.
- The Finder toolbar integration is the extension's toolbar button only. Apps dragged into the Finder
  toolbar were tried and dropped: Finder draws them as plain app icons, never like its own buttons.

## Documents

- `README.md` describes the current behavior, supported apps, architecture and build. A change to
  behavior, the catalog, the URL scheme, dependencies or commands updates it in the same change.
- Third-party code is listed in `THIRD_PARTY_NOTICES.md`; a dependency change updates it.

## Commits

- Commit only when asked. One change per commit, as `<type>(<scope>): <summary>` in the imperative.
- When requirements are unclear, present the options instead of guessing.
