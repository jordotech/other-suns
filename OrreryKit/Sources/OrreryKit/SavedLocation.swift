import Foundation

/// A place the viewer kept with the heart, or a position kept with a pin: the object, where the viewer was relative to it, a name and when.
public struct SavedLocation: Codable, Equatable, Sendable {
    /// The saved object, with the viewer's place relative to it.
    public enum View: Codable, Equatable, Sendable {
        /// A star in the locked view, and the camera circling it.
        case star(name: Star.ID, yaw: Double, pitch: Double, dist: Double)
        /// A planet picked inside its star's system, and the system's tilt and zoom.
        case planet(name: Planet.ID, star: Star.ID, tilt: Double, zoom: Double)
        /// A moon picked in its planet's view (#52), and that view's tilt and zoom. A new case only: files written
        /// before it hold star and planet cases alone, and still decode.
        case moon(name: String, code: Int, planet: Planet.ID, star: Star.ID, tilt: Double, zoom: Double)
        /// A star saved from its own system view, no planet picked (#55), and that view's tilt and zoom. A new
        /// case only, as the moon's was: older files hold no such case and still decode. Its object is the star
        /// itself, the same save the locked view's heart makes, so there is still one save per star.
        case system(name: Star.ID, tilt: Double, zoom: Double)
        /// A position pinned in free roam. These have a file of their own: an app from before them reads none of a file
        /// that holds a case it does not know, and would then write over every save in it.
        case position(Viewpoint)
    }

    /// What was saved, without where the viewer was. There is one save per object.
    public enum Object: Hashable, Sendable {
        case star(Star.ID)
        case planet(Planet.ID, star: Star.ID)
        case moon(name: String, code: Int, planet: Planet.ID, star: Star.ID)
        /// A pin, which is no object but itself: each is kept apart by when it was made.
        case position(name: String, created: Date)

        /// The object's own name, as the panel title and the sky label read it.
        public var name: String {
            switch self {
            case .star(let name), .planet(let name, _), .moon(let name, _, _, _), .position(let name, _): name
            }
        }

        /// A Wikipedia search for it. An exact title opens its article; a catalog name with none lists what is near.
        public var wikipedia: URL {
            let title = switch self {
            case .star("Andromeda"): "Andromeda Galaxy"
            case .star("M32"): "Messier 32"
            case .star("M110"): "Messier 110"
            case .planet("Mercury", _): "Mercury (planet)"
            case .moon(let name, _, _, _) where name != "Moon": "\(name) (moon)"
            default: name
            }
            // Encoded by hand: a "+" left bare in a query reads as a space.
            let search = title.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            return URL(string: "https://en.wikipedia.org/w/index.php?title=Special:Search&search=\(search)")!
        }
    }

    public let view: View
    /// How the galaxy, or the system, was laid out.
    public let scale: Scale
    public let name: String
    public let created: Date
    /// The system or planet view's yaw when it was saved (#52). Optional, so a file written before it — which has
    /// no spin at all — still decodes, as nil; the whole file is read at once, so a required field would lose
    /// every save in it.
    public let spin: Double?
    /// The view's roll, optional for the same reason.
    public let roll: Double?

    public init(view: View, scale: Scale, name: String, created: Date, spin: Double? = nil, roll: Double? = nil) {
        self.view = view; self.scale = scale; self.name = name; self.created = created; self.spin = spin; self.roll = roll
    }

    /// A pin, named after the star it is measured from until the viewer names it.
    public init(position view: Viewpoint, name: String = "", created: Date) {
        self.init(view: .position(view), scale: .real, name: name.isEmpty ? "Near \(view.anchor.star)" : name, created: created)
    }

    func renamed(_ name: String) -> SavedLocation {
        SavedLocation(view: view, scale: scale, name: name, created: created, spin: spin, roll: roll)
    }

    /// What the heart saves in this view, named after its object: the star the locked view circles, the planet picked
    /// in a system, with a moon picked in that planet's view the moon itself (#52) — named for what it is, as
    /// "Europa, moon of Jupiter" — or, with no planet picked, the star whose system is open (#55). `moon` is the
    /// picked moon, for its name; the snapshot carries only its code. nil in free roam, or when a moon is picked
    /// but is not the one handed in: saving the planet instead would keep the wrong object.
    public init?(_ snap: Snapshot, moon: Moon? = nil, created: Date) {
        switch snap.place {
        case .locked(let id, let c):
            self.init(view: .star(name: id, yaw: c.yaw, pitch: c.pitch, dist: c.dist), scale: c.scale, name: id, created: created, roll: c.roll)
        case .system(let id, let planet?, let c):
            if snap.planetView == planet, let code = snap.selectedMoon {
                guard let moon, moon.code == code, moon.parent == planet else { return nil }
                self.init(view: .moon(name: moon.name, code: code, planet: planet, star: id, tilt: snap.tilt, zoom: snap.zoom),
                          scale: c.scale, name: "\(moon.name), moon of \(planet)", created: created, spin: snap.spin, roll: snap.roll)
            } else if snap.planetView == planet, snap.onDaySide {
                // Where the day side is depends on the date, so it is found again on coming back.
                self.init(view: .planet(name: planet, star: id, tilt: 0, zoom: snap.zoom), scale: c.scale, name: planet, created: created)
            } else {
                self.init(view: .planet(name: planet, star: id, tilt: snap.tilt, zoom: snap.zoom),
                          scale: c.scale, name: planet, created: created, spin: snap.spin, roll: snap.roll)
            }
        case .system(let id, nil, let c):
            self.init(view: .system(name: id, tilt: snap.tilt, zoom: snap.zoom),
                      scale: c.scale, name: id, created: created, spin: snap.spin, roll: snap.roll)
        case .roam:
            return nil
        }
    }

    /// Where the viewer has gone, for the recents list: the star the locked view circles or whose system is open, or
    /// the planet picked there, seen from where a flight to it ends. nil in free roam, which is nowhere in particular.
    public init?(visit place: Place, in galaxy: Galaxy, created: Date) {
        switch place {
        case .locked(let id, let c):
            let dist = galaxy.star(id).flatMap(c.scale.arrival(at:)) ?? c.dist
            self.init(view: .star(name: id, yaw: c.yaw, pitch: c.pitch, dist: dist), scale: c.scale, name: id, created: created, roll: c.roll)
        case .system(let id, let planet?, let c):
            self.init(view: .planet(name: planet, star: id, tilt: 0, zoom: galaxy.landingZoom(star: id, planet: planet)), scale: c.scale, name: planet, created: created)
        case .system(let id, nil, let c):
            self.init(view: .system(name: id, tilt: 0, zoom: 1), scale: c.scale, name: id, created: created)
        case .roam:
            return nil
        }
    }

    /// What to call it: a pin has the name it was given; an object, its own.
    public var title: String {
        if case .position = view { name } else { object.name }
    }

    public var object: Object {
        switch view {
        case .star(let name, _, _, _): return .star(name)
        case .planet(let name, let star, _, _): return .planet(name, star: star)
        case .moon(let name, let code, let planet, let star, _, _):
            return .moon(name: name, code: code, planet: planet, star: star)
        case .system(let name, _, _):
            return .star(name)
        case .position:
            return .position(name: name, created: created)
        }
    }

    /// The star a flight there goes to.
    public var star: Star.ID {
        switch view {
        case .star(let name, _, _, _), .system(let name, _, _): name
        case .planet(_, let star, _, _), .moon(_, _, _, let star, _, _): star
        case .position(let view): view.anchor.star
        }
    }

    /// The saved view in this catalog: the locked view at the saved camera, or a system — the planet's with the
    /// planet picked, a moon's likewise, or the star's own with nothing picked (#55) — which goes back to its
    /// star as seen from where free roam starts; `landing` says which view inside it opens. A star saved from
    /// its system resolves even with no place in the galaxy, as its planet's save does: Search opens such a
    /// system straight away, so going to the save can too. nil when the catalog has lost the object — for a
    /// moon, when the moon data no longer has it, so it leaves the list but stays in the file.
    public func place(in galaxy: Galaxy) -> Place? {
        switch view {
        case .star(let id, let yaw, let pitch, let dist):
            // A galaxy has a shape only at true scale, and a compressed view's distance means nothing there.
            let squeezed = scale == .compressed && galaxy.star(id)?.kind == "galaxy"
            let scale = squeezed ? .real : scale, dist = squeezed ? galaxy.star(id).flatMap(Scale.real.arrival(at:)) ?? dist : dist
            guard let target = galaxy.place(of: id, scale) else { return nil }
            return .locked(id, Camera(yaw: yaw, pitch: pitch, dist: dist, target: target, scale: scale, roll: roll ?? 0))
        case .planet(let planet, let id, _, _):
            return systemPlace(planet: planet, star: id, in: galaxy)
        case .moon(_, let code, let planet, let id, _, _):
            guard systemMoons(galaxy.moons, star: id, parent: planet).contains(where: { $0.code == code }) else { return nil }
            return systemPlace(planet: planet, star: id, in: galaxy)
        case .system(let id, _, _):
            return systemPlace(planet: nil, star: id, in: galaxy)
        case .position(let view):
            return galaxy.pose(view).map { .roam($0) }
        }
    }

    private func systemPlace(planet: Planet.ID?, star id: Star.ID, in galaxy: Galaxy) -> Place? {
        guard let star = galaxy.star(id),
              planet.map({ picked in star.planets.contains { $0.id == picked } }) ?? true else { return nil }
        let start = Camera.overview
        return .system(id, planet: planet, camera: Camera(yaw: start.yaw, pitch: start.pitch, dist: scale.arrival(at: star) ?? start.dist,
                                                          target: galaxy.place(of: id, scale) ?? .zero, scale: scale))
    }

    /// Where going to this save puts the viewer, inside its place: a saved moon opens its planet's view with the
    /// moon picked, a saved planet of the Sun opens its planet view, an exoplanet opens in its
    /// system as before (#52), and a star saved from its system opens that system with nothing picked (#55).
    /// The tilt, spin and zoom are the saved ones; a save from before spin was kept lands unturned.
    public struct Landing: Equatable, Sendable {
        public let place: Place
        public let planetView: Planet.ID?
        public let selectedMoon: Int?
        public let tilt, spin, zoom: Double
        public var roll = 0.0
        /// A planet close up that nobody has turned, to be shown on its day side.
        public var showsDaySide = false
    }

    public func landing(in galaxy: Galaxy) -> Landing? {
        guard let place = place(in: galaxy) else { return nil }
        switch view {
        case .star, .position:
            return Landing(place: place, planetView: nil, selectedMoon: nil, tilt: 0, spin: 0, zoom: 1)
        case .planet(let planet, let id, let tilt, let zoom):
            let opens = galaxy.opensPlanetView(star: id, planet: planet)
            // With no moons to see, zoomed out is only a small ball in an empty sky.
            let alone = opens && systemMoons(galaxy.moons, star: id, parent: planet).isEmpty
            return Landing(place: place, planetView: opens ? planet : nil, selectedMoon: nil, tilt: tilt, spin: spin ?? 0,
                           zoom: alone ? max(zoom, openingZoom(of: planet)) : zoom, roll: roll ?? 0,
                           showsDaySide: opens && spin == nil && tilt == 0)
        case .moon(_, let code, let planet, _, let tilt, let zoom):
            return Landing(place: place, planetView: planet, selectedMoon: code,
                           tilt: tilt, spin: spin ?? 0, zoom: zoom, roll: roll ?? 0)
        case .system(_, let tilt, let zoom):
            return Landing(place: place, planetView: nil, selectedMoon: nil,
                           tilt: tilt, spin: spin ?? 0, zoom: zoom, roll: roll ?? 0)
        }
    }
}

extension Galaxy {
    /// What Search lists: the stars, planets and moons whose name holds the query, each as warping to it shows it.
    /// An exact name comes first, then names that start with the query; stars before planets before moons.
    public func search(_ query: String, scale: Scale = .real, limit: Int = 50, created: Date = .now) -> [SavedLocation] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        var ranked: [[SavedLocation.Object]] = [[], [], []]
        func add(_ names: [String], _ object: @autoclosure () -> SavedLocation.Object) {
            let names = names.map { $0.lowercased() }
            guard names.contains(where: { $0.contains(q) }) else { return }
            ranked[names.contains(q) ? 0 : names.contains { $0.hasPrefix(q) } ? 1 : 2].append(object())
        }
        for star in catalog.stars { add([star.name] + (Catalog.alsoKnownAs[star.name] ?? []), .star(star.id)) }
        for star in catalog.stars { for planet in star.planets { add([planet.name], .planet(planet.id, star: star.id)) } }
        for moon in moons { add([moon.name], .moon(name: moon.name, code: moon.code, planet: moon.parent, star: "Sun")) }
        return ranked.joined().prefix(limit).compactMap { arriving(at: $0, scale: scale, created: created) }
    }

    /// The zoom to land on a planet with: its own view's opening one, or 1 where it is only picked in its system.
    func landingZoom(star: Star.ID, planet: Planet.ID) -> Double {
        opensPlanetView(star: star, planet: planet) ? openingZoom(of: planet) : 1
    }

    /// An object nobody has saved, as warping to it shows it. A star with no measured distance has only its system.
    public func arriving(at object: SavedLocation.Object, scale: Scale = .real, created: Date = .now) -> SavedLocation? {
        let view: SavedLocation.View, start = Camera.overview
        var name = object.name
        switch object {
        case .star(let id) where place(of: id, scale) == nil: view = .system(name: id, tilt: 0, zoom: 1)
        case .star(let id):
            view = .star(name: id, yaw: start.yaw, pitch: start.pitch, dist: star(id).flatMap(scale.arrival(at:)) ?? start.dist)
        case .planet(let id, let star): view = .planet(name: id, star: star, tilt: 0, zoom: landingZoom(star: star, planet: id))
        case .moon(let moon, let code, let planet, let star):
            view = .moon(name: moon, code: code, planet: planet, star: star, tilt: 0, zoom: 1)
            name = "\(moon), moon of \(planet)"
        case .position: return nil
        }
        let save = SavedLocation(view: view, scale: scale, name: name, created: created)
        return save.place(in: self) == nil ? nil : save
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

    /// For the recents list, which is kept the same way: it moves to the top, and only the last 30 stay.
    public mutating func visit(_ location: SavedLocation) {
        all.removeAll { $0.object == location.object }
        all.insert(location, at: 0)
        all = Array(all.prefix(30))
        write()
    }

    /// Names a pin; nothing but spaces leaves its name be.
    public mutating func rename(_ object: SavedLocation.Object, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let i = all.firstIndex(where: { $0.object == object }) else { return }
        all[i] = all[i].renamed(name)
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
