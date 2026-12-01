import Foundation

/// The placeholders templates can use, written as `{name}`. `{{` and `}}` stand for literal braces.
public enum Placeholder: String, CaseIterable, Sendable {
    /// The target directory.
    case directory = "dir"
    /// The first target.
    case path
    /// Every target. In an argument template it must be a whole argument and expands to one argument per
    /// target; in a command it expands to the shell-quoted targets separated by spaces.
    case paths
    /// The command line of a ``CommandAction``. Argument templates for running commands only.
    case command
    /// The user's login shell, such as `/bin/zsh`. Argument templates only.
    case shell
}

public enum TemplateError: Error, Equatable, Sendable {
    case unknownPlaceholder(String)
    case unbalancedBrace(String)
    /// `{paths}` combined with other text in one argument, as in `--files={paths}`.
    case listPlaceholderNotAlone(String)
    /// A placeholder that is valid elsewhere but not in this template.
    case placeholderNotAllowed(Placeholder)
}

/// The values placeholders expand to.
public struct TemplateValues: Sendable, Equatable {
    public var directory: String
    public var paths: [String]
    public var command: String
    public var shell: String

    public init(directory: String, paths: [String], command: String = "", shell: String = "/bin/zsh") {
        self.directory = directory
        self.paths = paths
        self.command = command
        self.shell = shell
    }

    func value(of placeholder: Placeholder) -> String {
        switch placeholder {
        case .directory: directory
        case .path: paths.first ?? directory
        case .paths: paths.joined(separator: " ")
        case .command: command
        case .shell: shell
        }
    }
}

enum TemplateSegment: Equatable {
    case literal(String)
    case placeholder(Placeholder)
}

enum TemplateParser {
    static func segments(of text: String) throws(TemplateError) -> [TemplateSegment] {
        var segments: [TemplateSegment] = []
        var literal = ""
        var index = text.startIndex

        func flushLiteral() {
            if !literal.isEmpty { segments.append(.literal(literal)) }
            literal = ""
        }

        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            let nextCharacter = next < text.endIndex ? text[next] : nil

            switch character {
            case "{" where nextCharacter == "{", "}" where nextCharacter == "}":
                literal.append(character)
                index = text.index(after: next)
            case "{":
                guard let close = text[next...].firstIndex(of: "}") else { throw .unbalancedBrace(text) }
                let name = String(text[next..<close])
                guard let placeholder = Placeholder(rawValue: name) else { throw .unknownPlaceholder(name) }
                flushLiteral()
                segments.append(.placeholder(placeholder))
                index = text.index(after: close)
            case "}":
                throw .unbalancedBrace(text)
            default:
                literal.append(character)
                index = next
            }
        }
        flushLiteral()
        return segments
    }
}

/// Command-line argument templates for ``LaunchRecipe/arguments(template:newInstance:)``.
///
/// Each element is one argument; placeholders are replaced inside it and the result stays one argument, so
/// a path with spaces or quotes is passed through unchanged. `{paths}` alone in an element becomes one
/// argument per target.
public enum ArgumentTemplate {
    /// Placeholders allowed in recipes that open targets.
    public static let openPlaceholders: Set<Placeholder> = [.directory, .path, .paths, .shell]
    /// Placeholders allowed in recipes that run commands.
    public static let runCommandPlaceholders: Set<Placeholder> = Set(Placeholder.allCases)

    public static func validate(_ template: [String], allowing allowed: Set<Placeholder>) throws(TemplateError) {
        for argument in template {
            let segments = try TemplateParser.segments(of: argument)
            for case .placeholder(let placeholder) in segments {
                guard allowed.contains(placeholder) else { throw .placeholderNotAllowed(placeholder) }
                if placeholder == .paths, segments.count > 1 { throw .listPlaceholderNotAlone(argument) }
            }
        }
    }

    public static func expand(_ template: [String], with values: TemplateValues) throws(TemplateError) -> [String] {
        var arguments: [String] = []
        for argument in template {
            let segments = try TemplateParser.segments(of: argument)
            if segments == [.placeholder(.paths)] {
                arguments.append(contentsOf: values.paths)
                continue
            }
            var expanded = ""
            for segment in segments {
                switch segment {
                case .literal(let text): expanded += text
                case .placeholder(.paths): throw .listPlaceholderNotAlone(argument)
                case .placeholder(let placeholder): expanded += values.value(of: placeholder)
                }
            }
            arguments.append(expanded)
        }
        return arguments
    }

    /// Whether the template refers to the selection at all. A template that doesn't would open the app
    /// without telling it where.
    public static func referencesTargets(_ template: [String]) -> Bool {
        template.contains { argument in
            let segments = (try? TemplateParser.segments(of: argument)) ?? []
            return segments.contains { [.placeholder(.directory), .placeholder(.path), .placeholder(.paths)].contains($0) }
        }
    }
}

/// Shell command templates for ``CommandAction/command``. The command itself is the user's shell code;
/// only the placeholders are filled in, each value shell-quoted.
public enum CommandTemplate {
    public static let placeholders: Set<Placeholder> = [.directory, .path, .paths]

    public static func validate(_ command: String) throws(TemplateError) {
        for case .placeholder(let placeholder) in try TemplateParser.segments(of: command)
        where !placeholders.contains(placeholder) {
            throw .placeholderNotAllowed(placeholder)
        }
    }

    public static func expand(_ command: String, with values: TemplateValues) throws(TemplateError) -> String {
        var expanded = ""
        for segment in try TemplateParser.segments(of: command) {
            switch segment {
            case .literal(let text):
                expanded += text
            case .placeholder(.paths):
                expanded += values.paths.map(ShellQuoting.quote).joined(separator: " ")
            case .placeholder(let placeholder) where placeholders.contains(placeholder):
                expanded += ShellQuoting.quote(values.value(of: placeholder))
            case .placeholder(let placeholder):
                throw .placeholderNotAllowed(placeholder)
            }
        }
        return expanded
    }
}

/// URL templates for ``LaunchRecipe/url(template:)``. Placeholders become percent-encoded text, so a
/// path can't add query items or change the URL's structure.
public enum URLTemplate {
    public static let placeholders: Set<Placeholder> = [.directory, .path]

    /// Everything but unreserved characters and `/` is encoded; `/` is kept so paths stay readable.
    static let allowedCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")

    public static func validate(_ template: String) throws(TemplateError) {
        for case .placeholder(let placeholder) in try TemplateParser.segments(of: template)
        where !placeholders.contains(placeholder) {
            throw .placeholderNotAllowed(placeholder)
        }
    }

    /// The URL, or `nil` when the expanded text isn't one.
    public static func expand(_ template: String, with values: TemplateValues) throws(TemplateError) -> URL? {
        var expanded = ""
        for segment in try TemplateParser.segments(of: template) {
            switch segment {
            case .literal(let text):
                expanded += text
            case .placeholder(let placeholder) where placeholders.contains(placeholder):
                expanded += values.value(of: placeholder).addingPercentEncoding(withAllowedCharacters: allowedCharacters) ?? ""
            case .placeholder(let placeholder):
                throw .placeholderNotAllowed(placeholder)
            }
        }
        guard let url = URL(string: expanded), url.scheme != nil else { return nil }
        return url
    }
}
