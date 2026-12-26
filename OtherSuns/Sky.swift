import Foundation
import Observation
import OrreryKit
import SentrySwift

/// The app's one view model. It owns where the viewer is with its camera, the speed lever and its trip, the system view's
/// tilt and zoom, the clock, the saved locations, and which extra sheet is up. Motion is a function of time: a frame reads
/// `snapshot(at:)` and nothing changes per frame.
@MainActor @Observable
final class Sky {
    enum Sheet: String, Identifiable {
        case facts, search, about, saved, recents, preferences
        var id: Self { self }
    }

    struct Flight {
        static let duration = 2.0 // every trip takes this long, so longer ones move faster
        let start: TimeInterval
        let from, goal: SIMD3<Double>
        let fromDist: Double
        /// nil once the viewer pinches: their zoom wins.
        var toDist: Double?
        /// Yaw and pitch at the start and the end, for a flight to a saved view. nil once the viewer drags: their turn wins.
        var turn: (from: SIMD3<Double>, to: SIMD3<Double>)?
        /// Where the viewer is put once the flight is over, when flying cannot get there: a saved planet's system, or a
        /// saved view at the other scale.
        var landing: SavedLocation?
    }

    let galaxy: Galaxy
    /// Whether a drag looks around from where you are (#61) rather than orbiting what you are looking at.
    private(set) var looking = false
    /// How far looking around has slid the open system or planet view.
    private var pan = SIMD2<Double>()
    /// Where the viewer is, with the camera as it was last written down; `snapshot(at:)` adds drift, flight and trip.
    private(set) var place: Place {
        didSet {
            if case .roam(let pose) = place, !pose.isFinite {
                let last: Pose = if case .roam(let was) = oldValue { was } else { Camera.overview.pose }
                place = .roam(replacing(pose, with: last, from: "write"))
            }
            if Self.looked(place) != Self.looked(oldValue) { orbit(); asking = nil }
            if case .roam = place {} else { trip = .idle; facing = nil } // a trip is free roam's alone
            // Every drag and zoom writes the place too, so only a change of object is kept.
            if let visit = SavedLocation(visit: place, in: galaxy, created: .now),
               remembering, visit.object != recents.all.first?.object { recents.visit(visit) }
        }
    }
    private var remembering = true
    /// Search, About, the saved locations or Preferences, over whatever else is showing.
    var overlay: Sheet?
    /// The moon picked in the planet view (#46); its facts head the sheet.
    private(set) var selectedMoon: Moon?
    /// The planet whose own view is open, one level below its star's system (#46);
    /// nil in the plain system view. It is always the picked planet.
    private(set) var planetView: Planet.ID? {
        didSet {
            guard planetView != oldValue else { return }
            pan = .zero
            onDaySide = false
            spinning = planetView.flatMap(dayLength).map(SteadyTurn.init)
            sunlight = planetView.flatMap { id in galaxy.star(Self.home)?.planets.first { $0.id == id }?.period }.map(SteadyTurn.init)
        }
    }
    /// The open planet's spin and its way round the Sun, slowed where they would flicker.
    @ObservationIgnored private var spinning: SteadyTurn?
    @ObservationIgnored private var sunlight: SteadyTurn?
    /// Whether the open planet is still as it was turned on opening, with its day side to the viewer.
    @ObservationIgnored private var onDaySide = false
    /// Home, for the saved list's distances and the way back. The Sun for now; override home (#12) changes this one value.
    static let home: Star.ID = "Sun"
    /// The sky options from Preferences, kept on the device by SkyView and read into every snapshot.
    var show = StarsToShow.all
    var tint = false
    var background = true
    var effects: Effects = []
    /// The True scale preference, which the locked view opens at.
    private(set) var trueScale = true
    private(set) var favorites: Favorites
    /// Positions pinned in free roam.
    private(set) var pins: Favorites
    /// Where the viewer has been, newest first.
    private(set) var recents: Favorites
    private(set) var clock: Clock {
        didSet {
            spinning?.change(from: oldValue, to: clock)
            sunlight?.change(from: oldValue, to: clock)
        }
    }
    var reduceMotion = false
    /// Radians a second the locked view circles its star by itself once left alone for `driftDelay` seconds. Free roam
    /// stays still.
    var driftRate = 0.02
    var driftDelay = 4.0

    /// The speed lever and where it takes free roam, from `idleSince`. Leaving free roam ends it.
    private(set) var trip = Trip.idle
    /// Seconds the free roam eye takes to turn toward a destination, on choosing it and on Resume.
    static let turn = 1.0

    private var flight: Flight?
    /// The free roam eye's turn toward a destination, or to a pin's view: yaw, pitch and roll at the start and the end. nil once the viewer drags.
    private var facing: (start: TimeInterval, from: SIMD3<Double>, to: SIMD3<Double>)?
    /// Settles the trip when it changes by itself, so the screen follows without a touch.
    private var waking: Task<Void, Never>?
    private var idleSince: TimeInterval
    private var tilt = 0.0
    /// Yaw of the system and planet views, from a sideways drag.
    private var spin = 0.0
    private var roll = 0.0
    private var zoom = 1.0
    /// The planet view's own zoom, so pinching in on the moons does not leave the
    /// system behind it zoomed in when the viewer goes back.
    private var planetZoom = 1.0
    /// How the system was turned when a planet's own view opened over it, to go back to.
    private var systemAngles: SystemAngles?
    /// What a pinch started from: the locked camera's distance or the system's zoom. In free roam, the magnification of
    /// its last step instead, since each step depends on where the eye has got to.
    private var pinchFrom: Double?
    @ObservationIgnored private var reportedBadPose = false

    init(galaxy: Galaxy, favorites: Favorites, pins: Favorites, recents: Favorites, from pose: Pose = Camera.overview.pose, now t: TimeInterval) {
        self.galaxy = galaxy
        self.favorites = favorites
        self.pins = pins
        self.recents = recents
        place = .roam(pose.isFinite ? pose : Camera.overview.pose) // didSet does not run here
        clock = Clock(jd: julianDate(at: t), since: t)
        idleSince = t
    }

    /// The facts sheet belongs to the system view; Search and About replace it while they are up. A
    /// non-star (a cluster or a galaxy) has no system to open, so circling one shows its facts instead.
    var sheet: Sheet? {
        if let overlay { return overlay }
        if guiding { return nil } // the guide's card is where the facts would be
        if case .system = place { return .facts }
        if case .locked(let id, _) = place, galaxy.star(id)?.kind != "star" { return .facts }
        return nil
    }

    func snapshot(at t: TimeInterval) -> Snapshot {
        var snap = Snapshot(place: place(at: t), arrived: flight.map { max(0, (progress($0, t) - 0.6) / 0.4) } ?? 1,
                            jd: dynamicalDate(clock.jd(at: t)), tilt: tilt, zoom: planetView == nil ? zoom : planetZoom,
                            show: show, tint: tint, destination: trip.destination?.saved.star,
                            selectedMoon: selectedMoon?.code, spin: spin, planetView: planetView, roll: roll)
        snap.pan = pan
        snap.spinDate = spinning?.date(clock, at: t)
        snap.lightDate = sunlight?.date(clock, at: t)
        snap.onDaySide = onDaySide
        snap.background = background
        snap.party = effects.contains(.planets)
        return snap
    }

    /// Where home is in the galaxy at true scale.
    var homePlace: SIMD3<Double> { galaxy.place(of: Self.home, .real) ?? .zero }

    /// Where you are in the galaxy at true scale, for the saved list: the eye in free roam and in the locked view, and
    /// inside a system, or at compressed scale where the eye's place is squeezed, the star you are looking at.
    func you(at t: TimeInterval) -> SIMD3<Double> {
        switch snapshot(at: t).place {
        case .roam(let pose): pose.position
        case .locked(let id, let camera): camera.scale == .real ? camera.pose.position : galaxy.place(of: id, .real) ?? homePlace
        case .system(let id, _, _): galaxy.place(of: id, .real) ?? homePlace
        }
    }

    /// What you see, in space and time, to send or come back to: free roam, or the locked view at true scale. nil inside
    /// a system, which is a diagram with no eye in it.
    func viewpoint(at t: TimeInterval) -> Viewpoint? {
        let place = snapshot(at: t).place
        guard place.scale == .real, let eye = place.eye else { return nil }
        return galaxy.viewpoint(eye.pose, clock, at: t)
    }

    /// The trip as it stands at time t, without settling it: during a halt its speed is the slowing speed, so the
    /// lever bound to it slides to center zero.
    func trip(at t: TimeInterval) -> Trip {
        guard case .roam(let pose) = place else { return trip }
        return roamed(pose, at: t).trip
    }

    /// What the travel HUD shows at time t: nil outside free roam, and while floating idle in it unless `idle`.
    func readout(at t: TimeInterval, idle: Bool = false) -> TravelReadout? {
        guard case .roam(let pose) = place else { return nil }
        let now = roamed(pose, at: t)
        return TravelReadout(now.trip, eye: now.pose, home: homePlace, idle: idle)
    }

    // MARK: Intents

    /// The object a view is on; going to another one starts in orbit again.
    private static func looked(_ place: Place) -> Star.ID? {
        switch place {
        case .roam: nil
        case .locked(let id, _), .system(let id, _, _): id
        }
    }

    /// Back to orbiting, facing what is circled.
    private func orbit() {
        looking = false
        pan = .zero
        if case .locked(let id, var camera) = place, camera.gaze != nil {
            camera.gaze = nil
            place = .locked(id, camera)
        }
    }

    func look(around: Bool, at t: TimeInterval) {
        settle(t)
        if around { looking = true } else { orbit() }
    }

    /// Back to what warping to this object shows: square on, at its own distance, orbiting.
    func resetView(at t: TimeInterval) {
        settle(t)
        orbit()
        switch place {
        case .roam: return
        case .locked(let id, var camera):
            guard flight == nil else { return }
            camera.roll = 0
            camera.dist = clamped(arrival(at: id, camera.scale) ?? camera.dist, camera.scale)
            place = .locked(id, camera)
        case .system:
            if let planetView {
                showDaySide(of: planetView, at: t)
                planetZoom = openingZoom(of: planetView)
            } else {
                (tilt, spin, roll, zoom) = (0, 0, 0, 1)
            }
        }
        idleSince = t
    }

    /// Two fingers turned by `radians`, clockwise positive: the picture turns with them (#61).
    func twist(_ radians: Double, at t: TimeInterval) {
        settle(t)
        switch place {
        case .roam(var pose):
            facing = nil
            pose.roll -= radians
            place = .roam(pose)
        case .locked(let id, let camera):
            flight?.turn = nil
            place = .locked(id, camera.rolled(by: -radians))
        case .system:
            roll -= radians
            onDaySide = false
        }
    }

    /// A drag of dx, dy points on a screen whose shorter side is `side`.
    func drag(dx: Double, dy: Double, side: Double, at t: TimeInterval) {
        settle(t)
        switch place {
        case .roam(let pose):
            facing = nil
            place = .roam(pose.turned(dx: dx, dy: dy, side: side))
        case .locked(let id, let camera):
            flight?.turn = nil
            place = .locked(id, looking ? camera.looked(dx: dx, dy: dy, side: side) : camera.orbited(dx: dx, dy: dy))
        case .system where looking:
            pan += SIMD2(dx, dy)
        case .system:
            // Sideways yaws, vertical tilts, in the planet view as in the system.
            let angles = SystemAngles(tilt: tilt, spin: spin, roll: roll).turned(dx: dx, dy: dy)
            onDaySide = false
            turn(to: angles)
        }
    }

    /// `scale` is the pinch's magnification since it began.
    func pinch(_ scale: Double, at t: TimeInterval) {
        guard scale.isFinite, scale > 0 else { return } // fingers that start on one spot have no scale
        settle(t)
        switch place {
        case .roam(let pose): // walking on the train: the trip goes on from wherever the walk leads
            place = .roam(galaxy.walked(pose, by: scale / (pinchFrom ?? 1)))
            pinchFrom = scale
            wake()
        case .locked(let id, var camera):
            if pinchFrom == nil { pinchFrom = camera.dist; flight?.toDist = nil }
            camera.dist = clamped(pinchFrom! / pow(scale, camera.scale.zoomSpeed), camera.scale)
            place = .locked(id, camera)
        case .system:
            if planetView == nil {
                if pinchFrom == nil { pinchFrom = zoom }
                zoom = max(0.3, min(20, pinchFrom! * scale))
            } else {
                if pinchFrom == nil { pinchFrom = planetZoom }
                planetZoom = max(0.3, min(20, pinchFrom! * scale))
            }
        }
    }

    func pinchEnded() { pinchFrom = nil }

    /// Sets the locked view's camera distance, as the zoom slider does. Like a pinch, it ends a flight's zoom.
    func zoom(to dist: Double, at t: TimeInterval) {
        settle(t)
        guard case .locked(let id, var camera) = place else { return }
        flight?.toDist = nil
        camera.dist = clamped(dist, camera.scale)
        place = .locked(id, camera)
    }

    func prefer(trueScale on: Bool, at t: TimeInterval) {
        guard on != trueScale else { return } // unchanged at launch, so `-scale` stands
        trueScale = on
        setScale(on ? .real : .compressed, at: t)
    }

    /// The camera stays on the star it circles. Close to that star, it lands where the new scale fits the star's orbits,
    /// since the two scales' distances differ by powers of ten there. Elsewhere the zoom stays put, so what changes on
    /// screen is the scale itself. Inside a system it sets the scale the system and the way back use.
    func setScale(_ scale: Scale, at t: TimeInterval) {
        settle(t)
        flight = nil
        switch place {
        case .roam: break // free roam is true scale only
        case .locked(let id, var camera):
            let close = galaxy.star(id).map { galaxy.isClose(to: $0, camera) } ?? false
            camera.scale = scale
            camera.target = galaxy.place(of: id, scale) ?? .zero
            camera.dist = clamped(close ? arrival(at: id, scale) ?? camera.dist : camera.dist, scale)
            place = .locked(id, camera)
        case .system(let id, let planet, var camera):
            camera.scale = scale
            place = .system(id, planet: planet, camera: camera)
        }
    }

    func tap(at point: SIMD2<Double>, in viewport: Viewport, at t: TimeInterval) {
        guard !guiding else { return } // a stray tap would leave the guide's view
        asking = nil
        switch galaxy.tap(at: point, snapshot(at: t), viewport) {
        case .fly(let id):
            if let away = askingFirst(id, at: t) { asking = (id, away) } else { fly(to: id, at: t) }
        case .open(let id, let planet): open(id, planet: planet, at: t)
        case .openPlanet(let planet):
            openPlanetView(planet, at: t)
        case .select(let planet):
            selectedMoon = nil
            planetView = nil
            if case .system(let id, _, let camera) = place { place = .system(id, planet: planet, camera: camera) }
        case .selectMoon(let code): selectedMoon = code.flatMap { code in galaxy.moons.first { $0.code == code } }
        case .nothing: break
        }
    }

    /// A far star that was tapped, and how many parsecs off it is, until the viewer says whether to go there: it is easy
    /// to hit one by accident, and it is a long way back.
    private(set) var asking: (star: Star.ID, parsecs: Double)?
    /// Farther than this, a tapped star is asked about first: 100 light years, in parsecs.
    private static let farAway = 100 / 3.26156

    /// How far off a tapped star is when that is far enough to ask. Not the Sun or the star being circled, whose names are
    /// on the screen.
    private func askingFirst(_ id: Star.ID, at t: TimeInterval) -> Double? {
        if id == Self.home { return nil }
        if case .locked(id, _) = place { return nil }
        guard let there = galaxy.place(of: id, .real) else { return nil }
        let off = there - you(at: t), away = (off * off).sum().squareRoot() * Scale.parsecs
        return away > Self.farAway ? away : nil
    }

    func answer(go: Bool, at t: TimeInterval) {
        guard let star = asking?.star else { return }
        asking = nil
        if go { fly(to: star, at: t) }
    }

    /// Fly to a star in the galaxy and lock the view on it. From free roam the flight starts as a camera circling the
    /// point ahead of the eye, as far off as the star, so nothing jumps.
    func fly(to id: Star.ID, at t: TimeInterval) {
        // A galaxy has a shape only at true scale, so going to one leaves compressed scale; the next star returns to it.
        setScale(galaxy.star(id)?.kind == "galaxy" || trueScale ? .real : .compressed, at: t)
        settle(t)
        let camera = galaxyCamera(toward: id)
        guard let goal = galaxy.place(of: id, camera.scale) else { return }
        flight = Flight(start: t, from: camera.target, goal: goal, fromDist: camera.dist, toDist: arrival(at: id, camera.scale) ?? camera.dist)
        place = .locked(id, camera)
        clock.set(speed: Clock.defaultSpeed, at: t)
    }

    /// Where a plain start lands. The viewer did not go there, so it is left out of the recent locations.
    func start(at t: TimeInterval) {
        remembering = false
        open(Self.home, at: t)
        remembering = true
    }

    /// One level down from the open system: the planet close up on its day side, with its moons to zoom out to.
    func openPlanetView(_ planet: Planet.ID, at t: TimeInterval) {
        guard case .system(let id, _, let camera) = place, galaxy.opensPlanetView(star: id, planet: planet) else { return }
        selectedMoon = nil
        planetView = planet
        planetZoom = openingZoom(of: planet)
        systemAngles = SystemAngles(tilt: tilt, spin: spin, roll: roll)
        clock.set(speed: Clock.defaultSpeed, at: t)
        showDaySide(of: planet, at: t)
        place = .system(id, planet: planet, camera: camera)
    }

    private func turn(to angles: SystemAngles) { (tilt, spin, roll) = (angles.tilt, angles.spin, angles.roll) }

    private func showDaySide(of planet: Planet.ID, at t: TimeInterval) {
        let date = sunlight?.date(clock, at: t) ?? clock.jd(at: t)
        guard let angles = galaxy.daySide(of: planet, at: date) else { return }
        turn(to: angles)
        onDaySide = true
    }

    func open(_ id: Star.ID, planet: Planet.ID? = nil, at t: TimeInterval) {
        // A non-star has no system; fly to it and let the facts sheet say what it is.
        if galaxy.star(id)?.kind != "star" { return fly(to: id, at: t) }
        settle(t)
        selectedMoon = nil
        planetView = nil
        flight = nil
        if case .locked(id, _) = place {} else { clock.set(speed: Clock.defaultSpeed, at: t) }
        place = .system(id, planet: planet, camera: galaxyCamera(toward: id))
        tilt = 0
        spin = 0
        roll = 0
        zoom = 1
        planetZoom = 1
    }

    /// One step back: out of a planet view into its star's system, the planet still
    /// picked; out of a system into the locked view of its star; and for a star with
    /// no place in the galaxy, back to free roam.
    func back(at t: TimeInterval) {
        if case .planetViewToSystem = galaxy.backStep(snapshot(at: t)) {
            planetView = nil
            selectedMoon = nil
            turn(to: systemAngles ?? SystemAngles(tilt: 0, spin: 0)) // none when it landed straight in the planet's view
            idleSince = t
            return
        }
        guard case .system(let id, _, var camera) = place else { return }
        planetView = nil
        selectedMoon = nil
        flight = nil
        idleSince = t
        guard let at = galaxy.place(of: id, camera.scale) else {
            place = .roam(camera.scale == .real ? camera.pose : Camera.overview.pose) // a squeezed eye has no true place
            return
        }
        camera.target = at
        camera.dist = arrival(at: id, camera.scale) ?? camera.dist
        place = .locked(id, camera)
    }

    /// Leave the locked view for free roam with the eye exactly where the camera is, so nothing on screen moves. A squeezed
    /// view goes back to true scale first, since free roam has no other.
    func roam(at t: TimeInterval) {
        if case .locked(_, let camera) = place, camera.scale == .compressed { setScale(.real, at: t) }
        settle(t)
        guard case .locked(_, let camera) = place else { return }
        flight = nil
        place = .roam(camera.pose)
    }

    /// From search: fly there through the galaxy, or open the system straight away if it has no place in it.
    func visit(_ id: Star.ID, at t: TimeInterval) {
        overlay = nil
        if case .system = place { back(at: t) }
        guard galaxy.place(of: id, place.scale) != nil else { return open(id, at: t) }
        fly(to: id, at: t)
    }

    /// From the saved list: fly to the star as Search does, turning and zooming to the saved camera on the way. A saved
    /// planet's system, or a view at the other scale, is put in place as the flight lands.
    func go(to saved: SavedLocation, at t: TimeInterval) {
        if case .position(let view) = saved.view { go(to: view, at: t); return }
        guard let there = saved.place(in: galaxy) else { return }
        visit(saved.star, at: t)
        guard let start = flight?.start, case .locked(_, let camera) = place else { return land(saved) }
        if case .locked(_, let goal) = there, goal.scale == camera.scale {
            flight?.toDist = goal.dist
            flight?.turn = (SIMD3(camera.yaw, camera.pitch, camera.roll),
                            SIMD3(camera.yaw + remainder(goal.yaw - camera.yaw, 2 * .pi), goal.pitch,
                                  camera.roll + remainder(goal.roll - camera.roll, 2 * .pi)))
        } else {
            flight?.landing = saved
            let wait = reduceMotion ? 0 : Flight.duration
            Task { [weak self] in // land even if nothing is touched, unless another trip has begun
                try? await Task.sleep(for: .seconds(wait))
                if let self, flight?.start == start { settle(Date.timeIntervalSinceReferenceDate) }
            }
        }
    }

    /// Free roam exactly as a viewpoint has it, date and speed of time included. False, changing nothing, when this
    /// catalog has lost what it is measured from.
    @discardableResult func go(to view: Viewpoint, at t: TimeInterval) -> Bool {
        guard let pose = galaxy.pose(view) else { return false }
        overlay = nil
        planetView = nil
        selectedMoon = nil
        flight = nil
        facing = nil
        trip = .idle
        idleSince = t
        place = .roam(galaxy.anchored(pose))
        clock = view.clock(at: t)
        return true
    }

    func forget(_ object: SavedLocation.Object) { favorites.remove(object) }

    /// Hearts and pins together, newest first.
    var saved: [SavedLocation] { (favorites.found(in: galaxy) + pins.found(in: galaxy)).sorted { $0.created > $1.created } }
    /// Keeps exactly what you see now. False when there is nothing to keep.
    func pin(at t: TimeInterval) -> Bool {
        guard let view = viewpoint(at: t) else { return false }
        pins.toggle(SavedLocation(position: view, created: Date(timeIntervalSinceReferenceDate: t)))
        return true
    }

    // MARK: First launch and the guide

    enum Welcome: Equatable {
        /// Choosing the calm sky or the party one.
        case look
        /// The guide, at one of `Guide.cards`.
        case guide(Int)
        /// Where to find the guide, for someone who skipped it.
        case note
    }
    private(set) var welcome: Welcome?
    /// The look being tried on before one is chosen. Not kept, so quitting here asks again next time.
    var trying: Look?
    /// The guide is up, or the choice before it: the sky is live, and everything else waits.
    var guiding: Bool { welcome != nil && welcome != .note }
    /// The control the guide's card is about.
    var lit: Guide.Control? { if case .guide(let card) = welcome { Guide.cards[card].about } else { nil } }
    /// Puts everything back as it was when the guide opened.
    private var leaveGuide: (() -> Void)?
    private(set) var firstGuide = false

    /// A new person's first sight: the opening view, and the choice of sky over it.
    func greet(at t: TimeInterval) {
        overlay = nil
        if let view = galaxy.opening(at: clock.jd(at: t)) { go(to: view, at: t) }
        firstGuide = true
        welcome = .look
    }

    func openGuide(at t: TimeInterval) {
        overlay = nil
        settle(t)
        let was = (place, planetView, selectedMoon, flight, clock), angles = (tilt, spin, roll, zoom, planetZoom, systemAngles)
        leaveGuide = { [unowned self] in
            remembering = false
            trip = .idle
            facing = nil
            place = was.0
            (planetView, selectedMoon, flight, clock) = (was.1, was.2, was.3, was.4)
            (tilt, spin, roll, zoom, planetZoom, systemAngles) = angles
            remembering = true
        }
        turnGuide(to: 0, at: t)
    }

    /// Shows a card over the view it is about: free roam, home's system for the clock and what is beside it, or home itself for its heart.
    func turnGuide(to card: Int, at t: TimeInterval) {
        guard Guide.cards.indices.contains(card) else { return closeGuide(skipped: false) }
        welcome = .guide(card)
        let about = Guide.cards[card].about
        if [.time, .tools, .saved].contains(about) {
            if case .system(Self.home, _, _) = place, planetView == nil {} else { start(at: t) }
            if about == .saved {
                remembering = false
                back(at: t)
                remembering = true
            }
        } else if case .roam = place {} else if let view = galaxy.opening(at: clock.jd(at: t)) {
            go(to: view, at: t)
        }
    }

    /// The card before, or from a first launch's first card the choice of sky, on the one chosen.
    func turnGuideBack(from card: Int, at t: TimeInterval) {
        if card > 0 { return turnGuide(to: card - 1, at: t) }
        trying = effects.isEmpty ? .calm : .party
        greet(at: t)
    }

    func closeGuide(skipped: Bool) {
        leaveGuide?()
        leaveGuide = nil
        welcome = skipped && firstGuide ? .note : nil
        firstGuide = false
    }

    func putAwayNote() { if welcome == .note { welcome = nil } }

    /// What a link opened, until the viewer saves it or puts it away.
    private(set) var shared: SavedLocation?
    /// A link was opened that holds nothing this app can show.
    private(set) var badLink = false
    /// Goes where a friend's link says. Nothing is kept unless the viewer saves it.
    func open(link: URL, at t: TimeInterval) {
        if link.host() == "welcome" { return greet(at: t) } // othersuns://welcome, to see the first launch again
        putAwayLink()
        guard let sent = SavedLocation(link: link, created: Date(timeIntervalSinceReferenceDate: t)), sent.place(in: galaxy) != nil,
              isNamedRight(sent) else {
            overlay = nil // which would cover the news
            badLink = true
            return
        }
        go(to: sent, at: t)
        shared = sent
    }
    /// A moon is found by its code, so a link could call it anything.
    private func isNamedRight(_ saved: SavedLocation) -> Bool {
        guard case .moon(let name, let code, _, _) = saved.object else { return true }
        return galaxy.moons.contains { $0.code == code && $0.name == name }
    }
    /// A heart kept already is left as it is.
    func keepShared() {
        if let shared {
            if case .position = shared.view { pins.toggle(shared) } else if !favorites.contains(shared.object) { favorites.toggle(shared) }
        }
        putAwayLink()
    }
    func putAwayLink() { shared = nil; badLink = false }

    func unpin(_ object: SavedLocation.Object) { pins.remove(object) }
    func rename(_ object: SavedLocation.Object, to name: String) { pins.rename(object, to: name) }

    /// A list row's heart: keep that row's place, or forget it.
    func toggle(_ saved: SavedLocation) { favorites.toggle(saved) }

    /// From a list: leave for free roam, turn toward the place and set off at a speed that gets there soon.
    func fly(toward saved: SavedLocation, at t: TimeInterval) {
        overlay = nil
        while case .system = place { back(at: t) }
        roam(at: t)
        head(to: saved, at: t)
        guard case .roam(let pose) = place, let there = trip.destination else { return }
        trip = trip.lever(Lever.comfortable(over: there.left(from: pose)))
        wake()
    }

    /// The heart left of a name (#55): keep the object that name names — the panel title's moon, planet,
    /// star or non-star, or the circled star on the sky — with where the viewer is now, or forget it.
    /// The save built from here must be for that same object; if the two ever disagree, keep nothing
    /// rather than the wrong object.
    func toggleSaved(at t: TimeInterval) {
        let snap = snapshot(at: t)
        guard let here = SavedLocation(snap, moon: selectedMoon,
                                       created: Date(timeIntervalSinceReferenceDate: t)) else { return }
        var named = galaxy.titleObject(snap, moon: selectedMoon)
        if named == nil, case .locked(let id, _) = snap.place { named = .star(id) }
        guard here.object == named else { return }
        favorites.toggle(here)
    }

    // MARK: Navigate

    /// The speed lever, at a position from -1, full backwards, through 0 at the center, to 1.
    func setLever(_ position: Double, at t: TimeInterval) {
        settle(t)
        trip = trip.lever(Lever.speed(at: position))
        wake()
    }

    /// Head for a saved location, turning to face it, or with nil for nowhere: the lever then moves the way you face.
    func head(to saved: SavedLocation?, at t: TimeInterval) {
        settle(t)
        guard case .roam(let pose) = place else { return }
        let destination = saved.flatMap { Destination($0, in: galaxy) }
        trip = trip.heading(to: destination)
        if let destination { turn(pose, toward: destination.goal, at: t) }
        wake()
    }

    /// Stop here: a halt in half a second, the lever sliding to center zero; with a destination, its speed is kept
    /// for Resume.
    func stopHere(at t: TimeInterval) {
        settle(t)
        guard case .roam(let pose) = place else { return }
        trip = trip.stopHere(at: pose)
        wake()
    }

    /// Resume trip: turn back toward the destination, at the speed the lever had.
    func resume(at t: TimeInterval) {
        settle(t)
        guard case .roam(let pose) = place, let goal = trip.destination?.goal else { return }
        trip = trip.resumed
        turn(pose, toward: goal, at: t)
        wake()
    }

    /// Cancel trip: free roam right where the eye is, with the lever at center zero.
    func cancelTrip(at t: TimeInterval) {
        settle(t)
        trip = .idle
    }

    func togglePlay(at t: TimeInterval) { clock.set(playing: !clock.playing, at: t) }
    func setSpeed(_ speed: Double, at t: TimeInterval) { clock.set(speed: speed, at: t) }
    /// Today: the simulated date back to now, speed and play state left alone.
    func today(at t: TimeInterval) { clock.setNow(at: t) }

    // MARK: Motion

    private func progress(_ f: Flight, _ t: TimeInterval) -> Double { reduceMotion ? 1 : (t - f.start) / Flight.duration }

    /// The place at time t: free roam follows its trip, and a locked view follows its flight and drifts round its star.
    private func place(at t: TimeInterval) -> Place {
        if case .roam(let pose) = place { return .roam(roamed(pose, at: t).pose) }
        guard case .locked(let id, var c) = place else { return place }
        if let f = flight {
            let done = progress(f, t)
            let pose = flightPose(from: f.from, to: f.goal, fromDist: f.fromDist, toDist: f.toDist ?? c.dist, done: done, scale: c.scale)
            c.target = pose.target
            if f.toDist != nil { c.dist = pose.dist } // once the viewer zooms, the distance is theirs
            if let turn = f.turn {
                let angles = turn.from + (turn.to - turn.from) * glide(done)
                c.yaw = angles.x
                c.pitch = angles.y
                c.roll = angles.z
            }
        }
        if !reduceMotion, !looking { c.yaw += max(0, t - idleSince - driftDelay) * driftRate }
        return .locked(id, c)
    }

    /// Puts the viewer exactly at a saved place: a saved moon in its planet's view with the moon picked, a saved
    /// planet of the Sun in its planet view, the rest as before, at the saved tilt, spin and zoom (#52). A planet
    /// nobody has turned, as from Search, is shown on its day side.
    private func land(_ saved: SavedLocation) {
        guard let landing = saved.landing(in: galaxy) else { return }
        planetView = landing.planetView
        selectedMoon = landing.selectedMoon.flatMap { code in galaxy.moons.first { $0.code == code } }
        tilt = landing.tilt
        spin = landing.spin
        roll = landing.roll
        zoom = planetView == nil ? landing.zoom : 1
        planetZoom = landing.zoom
        systemAngles = nil
        place = landing.place
        if let planetView, landing.showsDaySide {
            showDaySide(of: planetView, at: Date.timeIntervalSinceReferenceDate)
        }
    }

    /// The galaxy camera now: the locked view's, or in free roam one circling the point ahead of the eye as far off as
    /// the star, which sees just what the eye sees.
    private func galaxyCamera(toward id: Star.ID) -> Camera {
        switch place {
        case .roam(let pose):
            let at = galaxy.place(of: id, .real) ?? pose.position + pose.forward
            var camera = Camera(pose, dist: max(Scale.real.zoomRange.lowerBound, (pose.off(to: at) * pose.off(to: at)).sum().squareRoot()))
            if !trueScale, galaxy.star(id)?.kind != "galaxy", let squeezed = galaxy.place(of: id, .compressed) {
                camera.scale = .compressed
                camera.target = squeezed
                camera.dist = clamped(arrival(at: id, .compressed) ?? camera.dist, .compressed)
            }
            return camera
        case .locked(_, let camera), .system(_, _, let camera): return camera
        }
    }

    private func clamped(_ dist: Double, _ scale: Scale) -> Double {
        max(scale.zoomRange.lowerBound, min(scale.zoomRange.upperBound, dist))
    }

    /// Where a flight to the star ends: its widest orbit fitted on screen, or nil when there is nothing to fit.
    private func arrival(at id: Star.ID, _ scale: Scale) -> Double? {
        galaxy.star(id).flatMap(scale.arrival(at:))
    }

    /// The free roam eye at time t: carried on by the trip since it was written down, and turning toward a destination.
    private func roamed(_ pose: Pose, at t: TimeInterval) -> (pose: Pose, trip: Trip) {
        var now = trip.advance(pose, by: max(0, t - idleSince))
        if let facing {
            let angles = facing.from + (facing.to - facing.from) * glide(reduceMotion ? 1 : (t - facing.start) / Self.turn)
            now.pose.yaw = angles.x
            now.pose.pitch = angles.y
            now.pose.roll = angles.z
        }
        // A speed that is not a number would trap the tapes too.
        if !now.pose.isFinite || !now.trip.speed.isFinite { return (replacing(now.pose, with: pose, from: "trip"), .idle) }
        return now
    }

    /// The last good pose, in place of one that is not all numbers. The first of each launch is reported, with the
    /// call stack, since what makes one is still unknown (Sentry OTHER-SUNS-IOS-3).
    private func replacing(_ bad: Pose, with good: Pose, from source: String) -> Pose {
        if !reportedBadPose {
            reportedBadPose = true
            SentrySDK.capture(message: "Free roam pose is not a number") { scope in
                scope.setExtra(value: "\(source): \(bad) trip \(self.trip) pinch \(String(describing: self.pinchFrom))", key: "pose")
            }
        }
        return good
    }

    /// Starts turning the free roam eye to face a point, the short way round.
    private func turn(_ pose: Pose, toward point: SIMD3<Double>, at t: TimeInterval) {
        turn(from: pose, to: pose.facing(point), at: t)
    }

    private func turn(from: Pose, to: Pose, at t: TimeInterval) {
        facing = (t, SIMD3(from.yaw, from.pitch, from.roll),
                  SIMD3(from.yaw + remainder(to.yaw - from.yaw, 2 * .pi), to.pitch, from.roll + remainder(to.roll - from.roll, 2 * .pi)))
    }

    /// Settles at each moment the trip changes by itself, arriving or coming to a halt, until nothing more is due.
    private func wake() {
        waking?.cancel()
        waking = Task { [weak self] in
            while let wait = self?.untilChange(at: Date.timeIntervalSinceReferenceDate) {
                try? await Task.sleep(for: .seconds(wait + 0.001))
                guard !Task.isCancelled, let self else { return }
                settle(Date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func untilChange(at t: TimeInterval) -> Double? {
        guard case .roam(let pose) = place else { return nil }
        let now = roamed(pose, at: t)
        if case .arrived = now.trip { return 0 } // a trip begun where it ends has nothing to wait for, but has yet to land
        return now.trip.untilChange(from: now.pose)
    }

    /// Writes the moving camera down at time t, before a touch changes it.
    private func settle(_ t: TimeInterval) {
        if case .roam(let pose) = place {
            let now = roamed(pose, at: t)
            place = .roam(galaxy.anchored(now.pose))
            trip = now.trip
            if let start = facing?.start, t - start >= Self.turn { facing = nil }
            // Arrived, slow and at the saved view's distance: Warp turns to that view and locks on its star from here.
            if case .arrived(let there) = trip {
                trip = .idle
                idleSince = t
                go(to: there.saved, at: t)
                // At a pin the eye is there already, and turns to the view that was kept.
                if case .position = there.saved.view, case .roam(let pose) = place { turn(from: now.pose, to: pose, at: t) }
                return
            }
        } else {
            place = place(at: t)
        }
        idleSince = t
        if let f = flight, progress(f, t) >= 1 {
            flight = nil
            if let landing = f.landing { land(landing) }
        }
    }
}
