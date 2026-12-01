# Exopen

Open the current Finder folder, or the selected items, in your terminal or editor: from the Finder context
menu, the Finder toolbar, the menu bar or a global shortcut.

Exopen knows 50 terminals, editors and agent apps out of the box, from Terminal, iTerm2 and Ghostty to VS
Code, Cursor, Zed, the JetBrains IDEs, ChatGPT and Claude. It finds installed apps it doesn't know, and adding
one takes a single catalog entry or a few clicks in Settings.

<p align="center">
  <img src="docs/screenshots/toolbar-menu.png" width="640"
       alt="The Exopen button in the Finder toolbar, with its menu: Open in Terminal, Open in Zed, Open in Typora and Copy Path">
</p>

## Features

| Finder context menu | Drag and drop |
| --- | --- |
| <img src="docs/screenshots/context-menu.png" width="420" alt="Exopen's items at the end of the Finder context menu: Open in Terminal, Open in Zed, Open in Typora and Copy Path"> | <img src="docs/screenshots/drag-and-drop.png" width="420" alt="While a file is dragged, Exopen's apps appear in a column beside the Finder window, ready to drop the file on"> |

- **Finder context menu and toolbar button** through a Finder Sync extension.
- **Drag and drop**: while you drag files, the Finder menu's items appear in a column beside the Finder
  window you drag from (inside it when the screen ends first), or in the bottom-right corner for drags from
  the Desktop or other apps; drop the files on one to open them there. No permission needed.
- **Menu bar menu** with the default apps and every installed app.
- **Global shortcuts** for the default terminal, the default editor and Copy Path, optionally only while
  Finder is active.
- **Commands**: run a command in a terminal at the selected folder, for Neovim, Helix, lazygit or a coding
  agent. `nvim {paths}` opens the selected files; every path is shell-quoted.
- **Custom apps**: add any app, opened with documents (like `open -a`), a command-line template such as
  `--working-directory {dir}`, or a URL such as `myapp://open?path={dir}`.
- **Discovery**: Settings › Apps lists installed apps that look like terminals or editors but aren't in the
  catalog, ready to add with one click.
- **Editions**: with both Zed and Zed Preview (or IntelliJ IDEA and its EAP, or Trae and Trae CN) installed,
  each is listed separately; with one, it simply appears under the product name.
- **Copy Path**, plain or shell-escaped.
- **`exopen://` URLs** for Shortcuts, Raycast and scripts, such as `open "exopen://open?action=terminal"`.
- **Updates** through [Sparkle](https://sparkle-project.org): a daily check, which can be turned off in
  Settings › General. An update a check finds waits in the menu bar menu instead of interrupting you.

## Install

Requires macOS 14 or later. Exopen is in English, Simplified Chinese and Traditional Chinese, following the
system language.

Download `Exopen-<version>.dmg` from [Releases](https://github.com/gicek/exopen/releases), open it and
drag Exopen onto the Applications folder, which sits in the same panel Exopen shows while you drag files.
Open Exopen from Applications; a setup guide walks through the rest:

1. **Exopen in Finder**: turn on the Finder extension. The context menu and the toolbar button both come
   from it, so the guide doesn't go on without it.
2. **Choose your apps**: the default terminal and editor.
3. **Add the toolbar button**: an animation shows the one step macOS leaves to you: right-click the Finder
   toolbar, choose **Customize Toolbar…** and drag Exopen into it.

The guide opens again from **Settings › General**, and from **Finish Setup** in the menu bar while the
extension is off. The menu bar and shortcuts ask Finder for its selection, so they need permission to
control Finder; until it is given, the menu bar offers **Allow Access to Finder** instead of its actions.
Running a command in Terminal or iTerm2 asks for permission to control that app.

## URL scheme

```
exopen://open?action=<action>
```

| Action | Does |
| --- | --- |
| `terminal`, `editor` | Opens in the default terminal or editor |
| `app:<id>` | Opens in a specific app, such as `app:zed` or `app:ghostty` (ids are in `BuiltInCatalog.swift`) |
| `command:<id>` | Runs one of your commands |
| `copy-path` | Copies the paths of the selection |

Requests act on the Finder selection, or on the folder of the front Finder window. Only Exopen's own Finder
extension can pass explicit paths (see [Security](#security)).

## Supported apps

| | |
| --- | --- |
| Terminals | Terminal, iTerm2, Ghostty, Warp, WezTerm, kitty, Alacritty, Rio, Tabby, Kaku, Kero, cmux, Hyper (discontinued) |
| Run commands | Terminal, iTerm2, WezTerm, kitty, Alacritty, Rio |
| AI editors | Cursor, Devin (formerly Windsurf), Antigravity IDE, Kiro, Trae, Qoder, CodeBuddy |
| Editors | Visual Studio Code (and Insiders), VSCodium, Positron, Zed, Sublime Text, Xcode, Nova, BBEdit, CotEditor, TextMate, MacVim, Emacs, Typora, quiet.md, MiaoYan (Markdown files only), TextEdit (files only) |
| JetBrains | IntelliJ IDEA, PyCharm, WebStorm, GoLand, CLion, RustRover, PhpStorm, RubyMine, Rider, DataGrip, Android Studio |
| Agent apps | ChatGPT (Codex), Claude (Claude Code): the folder opens as a new project or session |

Bundle identifiers and launch arguments were checked against each app's Homebrew cask, source or
Info.plist in December 2026. Anything else can be added in **Settings › Apps**, from the discovered apps or
by hand.

### Adding an app to the catalog

Every app is an `AppDescriptor` in
[`BuiltInCatalog.swift`](Packages/ExopenKit/Sources/ExopenCore/BuiltInCatalog.swift). Most need one line,
because they accept folders as documents:

```swift
.terminal("ghostty", "Ghostty", "com.mitchellh.ghostty"),
.editor("zed", "Zed", "dev.zed.Zed", "dev.zed.Zed-Preview"),
```

Editions of one product go in the same entry, preferred first; Exopen splits them only when several are
installed:

```swift
.editor("trae", "Trae", "com.trae.app", "cn.trae.app"),
```

An app that takes a project through its URL scheme gets a URL template (values are percent-encoded):

```swift
.editor("claude", "Claude", "com.anthropic.claudefordesktop", open: .url(template: "claude://code/new?folder={dir}")),
```

An app that needs command-line arguments gets an argument template, and a terminal that can run commands
gets a second one:

```swift
.terminal(
    "wezterm", "WezTerm", "com.github.wez.wezterm",
    open: .arguments(template: ["start", "--cwd", "{dir}"], newInstance: true),
    runCommand: .arguments(template: weztermRunCommand, newInstance: true)
),
```

| Placeholder | Becomes |
| --- | --- |
| `{dir}` | The selected folder, or the folder of the selected file |
| `{path}` | The first selected item |
| `{paths}` | Every selected item, one argument each (must be a whole argument) |
| `{command}` | The command line of a command (run-command templates only) |
| `{shell}` | The user's login shell |

URL templates take `{dir}` and `{path}` only. Then run `make test`: `CatalogTests` checks every entry
(unique id, bundle identifiers owned by one entry, valid templates, targets passed, URLs that survive
awkward paths). Nothing else changes; menus, settings and the launcher work from the catalog.

## Architecture

```
Exopen.app (menu bar agent, not sandboxed)
├── Contents/PlugIns/ExopenFinderExtension.appex   Finder Sync extension, sandboxed
Packages/ExopenKit
├── ExopenCore       catalog, settings, templates, requests, launch planning (pure, unit-tested)
└── ExopenPlatform   app lookup, launching, AppleScript, Finder selection, icons (AppKit)
```

Every entry point ends in the main app:

1. The Finder extension and URLs send an `exopen://` request. The menu bar and shortcuts
   call the app directly.
2. `Catalog.resolve` turns the action into an app or a command, following the defaults.
3. `Targets` decides what each kind receives: terminals get one directory, editors every item.
4. `LaunchPlanner` builds a `LaunchPlan` from the app's recipe. This step is pure and fully tested.
5. `Launcher` carries the plan out with `NSWorkspace` (documents, arguments or a URL) or a fixed
   AppleScript (commands in Terminal and iTerm2).

The catalog is the knowledge of what an app is and how to open it; the system supplies only what is
installed (`InstalledApps`, `InstalledEditions`). Discovery (`AppClassifier`) reads installed apps' declared
document types and category to suggest candidates; it can't tell how an app wants a folder, so it only
suggests and the user confirms.

The extension doesn't launch anything: a sandboxed extension can't start apps with arguments or read Finder
through Apple events, so it hands the work to the main app. Settings are one JSON value in the app group's
defaults, written only by the main app and read by the extension.

## Security

- **No string building.** Paths stay separate arguments from the menu to the launched process:
  `NSWorkspace` arguments, never a shell command or AppleScript source. AppleScripts are fixed source that
  receive values as Apple event parameters. The one shell line Exopen writes, the `cd` before a command in
  Terminal or iTerm2, quotes the path with `ShellQuoting.quote`; the command itself is yours.
- **Authenticated requests.** A request that carries paths must include a random token kept in the app
  group, which only Exopen's own signed processes can read. Web pages and other apps can only send
  requests without paths, which act on what you have selected in Finder.
- **Least privilege.** The extension is sandboxed with nothing but the app group. The main app is not
  sandboxed (it starts other apps with arguments and talks to Finder) and uses the hardened runtime.
- **Signed updates.** Sparkle installs an update only if its EdDSA signature matches the public key built
  into Exopen and the new app is signed by the same Developer ID team. The update check is a plain request
  for the appcast; Sparkle's system profiling is off.

## Build

Requirements: Xcode 26 or later (Swift 6), [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`). `Exopen.xcodeproj` and the targets' `Info.plist` and entitlements are generated
from `project.yml` and not committed.

```sh
make run     # build and launch the Debug app
make fresh   # the same, as on first launch: permissions, extension, shortcuts and settings reset
make reset   # before installing a release: clear everything the dev build left (settings, permissions,
             # shortcuts, login item, Finder extension and app registrations); nothing is deleted
make test    # ExopenKit unit tests and the app tests
make check   # tests, app build and string catalog check, as in CI
make logs    # stream the app's and the extension's logs
make open    # generate the project and open it in Xcode
make marks   # regenerate the logo, menu bar and toolbar images and the app icons
make dmg-art # render the DMG background (the drop panel) and volume icon into design/dmg
make help    # everything else
```

Builds are ad-hoc signed unless `Config/Exopen.local.xcconfig` sets a team (copy
`Exopen.local.xcconfig.example`). An ad-hoc build has no app group, so the Finder extension can't read the
settings; the app shows a warning. Use a team for real use.

## Release

```sh
make bump VERSION=1.2.3   # set the version, raise the build number, create release notes templates
                          # write the release notes in every language, then commit and push
make dist                 # notarized DMG, the zip Sparkle updates from, and the signed appcast, in build/dist
make publish              # upload build/dist as the GitHub release v<version>
```

`make bump` without `VERSION` raises only the build number. `make release` builds a signed but not
notarized app and zip in `build/release`, for testing.

Both builds need a Developer ID Application certificate for the team in `Config/Exopen.local.xcconfig`
and the EdDSA key that signs updates in the keychain (see below); `dist` also needs a notarytool keychain
profile (see the comments in `Scripts/release.sh`) and [uv](https://docs.astral.sh/uv/), which runs a
pinned [dmgbuild](https://github.com/dmgbuild/dmgbuild) to lay out the DMG from `Scripts/dmg_settings.py`.
The script checks the signature, hardened runtime, timestamp and app group of every nested bundle,
Sparkle's helpers included, before packaging. One notarization covers both files: the DMG is submitted,
and its ticket is stapled to the DMG and to a copy of the app before that is zipped.

### Updates

Exopen checks
`https://github.com/gicek/exopen/releases/latest/download/appcast.xml`, the appcast attached to the latest
GitHub release. `make dist` writes it for the new version alone, signed with the EdDSA private key in the
keychain (account `ed25519`, or `SPARKLE_KEY_ACCOUNT`), whose public half is `SPARKLE_PUBLIC_ED_KEY` in
`Config/Exopen.xcconfig`. `make publish` refuses a build that isn't notarized, isn't HEAD on `origin/main`,
or doesn't have a higher build number than the published one, then creates the release with the zip, the
appcast and `SHA256SUMS`; from then on every copy of Exopen offers the update.

Keep a backup of the private key (`generate_keys -x <file>`, from Sparkle's `bin`): without it, existing
copies can never be updated again.

### Release notes

Release notes are written in every language the app supports, one folder per version:
`docs/release-notes/<version>/en.md` and `<lang>.md` for each language in `Scripts/languages.py`
(`zh-Hans`, `zh-Hant`). The appcast embeds all of them, and the update window shows the notes in the
app's language, or in English for other languages; the GitHub release shows the English notes. `make
publish` refuses notes that are missing, empty or still the template, and `make dist` warns.

## Contributing

Issues and pull requests are welcome. [AGENTS.md](AGENTS.md) holds the repository's rules, for people and
coding agents alike: architecture, security, localization and what "done" means (`make check` passes).
Adding an app to the catalog needs evidence for its bundle identifiers and arguments (its Homebrew cask,
source or Info.plist); link it in the pull request.

## License

MIT. Third-party code is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
