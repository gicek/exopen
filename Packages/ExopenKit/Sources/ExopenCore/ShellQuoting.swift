import Foundation

/// Quoting for POSIX shells (sh, bash, zsh; fish accepts the same single-quote form).
public enum ShellQuoting {
    /// Characters that never need escaping in a shell word.
    private static let safeCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-./,:@%+="
    )

    /// One shell word that evaluates to exactly `value`: wrapped in single quotes, each embedded single
    /// quote written as `'\''`.
    public static func quote(_ value: String) -> String {
        if !value.isEmpty, value.unicodeScalars.allSatisfy(safeCharacters.contains) { return value }
        return "'" + value.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }

    /// The backslash-escaped form people type into a terminal (`My\ Folder`). Falls back to ``quote(_:)``
    /// for values with line breaks, which a backslash can't escape.
    public static func escape(_ value: String) -> String {
        if value.contains(where: \.isNewline) { return quote(value) }
        var escaped = ""
        for scalar in value.unicodeScalars {
            if !safeCharacters.contains(scalar) { escaped.append("\\") }
            escaped.unicodeScalars.append(scalar)
        }
        return escaped
    }
}

/// Splits a line typed into a settings field into arguments, the way a shell would split words: spaces
/// separate arguments, quotes and backslashes keep them together. No expansion of any kind happens.
public enum ArgumentSplitter {
    public enum SplitError: Error, Equatable, Sendable {
        case unterminatedQuote
    }

    public static func split(_ line: String) throws(SplitError) -> [String] {
        var arguments: [String] = []
        var current = ""
        var inArgument = false
        var quote: Character?
        var escaping = false

        for character in line {
            if escaping {
                current.append(character)
                escaping = false
                continue
            }
            switch (quote, character) {
            case (nil, "\\"), ("\"", "\\"):
                escaping = true
                inArgument = true
            case (nil, "'"), (nil, "\""):
                quote = character
                inArgument = true
            case (let open?, let close) where open == close:
                quote = nil
            case (nil, let space) where space.isWhitespace:
                if inArgument { arguments.append(current) }
                current = ""
                inArgument = false
            default:
                current.append(character)
                inArgument = true
            }
        }
        guard quote == nil, !escaping else { throw .unterminatedQuote }
        if inArgument { arguments.append(current) }
        return arguments
    }

    /// The inverse of ``split(_:)``, for showing a stored template in a text field.
    public static func join(_ arguments: [String]) -> String {
        arguments.map { argument in
            // Braces mean nothing to the splitter, so placeholders stay unquoted and readable.
            let isPlain = !argument.isEmpty && !argument.contains { character in
                character.isWhitespace || "'\"\\".contains(character)
            }
            return isPlain ? argument : ShellQuoting.quote(argument)
        }.joined(separator: " ")
    }
}
