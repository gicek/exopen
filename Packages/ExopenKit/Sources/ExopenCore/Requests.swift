import Foundation

/// An `exopen://` request: the one way into the main app, used by the Finder extension and anything else
/// (Shortcuts, Raycast, scripts).
///
///     exopen://open?action=terminal                          the Finder selection, in the default terminal
///     exopen://open?action=app:zed&path=/a&path=/b&token=…   explicit paths, in Zed
///
/// Without paths, the main app asks Finder for its selection, so any caller may send it. A request with
/// paths must carry the request token from the app group, which only Exopen's own signed processes can
/// read: a web page or another app can't make Exopen open arbitrary paths.
public struct ExopenRequest: Sendable, Equatable {
    public static let scheme = "exopen"
    static let host = "open"
    /// Large enough for any real selection, small enough to bound the work a request can cause.
    public static let maximumPathCount = 1_000

    public var action: ActionID
    public var paths: [String]
    public var token: String?

    public init(action: ActionID, paths: [String] = [], token: String? = nil) {
        self.action = action
        self.paths = paths
        self.token = token
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, url.host?.lowercased() == Self.host,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        let actions = items.filter { $0.name == "action" }.compactMap(\.value)
        let tokens = items.filter { $0.name == "token" }.compactMap(\.value)
        let paths = items.filter { $0.name == "path" }.compactMap(\.value)
        guard actions.count == 1, let action = ActionID(rawValue: actions[0]), tokens.count <= 1,
              paths.count <= Self.maximumPathCount, paths.allSatisfy(Self.isValidPath) else { return nil }
        self.init(action: action, paths: paths, token: tokens.first)
    }

    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = Self.host
        var items = [URLQueryItem(name: "action", value: action.rawValue)]
        items += paths.map { URLQueryItem(name: "path", value: $0) }
        if let token { items.append(URLQueryItem(name: "token", value: token)) }
        components.queryItems = items
        // URLComponents leaves "+" alone, which some URL parsers read as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }

    public var fileURLs: [URL] {
        paths.map { URL(filePath: $0) }
    }

    static func isValidPath(_ path: String) -> Bool {
        path.hasPrefix("/") && !path.contains("\0")
    }

    public enum Authorization: Equatable, Sendable {
        case allowed
        /// The request has paths but no token, or the wrong one.
        case invalidToken
    }

    public func authorization(expectedToken: String) -> Authorization {
        if paths.isEmpty { return .allowed }
        guard let token, RequestToken.matches(token, expectedToken) else { return .invalidToken }
        return .allowed
    }
}

public enum RequestToken {
    static let minimumLength = 32

    /// 32 random bytes, hex-encoded. `SystemRandomNumberGenerator` is cryptographically secure on Apple
    /// platforms.
    public static func generate() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }.joined()
    }

    /// Constant-time comparison, so response timing reveals nothing about the token.
    public static func matches(_ candidate: String, _ expected: String) -> Bool {
        let lhs = Array(candidate.utf8), rhs = Array(expected.utf8)
        guard lhs.count == rhs.count, !rhs.isEmpty else { return false }
        return zip(lhs, rhs).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
