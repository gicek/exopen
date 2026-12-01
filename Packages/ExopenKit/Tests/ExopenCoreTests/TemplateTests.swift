import Testing
@testable import ExopenCore

@Suite("Templates and quoting")
struct TemplateTests {
    let values = TemplateValues(
        directory: "/Users/me/My Project",
        paths: ["/Users/me/My Project/a b.txt", "/tmp/it's"],
        command: "nvim .",
        shell: "/bin/zsh"
    )

    @Test func expandsPlaceholdersInsideArguments() throws {
        let arguments = try ArgumentTemplate.expand(["--cwd={dir}", "{shell}", "-c", "{command}"], with: values)
        #expect(arguments == ["--cwd=/Users/me/My Project", "/bin/zsh", "-c", "nvim ."])
    }

    @Test func pathsExpandToOneArgumentEach() throws {
        let arguments = try ArgumentTemplate.expand(["--new-window", "{paths}"], with: values)
        #expect(arguments == ["--new-window", "/Users/me/My Project/a b.txt", "/tmp/it's"])
    }

    @Test func pathIsTheFirstTargetOrTheDirectory() throws {
        #expect(try ArgumentTemplate.expand(["{path}"], with: values) == ["/Users/me/My Project/a b.txt"])
        let noPaths = TemplateValues(directory: "/d", paths: [])
        #expect(try ArgumentTemplate.expand(["{path}"], with: noPaths) == ["/d"])
    }

    @Test func doubledBracesAreLiteral() throws {
        #expect(try ArgumentTemplate.expand(["{{dir}}", "a}}b"], with: values) == ["{dir}", "a}b"])
    }

    @Test func rejectsMalformedTemplates() {
        #expect(throws: TemplateError.unknownPlaceholder("cwd")) { try ArgumentTemplate.expand(["{cwd}"], with: values) }
        #expect(throws: TemplateError.unbalancedBrace("{dir")) { try ArgumentTemplate.expand(["{dir"], with: values) }
        #expect(throws: TemplateError.unbalancedBrace("dir}")) { try ArgumentTemplate.expand(["dir}"], with: values) }
        #expect(throws: TemplateError.listPlaceholderNotAlone("--files={paths}")) {
            try ArgumentTemplate.validate(["--files={paths}"], allowing: ArgumentTemplate.openPlaceholders)
        }
        #expect(throws: TemplateError.placeholderNotAllowed(.command)) {
            try ArgumentTemplate.validate(["{command}"], allowing: ArgumentTemplate.openPlaceholders)
        }
    }

    @Test func detectsTemplatesThatIgnoreTheTargets() {
        #expect(ArgumentTemplate.referencesTargets(["--cwd", "{dir}"]))
        #expect(!ArgumentTemplate.referencesTargets(["--new-window", "{shell}"]))
    }

    @Test func commandPlaceholdersAreShellQuoted() throws {
        let command = try CommandTemplate.expand("nvim {paths} && echo {dir}", with: values)
        #expect(command == #"nvim '/Users/me/My Project/a b.txt' '/tmp/it'\''s' && echo '/Users/me/My Project'"#)
    }

    @Test func commandsCannotUseArgumentOnlyPlaceholders() {
        #expect(throws: TemplateError.placeholderNotAllowed(.shell)) { try CommandTemplate.validate("{shell} -c x") }
        #expect(throws: TemplateError.placeholderNotAllowed(.command)) { try CommandTemplate.expand("{command}", with: values) }
    }

    @Test(arguments: [
        ("plain/path-1.txt", "plain/path-1.txt"),
        ("", "''"),
        ("a b", "'a b'"),
        ("it's", #"'it'\''s'"#),
        ("$(rm -rf ~)", "'$(rm -rf ~)'"),
        ("`x`;y|z&", "'`x`;y|z&'"),
        ("line\nbreak", "'line\nbreak'"),
    ])
    func quoting(_ input: String, _ expected: String) {
        #expect(ShellQuoting.quote(input) == expected)
    }

    @Test func escaping() {
        #expect(ShellQuoting.escape("/Users/me/My Folder (1)") == #"/Users/me/My\ Folder\ \(1\)"#)
        #expect(ShellQuoting.escape("/tmp/it's") == #"/tmp/it\'s"#)
        #expect(ShellQuoting.escape("/tmp/a\nb") == "'/tmp/a\nb'")
    }

    @Test(arguments: [
        ("--cwd {dir}", ["--cwd", "{dir}"]),
        ("  a   b  ", ["a", "b"]),
        (#"--title "My Term" 'x y' z\ w"#, ["--title", "My Term", "x y", "z w"]),
        (#"a "" b"#, ["a", "", "b"]),
        (#""it's" 'say "hi"'"#, ["it's", #"say "hi""#]),
        ("", []),
    ])
    func splitting(_ line: String, _ expected: [String]) throws {
        #expect(try ArgumentSplitter.split(line) == expected)
    }

    @Test func splittingRejectsOpenQuotes() {
        #expect(throws: ArgumentSplitter.SplitError.unterminatedQuote) { try ArgumentSplitter.split("a 'b") }
        #expect(throws: ArgumentSplitter.SplitError.unterminatedQuote) { try ArgumentSplitter.split("a\\") }
    }

    @Test(arguments: [
        ["--cwd", "{dir}"],
        ["--title", "My Term", "", "it's", #"say "hi""#, "--working-directory={dir}"],
    ])
    func joinAndSplitRoundTrip(_ arguments: [String]) throws {
        #expect(try ArgumentSplitter.split(ArgumentSplitter.join(arguments)) == arguments)
    }

    @Test func joinKeepsPlaceholdersReadable() {
        #expect(ArgumentSplitter.join(["--working-directory={dir}", "{paths}"]) == "--working-directory={dir} {paths}")
    }
}
