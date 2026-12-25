import Foundation

/// A save as a link. All of it is in the part after the #, which a browser never sends to the site, so nothing is stored
/// anywhere. The page there (`Orrery/open.html`) hands the same text to the app as `othersuns://open#…`.
extension SavedLocation {
    /// What a link holds: a pin's `view`, or a heart's object and how it was seen. Never when it was saved.
    private struct Sent: Codable {
        let name: String
        var view: Viewpoint?
        var heart: View?
        var scale: Scale?
        var spin, roll: Double?
    }

    public var link: URL {
        let sent = if case .position(let view) = view { Sent(name: Self.short(name), view: view) }
            else { Sent(name: Self.short(name), heart: view, scale: scale, spin: spin, roll: roll) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let text = try! encoder.encode(sent).base64EncodedString() // every number in one is finite
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "https://jordotech.github.io/other-suns/open.html#" + text)!
    }

    /// Reads either address. nil when it holds no save, or one this app cannot read: it may have come from anyone.
    public init?(link: URL, created: Date) {
        guard let text = link.fragment, text.utf8.count <= 4096 else { return nil }
        let base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard let data = Data(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4)),
              let sent = try? JSONDecoder().decode(Sent.self, from: data) else { return nil }
        let name = Self.short(sent.name)
        if let view = sent.view {
            guard view.isSound else { return nil }
            self.init(position: view, name: name, created: created)
        } else if let heart = sent.heart, let scale = sent.scale, Self.isSound(heart),
                  [sent.spin ?? 0, sent.roll ?? 0].allSatisfy({ abs($0) <= 1e6 }) {
            self.init(view: heart, scale: scale, name: name, created: created, spin: sent.spin, roll: sent.roll)
        } else {
            return nil
        }
    }

    /// On one line, and no longer than a list can show.
    private static func short(_ name: String) -> String {
        String(name.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60))
    }

    /// Angles and distances a view can be drawn with.
    private static func isSound(_ view: View) -> Bool {
        switch view {
        case .star(_, let yaw, let pitch, let dist): abs(yaw) <= 1e6 && abs(pitch) <= 1e6 && dist > 0 && dist <= 1e6
        case .planet(_, _, let tilt, let zoom), .moon(_, _, _, _, let tilt, let zoom), .system(_, let tilt, let zoom):
            abs(tilt) <= 1e6 && (0.29...20.1).contains(zoom) // as far as a pinch goes
        case .position: false // a pin is sent as its viewpoint
        }
    }
}
