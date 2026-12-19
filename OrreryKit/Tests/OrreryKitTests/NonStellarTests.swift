import Foundation
import Testing
@testable import OrreryKit

// #49: a few rows of the bright-star catalog are not stars at all. Built from the real CSV rows
// (`catalog` and `starsCSV` are the real files, loaded in WebParityTests).

@Test func ngc2808IsAGlobularClusterAndItsFactsSaySo() {
    let ngc = star("NGC 2808")
    #expect(ngc.kind == "globular cluster")
    let facts = Facts.of(ngc, year: 2026).joined(separator: " ")
    #expect(!facts.lowercased().contains("yellow"))
    #expect(!facts.lowercased().contains("planets"))
    #expect(facts.contains("globular cluster") && facts.contains("Carina"))
}

@Test func aStarWithNoKnownSpectralTypeGetsNoStarTypeSentence() {
    // HD 5273's real row has spectral "~": its kind is star, but no temperature may be invented for it.
    let hd = star("HD 5273")
    #expect(hd.kind == "star" && hd.spectral == "~" && hd.teff == nil)
    let facts = Facts.of(hd, year: 2026)
    #expect(facts.count == 2) // distance, then planets; no kind sentence between them
    #expect(!facts.joined().lowercased().contains("yellow"))
}

@Test func everyNonStarHasASourceLineInTheAuditNote() throws {
    let note = try String(contentsOf: repo.appending(path: "docs/non-stellar-objects.md"), encoding: .utf8)
    let nonStars = catalog.stars.filter { $0.kind != "star" }
    #expect(nonStars.map(\.name).sorted() == ["47 Tuc Cluster", "Andromeda", "M 67", "NGC 2281", "NGC 2808"])
    for s in nonStars {
        #expect(note.split(separator: "\n").contains { $0.contains(s.name) && $0.contains("http") },
                "\(s.name) has no source line in docs/non-stellar-objects.md")
    }
}

@Test func theCatalogParsesWithTheKindColumn() {
    #expect(starsCSV.split(separator: "\n").first == "name,ra,dec,distance,spectral,vmag,kind,con")
    #expect(star("Sirius").kind == "star" && star("Sirius").constellation == "CMa")
    let andromeda = star("Andromeda")
    #expect(andromeda.kind == "galaxy" && andromeda.distance == 780_000)
    // An old CSV without the kind (or con) column still loads, as stars.
    let old = Catalog.otherStars(near: [], csv: "name,ra,dec,distance,spectral,vmag\nOld Row,10,20,50,~,4.5\n")
    #expect(old.count == 1 && old[0].kind == "star" && old[0].teff == nil)
}

@Test func aNonStarHasNoSystemToOpen() {
    let cluster = Star(name: "NGC 2808", distance: 8928.57, ra: 138.01292, dec: -64.8635, teff: nil, radius: nil,
                       mass: nil, spectral: "~", vmag: 0, constellation: "Car", kind: "globular cluster", planets: [])
    let g = Galaxy(Catalog(stars: [.sun, cluster]))
    let camera = Camera(yaw: 0.6, pitch: 0.35, dist: 8, target: cluster.place(.compressed)!, scale: .compressed)
    let s = snap(.locked("NGC 2808", camera))
    #expect(g.openLabel(s, phone) == nil) // no "Tap to open"
    #expect(g.tap(at: screen(cluster, camera), s, phone) == .nothing) // and tapping it opens nothing
}
