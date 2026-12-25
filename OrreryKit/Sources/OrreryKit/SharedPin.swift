import Foundation

/// A pin as a link. The whole pin is in the part after the #, which a browser never sends to the site, so nothing is
/// stored anywhere. The page there (`Orrery/open.html`) hands the same text to the app as `othersuns://open#…`.
public struct SharedPin: Codable, Equatable, Sendable {
    public let name: String
    public let view: Viewpoint

    /// The name on one line and no longer than a list can show: it may have come from anyone.
    public init(name: String, view: Viewpoint) {
        self.name = String(name.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60))
        self.view = view
    }

    public var link: URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let text = try! encoder.encode(self).base64EncodedString() // every number in one is finite
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "https://jordotech.github.io/other-suns/open.html#" + text)!
    }

    /// Reads either address. nil when it holds no pin, or one this app cannot read.
    public init?(link: URL) {
        guard let text = link.fragment, text.utf8.count <= 4096 else { return nil }
        let base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard let data = Data(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4)),
              let read = try? JSONDecoder().decode(SharedPin.self, from: data), read.view.isSound else { return nil }
        self.init(name: read.name, view: read.view)
    }
}
