# Exopen

[![CI](https://github.com/gicek/exopen/actions/workflows/ci.yml/badge.svg)](https://github.com/gicek/exopen/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/gicek/exopen)](https://github.com/gicek/exopen/releases/latest)
![macOS 14 or later](https://img.shields.io/badge/macOS-14%2B-blue)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

Open the current Finder folder, or the selected items, in your terminal or editor: from the Finder context
menu, the Finder toolbar, the menu bar, a global shortcut, or by dragging files. Exopen knows 50 terminals,
editors and agent apps, from Terminal, iTerm2 and Ghostty to VS Code, Cursor, Zed, the JetBrains IDEs,
ChatGPT and Claude, and adds any other app in a few clicks.

<p align="center">
  <img src="docs/screenshots/toolbar-menu.png" width="640"
       alt="The Exopen button in the Finder toolbar, with its menu: Open in Terminal, Open in Zed, Open in Typora and Copy Path">
</p>

## Download

**[Download Exopen](https://github.com/gicek/exopen/releases/latest/download/Exopen.dmg)** for macOS 14 or
later, on Apple silicon and Intel. It is signed and notarized, and keeps itself up to date. Release notes
and earlier versions are on the [releases page](https://github.com/gicek/exopen/releases).

1. Open the DMG and drag Exopen onto the Applications folder, which sits in the same panel Exopen shows
   while you drag files.
2. Open Exopen from Applications. A setup guide turns on the Finder extension (the context menu and the
   toolbar button come from it), lets you choose your terminal and editor, and shows how to add the
   toolbar button.

The menu bar and shortcuts need permission to control Finder, to read its selection; the menu bar offers
**Allow Access to Finder** until it is given. Exopen is in English, Simplified Chinese and Traditional
Chinese, following the system language.

## Features

| Finder context menu | Drag and drop |
| --- | --- |
| <img src="docs/screenshots/context-menu.png" width="420" alt="Exopen's items at the end of the Finder context menu: Open in Terminal, Open in Zed, Open in Typora and Copy Path"> | <img src="docs/screenshots/drag-and-drop.png" width="420" alt="While a file is dragged, Exopen's apps appear in a column beside the Finder window, ready to drop the file on"> |

- **Finder context menu and toolbar button**, with up to eight items of your choice and an optional Exopen
  submenu.
  The context menu covers the startup disk only: on external drives and other volumes, use the toolbar
  button, drag and drop or a shortcut. (Finder would otherwise replace those drives' sidebar icons with
  Exopen's.)
- **Drag and drop**: while you drag files, the items appear beside the Finder window; drop the files on one
  to open them there. Finger drags on a touch screen work too: their items appear beside Finder's front
  window while Finder is active, since macOS doesn't tell other apps where a touch began. No permission
  needed.
- **Menu bar menu** with the default apps and every installed app.
- **Global shortcuts** for the default terminal, the default editor and Copy Path, optionally only while
  Finder is active.
- **Commands**: run a command in a terminal at the selected folder, such as `nvim {paths}`, lazygit or a
  coding agent. Every path is shell-quoted.
- **Any app**: Settings › Apps lists installed terminals and editors that aren't built in, ready to add, and
  takes any other app, opened with documents, command-line arguments or a URL.
- **Copy Path**, plain or shell-escaped.
- **`exopen://` URLs** for Shortcuts, Raycast and scripts, such as `open "exopen://open?action=terminal"`.

## Supported apps

| | |
| --- | --- |
| Terminals | Terminal, iTerm2, Ghostty, Warp, WezTerm, kitty, Alacritty, Rio, Tabby, Kaku, Kero, cmux, Rex, Hyper |
| Run commands | Terminal, iTerm2, WezTerm, kitty, Alacritty, Rio |
| AI editors | Cursor, Devin (formerly Windsurf), Antigravity IDE, Kiro, Trae, Qoder, CodeBuddy |
| Editors | Visual Studio Code (and Insiders), VSCodium, Positron, Zed, Sublime Text, Xcode, Nova, BBEdit, CotEditor, TextMate, MacVim, Emacs, Typora, quiet.md, MiaoYan (Markdown files only), TextEdit (files only) |
| JetBrains | IntelliJ IDEA, PyCharm, WebStorm, GoLand, CLion, RustRover, PhpStorm, RubyMine, Rider, DataGrip, Android Studio |
| Agent apps | ChatGPT (Codex), Claude (Claude Code): the folder opens as a new project or session |

With two editions of one app installed (Zed and Zed Preview, IntelliJ IDEA and its EAP), each is listed
separately.

## URL scheme

```
exopen://open?action=<action>
```

| Action | Does |
| --- | --- |
| `terminal`, `editor` | Opens in the default terminal or editor |
| `app:<id>` | Opens in a specific app, such as `app:zed` (ids are in [`BuiltInCatalog.swift`](Packages/ExopenKit/Sources/ExopenCore/BuiltInCatalog.swift)) |
| `command:<id>` | Runs one of your commands |
| `copy-path` | Copies the paths of the selection |

Requests act on the Finder selection, or on the folder of the front Finder window.

## Security

- **No string building.** Paths reach the launched app as separate arguments, documents or Apple event
  parameters, never inside a shell command or AppleScript source. The one shell line Exopen writes, the
  `cd` before a command, quotes the path.
- **Authenticated requests.** Only Exopen's own Finder extension can send paths, with a token kept in the
  app group. Other apps and web pages can only act on the Finder selection.
- **Least privilege.** The Finder extension is sandboxed with nothing but the app group. The app is not
  sandboxed, because it starts other apps with arguments and talks to Finder, and uses the hardened
  runtime.
- **Signed updates.** An update installs only with a valid EdDSA signature and the same Developer ID team.
  The update check sends no system profile.

## Development

```
Exopen.app                     menu bar app: menus, shortcuts, drag and drop, settings, launching
├── ExopenFinderExtension      Finder Sync extension: context menu and toolbar button, sandboxed
Packages/ExopenKit
├── ExopenCore                 catalog, settings, templates, requests, launch planning (pure, tested)
└── ExopenPlatform             app lookup, launching, AppleScript, Finder (AppKit)
```

The extension launches nothing: it sends an `exopen://` request to the app, which resolves the action
through the catalog, plans the launch in `ExopenCore` and carries it out with `NSWorkspace` or a fixed
AppleScript.

Requirements: Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install
xcodegen`); the Xcode project is generated from `project.yml`. For a build with a working Finder
extension, copy `Config/Exopen.local.xcconfig.example` to `Config/Exopen.local.xcconfig` and set your team;
without it builds are ad-hoc signed, and the extension can't read the settings.

```sh
make run     # build and launch the Debug app
make fresh   # the same, as on first launch: settings, permissions and shortcuts reset
make reset   # before installing a release: clear what the Debug app left behind
make check   # tests, a warning-free build and the string catalog check, as in CI
make help    # everything else
```

### Adding an app

Every app is one `AppDescriptor` in
[`BuiltInCatalog.swift`](Packages/ExopenKit/Sources/ExopenCore/BuiltInCatalog.swift). Most need one line,
with editions of one product as extra bundle identifiers, preferred first:

```swift
.terminal("ghostty", "Ghostty", "com.mitchellh.ghostty"),
.editor("zed", "Zed", "dev.zed.Zed", "dev.zed.Zed-Preview"),
.editor("claude", "Claude", "com.anthropic.claudefordesktop", open: .url(template: "claude://code/new?folder={dir}")),
```

Templates take `{dir}` (the folder), `{path}` (the first item), `{paths}` (every item, one argument each),
and for terminals that run commands `{command}` and `{shell}`. `make test` checks every entry.

### Releasing

```sh
make bump VERSION=1.2.3   # version and build number, release notes templates in every language
make dist                 # notarized DMG and zip, signed appcast with the release notes, in build/dist
make publish              # the GitHub release, which every installed copy is then offered
```

Write the release notes in `docs/release-notes/<version>` and commit and push before `make dist`. It needs
a Developer ID certificate, a notarytool profile, the update signing key in the keychain and
[uv](https://docs.astral.sh/uv/); `Scripts/release.sh` says how to set each up. Keep a backup of the update
signing key: without it, installed copies can never be updated again.

## Contributing

Issues and pull requests are welcome. [AGENTS.md](AGENTS.md) holds the repository's rules, for people and
coding agents alike. A new catalog entry needs evidence for its bundle identifiers and arguments (its
Homebrew cask, source or Info.plist); link it in the pull request.

## License

MIT. Third-party code is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
