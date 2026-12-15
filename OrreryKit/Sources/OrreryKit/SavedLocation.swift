import Foundation

/// A place the viewer kept with the heart: the object, where the viewer was relative to it, a name and when.
public struct SavedLocation: Codable, Equatable, Sendable {
    /// The saved object, with the viewer's place relative to it.
    public enum View: Codable, Equatable, Sendable {
        /// A star in the locked view, and the camera circling it.
        case star(name: Star.ID, yaw: Double, pitch: Double, dist: Double)
        /// A planet picked inside its star's system, and the system's tilt and zoom.
        case planet(name: Planet.ID, star: Star.ID, tilt: Double, zoom: Double)
    }

    /// What was saved, without where the viewer was. There is one save per object.
    public enum Object: Hashable, Sendable {
        case star(Star.ID)
        case planet(Planet.ID, star: Star.ID)
    }

    public let view: View
    /// How the galaxy, or the system, was laid out.
    public let scale: Scale
    public let name: String
    public let created: Date

    public init(view: View, scale: Scale, name: String, created: Date) {
        self.view = view; self.scale = scale; self.name = name; self.created = created
    }

    /// What the heart saves in this view, named after its object: the star the locked view circles, or the planet picked
    /// in a system. nil when nothing is picked.
    public init?(_ snap: Snapshot, created: Date) {
        switch snap.place {
        case .locked(let id, let c):
            self.init(view: .star(name: id, yaw: c.yaw, pitch: c.pitch, dist: c.dist), scale: c.scale, name: id, created: created)
        case .system(let id, let planet?, let c):
            self.init(view: .planet(name: planet, star: id, tilt: snap.tilt, zoom: snap.zoom), scale: c.scale, name: planet, created: created)
        case .roam, .system(_, nil, _):
            return nil
        }
    }

    public var object: Object {
        switch view {
        case .star(let name, _, _, _): .star(name)
        case .planet(let name, let star, _, _): .planet(name, star: star)
        }
    }

    /// The star a flight there goes to.
    public var star: Star.ID {
        switch view {
        case .star(let name, _, _, _): name
        case .planet(_, let star, _, _): star
        }
    }

    /// The saved view in this catalog: the locked view at the saved camera, or the planet's system with the planet
    /// picked, which goes back to its star as seen from where free roam starts. nil when the catalog has lost the object.
    public func place(in galaxy: Galaxy) -> Place? {
        switch view {
        case .star(let id, let yaw, let pitch, let dist):
            guard let target = galaxy.place(of: id, scale) else { return nil }
            return .locked(id, Camera(yaw: yaw, pitch: pitch, dist: dist, target: target, scale: scale))
        case .planet(let planet, let id, _, _):
            guard let star = galaxy.star(id), star.planets.contains(where: { $0.id == planet }) else { return nil }
            let start = Camera.overview
            return .system(id, planet: planet, camera: Camera(yaw: start.yaw, pitch: start.pitch, dist: scale.arrival(at: star) ?? start.dist,
                                                              target: galaxy.place(of: id, scale) ?? .zero, scale: scale))
        }
    }
}

/// The saved locations, newest first, kept in a JSON file on this device.
public struct Favorites: Sendable {
    /// nil keeps them in memory only.
    public let file: URL?
    public private(set) var all: [SavedLocation]

    /// Reads the file. A missing or unreadable one starts empty, and the next save replaces it.
    public init(file: URL?) {
        self.file = file
        let saved = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([SavedLocation].self, from: $0) }
        all = (saved ?? []).sorted { $0.created > $1.created }
    }

    public func contains(_ object: SavedLocation.Object) -> Bool { all.contains { $0.object == object } }

    /// Saves it, or forgets its object if that is saved already.
    public mutating func toggle(_ location: SavedLocation) {
        if contains(location.object) { return remove(location.object) }
        all.insert(location, at: 0)
        write()
    }

    public mutating func remove(_ object: SavedLocation.Object) {
        all.removeAll { $0.object == object }
        write()
    }

    /// The saves this catalog still has. The others stay in the file, in case a later catalog has them again.
    public func found(in galaxy: Galaxy) -> [SavedLocation] { all.filter { $0.place(in: galaxy) != nil } }

    private func write() {
        guard let file else { return }
        // shortcut: a failed write (a full disk) keeps the saves for this session only; tell the viewer if that ever happens.
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(all).write(to: file, options: .atomic)
    }
}
