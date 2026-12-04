import Foundation

/// The terminals and editors Exopen knows out of the box.
///
/// To support a new app, add one entry to ``terminals`` or ``editors``; `CatalogTests` checks every entry
/// (unique id, bundle identifiers, valid templates). Most apps need only an id, a name and a bundle
/// identifier, because they accept folders as documents. List editions of one product (stable, preview,
/// open-source build, regional build) as extra bundle identifiers of one entry, preferred first: Exopen
/// lists them separately only when more than one is installed.
///
/// Order is the order of the pickers in Settings. Apps that aren't installed are hidden automatically,
/// so discontinued apps can stay for the people who still have them.
///
/// Every bundle identifier and launch argument here was checked against the app's Homebrew cask, its
/// source or its Info.plist (last reviewed December 2026). Ids are stored in settings and URLs: never
/// rename one, even when the product is renamed.
public enum BuiltInCatalog {
    public static let all: [AppDescriptor] = terminals + editors

    public static let terminals: [AppDescriptor] = [
        .terminal("terminal", "Terminal", "com.apple.Terminal", runCommand: .script(.terminal)),
        .terminal("iterm", "iTerm2", "com.googlecode.iterm2", runCommand: .script(.iTerm)),
        .terminal("ghostty", "Ghostty", "com.mitchellh.ghostty"),
        .terminal("warp", "Warp", "dev.warp.Warp-Stable", "dev.warp.Warp-Preview", "dev.warp.WarpOss"),
        // No folder document type: started with arguments, as a new process each time.
        .terminal(
            "wezterm", "WezTerm", "com.github.wez.wezterm",
            open: .arguments(template: ["start", "--cwd", "{dir}"], newInstance: true),
            runCommand: .arguments(template: weztermRunCommand, newInstance: true)
        ),
        // --single-instance hands the new window to the kitty that is already running.
        .terminal(
            "kitty", "kitty", "net.kovidgoyal.kitty",
            open: .arguments(template: kittyOpen, newInstance: true),
            runCommand: .arguments(template: kittyRunCommand, newInstance: true)
        ),
        .terminal(
            "alacritty", "Alacritty", "org.alacritty", "io.alacritty",
            open: .arguments(template: ["--working-directory", "{dir}"], newInstance: true),
            runCommand: .arguments(template: alacrittyRunCommand, newInstance: true)
        ),
        .terminal(
            "rio", "Rio", "com.raphaelamorim.rio",
            open: .arguments(template: ["-w", "{dir}"], newInstance: true),
            runCommand: .arguments(template: rioRunCommand, newInstance: true)
        ),
        // Single instance: the new process forwards `open DIR` to the running Tabby.
        .terminal("tabby", "Tabby", "org.tabby", open: .arguments(template: ["open", "{dir}"], newInstance: true)),
        // Opens folders in a new tab of the existing window.
        .terminal("kaku", "Kaku", "fun.tw93.kaku"),
        // Declares no document types but opens a folder handed to it (checked with open -a, December 2026).
        .terminal("kero", "Kero", "sh.kero"),
        .terminal("cmux", "cmux", "com.cmuxterm.app"),
        // Opens each folder in a new tab (its Info.plist accepts public.item; its scripting dictionary's open).
        .terminal("rex", "Rex", "com.superlogical.rex"),
        // Discontinued (archived November 2026); kept for existing installs.
        .terminal("hyper", "Hyper", "co.zeit.hyper"),
    ]

    public static let editors: [AppDescriptor] = [
        // VS Code and the editors built on it accept folders as documents.
        .editor("vscode", "Visual Studio Code", "com.microsoft.VSCode"),
        .editor("vscode-insiders", "Visual Studio Code - Insiders", "com.microsoft.VSCodeInsiders"),
        .editor("cursor", "Cursor", "com.todesktop.230313mzl4w4u92"),
        // Formerly Windsurf; the id keeps the old name.
        .editor("windsurf", "Devin", "com.exafunction.windsurf", "com.exafunction.windsurfNext"),
        .editor("antigravity", "Antigravity IDE", "com.google.antigravity-ide"),
        .editor("kiro", "Kiro", "dev.kiro.desktop"),
        .editor("trae", "Trae", "com.trae.app", "cn.trae.app"),
        .editor("qoder", "Qoder", "com.qoder.app"),
        .editor("codebuddy", "CodeBuddy", "com.tencent.codebuddy", "com.tencent.codebuddycn"),
        .editor("vscodium", "VSCodium", "com.vscodium", "com.vscodium.VSCodiumInsiders", "com.visualstudio.code.oss"),
        .editor("positron", "Positron", "co.posit.positron", "com.rstudio.positron"),
        .editor("zed", "Zed", "dev.zed.Zed", "dev.zed.Zed-Preview"),
        .editor("sublime-text", "Sublime Text", "com.sublimetext.4", "com.sublimetext.3"),
        .editor("xcode", "Xcode", "com.apple.dt.Xcode"),
        .editor("nova", "Nova", "com.panic.Nova"),
        .editor("bbedit", "BBEdit", "com.barebones.bbedit"),
        .editor("coteditor", "CotEditor", "com.coteditor.CotEditor"),
        .editor("textmate", "TextMate", "com.macromates.TextMate"),
        .editor("macvim", "MacVim", "org.vim.MacVim"),
        .editor("emacs", "Emacs", "org.gnu.Emacs"),
        .editor("typora", "Typora", "abnerworks.Typora"),
        .editor("quiet-md", "quiet.md", "com.s1dashu.quietmd"),
        // Markdown files only: its Info.plist declares no folders.
        .editor("miaoyan", "MiaoYan", "com.tw93.miaoyan"),
        // JetBrains. The .ce identifiers are the open-source builds ("IntelliJ IDEA OSS", "PyCharm OSS").
        .editor("intellij-idea", "IntelliJ IDEA", "com.jetbrains.intellij", "com.jetbrains.intellij.ce", "com.jetbrains.intellij-EAP"),
        .editor("pycharm", "PyCharm", "com.jetbrains.pycharm", "com.jetbrains.pycharm.ce"),
        .editor("webstorm", "WebStorm", "com.jetbrains.WebStorm"),
        .editor("goland", "GoLand", "com.jetbrains.goland"),
        .editor("clion", "CLion", "com.jetbrains.CLion", "com.jetbrains.CLion-EAP"),
        .editor("rustrover", "RustRover", "com.jetbrains.rustrover"),
        .editor("phpstorm", "PhpStorm", "com.jetbrains.PhpStorm"),
        .editor("rubymine", "RubyMine", "com.jetbrains.rubymine"),
        .editor("rider", "Rider", "com.jetbrains.rider"),
        .editor("datagrip", "DataGrip", "com.jetbrains.datagrip"),
        .editor("android-studio", "Android Studio", "com.google.android.studio"),
        // Agent apps that open a folder as a project through their URL scheme.
        .editor("chatgpt", "ChatGPT", "com.openai.codex", open: .url(template: "codex://threads/new?path={dir}")),
        .editor("claude", "Claude", "com.anthropic.claudefordesktop", open: .url(template: "claude://code/new?folder={dir}")),
        // Files only: TextEdit doesn't open folders.
        .editor("textedit", "TextEdit", "com.apple.TextEdit"),
    ]

    /// Runs `{command}` through the user's login shell, interactive so that PATH and aliases from the
    /// shell's startup files apply, as they would in a terminal tab.
    static let loginShellCommand: [String] = ["{shell}", "-l", "-i", "-c", "{command}"]

    static let kittyOpen: [String] = ["--single-instance", "--instance-group", "exopen", "--directory", "{dir}"]
    static let kittyRunCommand: [String] = kittyOpen + loginShellCommand
    static let weztermRunCommand: [String] = ["start", "--cwd", "{dir}", "--"] + loginShellCommand
    static let alacrittyRunCommand: [String] = ["--working-directory", "{dir}", "-e"] + loginShellCommand
    static let rioRunCommand: [String] = ["-w", "{dir}", "-e"] + loginShellCommand
}

extension AppDescriptor {
    static func terminal(
        _ id: String,
        _ name: String,
        _ bundleIdentifiers: String...,
        open: LaunchRecipe = .documents,
        runCommand: LaunchRecipe? = nil
    ) -> AppDescriptor {
        AppDescriptor(
            id: id, name: name, kind: .terminal, bundleIdentifiers: bundleIdentifiers,
            open: open, runCommand: runCommand
        )
    }

    static func editor(_ id: String, _ name: String, _ bundleIdentifiers: String..., open: LaunchRecipe = .documents) -> AppDescriptor {
        AppDescriptor(id: id, name: name, kind: .editor, bundleIdentifiers: bundleIdentifiers, open: open)
    }
}
