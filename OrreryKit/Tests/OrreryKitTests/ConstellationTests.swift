import Testing
@testable import OrreryKit

// tools/build-constellations.py tags both CSVs with a trailing `con` column; `catalog` is the real files.

@Test func everyCatalogStarCarriesItsConstellation() {
    let constellation = Dictionary(catalog.stars.map { ($0.name, $0.constellation) }, uniquingKeysWith: { a, _ in a })
    #expect(constellation["Sun"] == .some(nil))
    #expect(constellation["Polaris"] == "UMi" && constellation["Sirius"] == "CMa" && constellation["Betelgeuse"] == "Ori")
    #expect(constellation["Proxima Cen"] == "Cen" && constellation["Kepler-186"] == "Cyg" && constellation["Kepler-90"] == "Dra")
    #expect(catalog.stars.dropFirst().filter { ($0.constellation?.count ?? 0) != 3 }.map(\.name) == [])
}

@Test func aCatalogWithoutTheConstellationColumnStillLoads() {
    let stars = Catalog.otherStars(near: [], csv: "name,ra,dec,distance,spectral,vmag\nOld Row,10,20,50,G5III,4.5\n")
    #expect(stars.count == 1 && stars[0].vmag == 4.5 && stars[0].constellation == nil)
    let hosts = Catalog.hosts(csv: "pl_name,hostname,ra,dec\n\"X b\",\"X\",10,20\n")
    #expect(hosts.count == 1 && hosts[0].constellation == nil)
}
