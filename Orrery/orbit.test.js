const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const O = require('./orbit.js');

// Header and rows copied verbatim from the NASA Exoplanet Archive TAP response.
const header = 'pl_name,hostname,pl_orbper,pl_orbsmax,pl_orbeccen,pl_orbincl,pl_orblper,pl_orbtper,pl_tranmid,pl_rade,pl_eqt,sy_dist,ra,dec,st_teff,st_rad,st_mass,disc_year,discoverymethod';
const hd80606 = '"HD 80606 b","HD 80606",111.43676500000,0.4603000000,0.931830,89.24000,-58.8870,2458882.34400000,2458888.07466000,11.56766808,405.00,66.47110000,140.6569501,50.6037764,5565.00,1.050000,1.050000,2001,"Radial Velocity"';
const wasp12 = '"WASP-12 b","WASP-12",1.09141890100,0.0234000000,0.044700,81.80000,272.7000,,2457607.51930500,22.02564708,2601.00,427.24600000,97.6366450,29.6722662,6265.00,1.690000,1.325000,2008,"Transit"';
const load = (...rows) => O.load([header, ...rows].join('\n') + '\n');
const orbitOf = row => { const s = load(row)[0]; return O.orbit(s.planets[0], s.mass); };
const radius = (o, jd) => Math.hypot(...O.position(o, jd));

test('parses quoted and empty fields', () => {
  const [star] = load(wasp12);
  assert.equal(star.name, 'WASP-12');
  assert.equal(star.distance, 427.246);
  assert.equal(star.planets[0].periastronTime, null);
  assert.equal(star.planets[0].method, 'Transit');
});

test('groups planets by host', () => {
  const stars = load(hd80606, wasp12, wasp12.replace('WASP-12 b', 'WASP-12 c'));
  assert.deepEqual(stars.map(s => [s.name, s.planets.length]), [['HD 80606', 1], ['WASP-12', 2]]);
});

test('eccentric orbit runs from periastron to apastron', () => {
  const o = orbitOf(hd80606);
  assert.ok(Math.abs(radius(o, 2458882.344) - 0.4603 * (1 - 0.93183)) < 1e-6);
  assert.ok(Math.abs(radius(o, 2458882.344 + 111.436765 / 2) - 0.4603 * (1 + 0.93183)) < 1e-6);
});

// The archive publishes both epochs for HD 80606 b, so they must agree.
test('transit epoch alone recovers the published periastron time', () => {
  const o = orbitOf(hd80606.replace('2458882.34400000', ''));
  assert.equal(o.phaseKnown, true);
  assert.ok(Math.abs(o.periastronTime - 2458882.344) < 0.05);
});

test('Kepler solver converges at extreme eccentricity', () => {
  for (const e of [0, 0.5, 0.97, 0.999])
    for (let m = -6; m <= 6; m += 0.37) {
      const E = O.eccentricAnomaly(m, e);
      assert.ok(Math.abs(Math.sin(E - e * Math.sin(E) - m)) < 1e-9, `e=${e} m=${m}`);
    }
});

test("missing axis comes from Kepler's third law", () => {
  assert.ok(Math.abs(orbitOf(hd80606.replace('0.4603000000', '')).axis - 0.4603) < 0.01);
});

test('no period and no axis means no orbit', () => {
  assert.equal(orbitOf(hd80606.replace('111.43676500000,0.4603000000', ',')), null);
});

test('bundled snapshot loads every planet', () => {
  const csv = fs.readFileSync(__dirname + '/planets.csv', 'utf8');
  const stars = O.load(csv);
  assert.equal(stars.reduce((n, s) => n + s.planets.length, 0), csv.trim().split('\n').length - 1);
  assert.ok(stars.length > 4000);
});

// Rows as the archive sends them: the same host's planets under two catalog names.
const koi351b = '"KOI-351 b","KOI-351",7.00815100000,,,89.40000,,,2454965.64000000,1.31000000,,848.25300000,284.4335008,49.3051611,6015.00,1.200000,1.130000,2013,"Transit"';
const kepler90i = koi351b.replace('"KOI-351 b"', '"Kepler-90 i"');

test('KOI-351 is shown as Kepler-90', () => {
  const [star] = load(koi351b, kepler90i);
  assert.equal(star.name, 'Kepler-90');
  assert.deepEqual(star.planets.map(p => p.name), ['Kepler-90 b', 'Kepler-90 i']);
});

test('planet labels are the letter, or the full name without one', () => {
  assert.equal(O.shortName('HD 145675 c'), 'c');
  assert.equal(O.shortName('TOI-1233.01'), 'TOI-1233.01');
});

const shared = { mode: 'g', yaw: -2.417, pitch: 0.35, dist: 8, zoom: 1, tilt: 0, jd: 2461389.123, speed: -0.42, trueScale: false, width: 1280, height: 800, star: 'Kepler-90' };

test('a shared view survives the round trip', () => {
  assert.deepEqual(O.decodeView(O.encodeView(shared)), shared);
  assert.deepEqual(O.decodeView(O.encodeView({ ...shared, mode: 's', trueScale: true, star: '' })), { ...shared, mode: 's', trueScale: true, star: '' });
});

test('a shared link uses only characters an artifact address can carry', () => {
  assert.match(O.encodeView(shared), /^[A-Za-z0-9-]+$/);
});

test('a damaged or unrelated address is not a view', () => {
  for (const bad of ['', 'all', 's-Kepler-90', 'view-g-1-2', O.encodeView(shared).replace('view-g', 'view-x'), O.encodeView(shared).replace('-8000-', '-abc-')])
    assert.equal(O.decodeView(bad), null, bad);
});

test('a flight starts slowly, peaks midway, and brakes into its target', () => {
  assert.equal(O.glide(-1), 0);
  assert.equal(O.glide(0), 0);
  assert.equal(O.glide(0.5), 0.5);
  assert.equal(O.glide(1), 1);
  assert.equal(O.glide(2), 1);
  const step = p => O.glide(p + 0.1) - O.glide(p);
  assert.ok(step(0) < step(0.2) && step(0.2) < step(0.4));
  assert.ok(step(0.5) > step(0.7) && step(0.7) > step(0.9));
});

const J2000 = 2451545.0;

test('the Sun has eight planets and Earth is where it was on 1 January 2000', () => {
  const sun = O.sun();
  assert.equal(sun.name, 'Sun');
  assert.equal(sun.distance, 0);
  assert.equal(sun.planets.length, 8);
  const [x, y] = O.position(O.orbit(sun.planets[2], sun.mass), J2000);
  assert.equal(sun.planets[2].name, 'Earth');
  assert.ok(Math.abs(Math.atan2(y, x) * 180 / Math.PI - 100.4) < 0.3); // heliocentric longitude
});

test('a star has a planet in its habitable zone, none, or no way to tell', () => {
  assert.equal(O.hasZonePlanet(O.sun()), true);
  assert.equal(O.hasZonePlanet(load(hd80606)[0]), false);
  assert.equal(O.hasZonePlanet(load(hd80606.replace('1.050000,1.050000', ',1.050000'))[0]), null);
});

test('a shared view remembers the highlighted planet', () => {
  const picked = { ...shared, mode: 's', pick: 3 };
  assert.deepEqual(O.decodeView(O.encodeView(picked)), picked);
});

test("the Sun's planets leave Earth's orbital plane by their real tilts", () => {
  const sun = O.sun();
  const steepest = name => {
    const o = O.orbit(sun.planets.find(p => p.name === name), sun.mass);
    let max = 0;
    for (let E = 0; E < 2 * Math.PI; E += 0.01) {
      const [x, y, z] = O.point(o, E);
      max = Math.max(max, Math.asin(Math.abs(z) / Math.hypot(x, y, z)) * 180 / Math.PI);
    }
    return max;
  };
  assert.ok(Math.abs(steepest('Mercury') - 7.0) < 0.05);
  assert.ok(Math.abs(steepest('Venus') - 3.39) < 0.05);
  assert.equal(steepest('Earth'), 0);
});

test('Mercury crosses northward where JPL puts its ascending node', () => {
  const sun = O.sun(), o = O.orbit(sun.planets[0], sun.mass);
  let before = O.point(o, 0);
  for (let E = 0.001; E < 7; E += 0.001) {
    const now = O.point(o, E);
    if (before[2] < 0 && now[2] >= 0) return assert.ok(Math.abs(Math.atan2(now[1], now[0]) * 180 / Math.PI - 48.33) < 0.1);
    before = now;
  }
  assert.fail('never crossed');
});

test("other stars' orbits stay flat: their relative tilts are not known", () => {
  assert.equal(O.point(orbitOf(hd80606), 1)[2], 0);
});

const AU_ARRIVAL = 4.4e-7; // camera distance that fits a 1 AU orbit at true scale

test('a shared view keeps a camera distance far below one unit', () => {
  const back = O.decodeView(O.encodeView({ ...shared, dist: AU_ARRIVAL, trueScale: true }));
  assert.ok(Math.abs(back.dist / AU_ARRIVAL - 1) < 0.01);
});

test('a true-scale flight keeps its destination in sight and lands on it', () => {
  const from = [0, 0, 0], goal = [20, 5, -20];
  for (let done = 0; done < 1; done += 0.005) {
    const { at, dist } = O.pose(from, goal, 70, AU_ARRIVAL, done, true);
    assert.ok(Math.hypot(...goal.map((v, i) => v - at[i])) <= 0.53 * dist, `off screen at ${done}`); // screen edge
  }
  const end = O.pose(from, goal, 70, AU_ARRIVAL, 1, true);
  assert.deepEqual(end.at, goal);
  assert.ok(Math.abs(end.dist / AU_ARRIVAL - 1) < 1e-6);
});

test('a compressed flight moves and zooms together', () => {
  assert.deepEqual(O.pose([0, 0, 0], [10, 0, 0], 70, 8, 0.5, false), { at: [5, 0, 0], dist: 39 });
});
test('a length reads in light years, or in AU when it is small', () => {
  assert.equal(O.lengthText(100), '330 light years');
  assert.equal(O.lengthText(4600), '15,000 light years');
  assert.equal(O.lengthText(0.5), '1.6 light years');
  assert.equal(O.lengthText(1 / 206265), '1 AU');
  assert.equal(O.lengthText(30 / 206265), '30 AU');
});
const catalog = [
  'name,ra,dec,distance,spectral',
  'Sirius,101.28716,-16.71612,2.64,A1V+DA',
  'Host twin,10.001,20.001,30,G5III', // the same star as the host at 10, 20
  'HD 9,200,-5,,K0III',
].join('\n');

test('catalog stars are added without planets, unless they already host some', () => {
  const added = O.otherStars([{ ra: 10, dec: 20 }], catalog);
  assert.deepEqual(added.map(s => s.name), ['Sirius', 'HD 9']);
  assert.deepEqual(added[0].planets, []);
  assert.equal(added[0].distance, 2.64);
  assert.equal(added[1].distance, null);
  assert.ok(added[0].teff > added[1].teff); // hot A is bluer than cool K
});

test('a star with no planets has none in its habitable zone', () => {
  assert.equal(O.hasZonePlanet({ planets: [] }), false);
});

test('the galaxy can show all stars, only planet hosts, or only the rest', () => {
  const host = { planets: [{}] }, bare = { planets: [] };
  assert.deepEqual([host, bare].map(x => O.shows(x, 'all')), [true, true]);
  assert.deepEqual([host, bare].map(x => O.shows(x, 'planets')), [true, false]);
  assert.deepEqual([host, bare].map(x => O.shows(x, 'bare')), [false, true]);
});

test('a shared view keeps the star filter and the color overlay, and old links still open', () => {
  const back = O.decodeView(O.encodeView({ ...shared, show: 'bare', tint: true, pick: 2 }));
  assert.deepEqual([back.show, back.tint, back.pick, back.star], ['bare', true, 2, shared.star]);
  const plain = O.decodeView(O.encodeView(shared));
  assert.deepEqual([plain.show, plain.tint], [undefined, undefined]);
});

test('no two elements on the page share an id', () => {
  const html = require('node:fs').readFileSync(__dirname + '/index.html', 'utf8');
  const ids = [...html.matchAll(/<[a-z][^>]*?\sid="([^"]+)"/g)].map(m => m[1]);
  assert.deepEqual(ids.filter((id, i) => ids.indexOf(id) !== i), []);
});

test('a tap is measured to the orbit line itself, between its points too', () => {
  const square = [[0, 0], [10, 0], [10, 10], [0, 10], [0, 0]];
  assert.equal(O.pathDistance(square, 5, -3), 3);
  assert.equal(O.pathDistance(square, 13, 14), 5);
  assert.equal(O.pathDistance(square, 5, 5), 5);
  assert.equal(O.pathDistance([[2, 2], [2, 2]], 5, 6), 5);
});

test('flying close past a star fades its orbits in, then out as the camera goes by', () => {
  assert.equal(O.flyby(1.9, 1.7), 0); // a neighbour, like Proxima seen from near the Sun
  assert.ok(Math.abs(O.flyby(1.35, 1.35) - 0.5) < 1e-9);
  assert.equal(O.flyby(1.1, 1), 1);
  assert.ok(Math.abs(O.flyby(0.4, 0.35) - 0.5) < 1e-9);
  assert.equal(O.flyby(2, 0.1), 0); // alongside or behind the camera
});

test('the trailing constellation column leaves both catalogs parsing as before', () => {
  const read = name => fs.readFileSync(__dirname + '/' + name, 'utf8');
  const codes = new Set(JSON.parse(read('constellations.json')).map(c => c.code));
  assert.equal(codes.size, 88);
  for (const name of ['planets.csv', 'stars.csv']) {
    const [head, ...lines] = read(name).trim().split('\n');
    assert.ok(head.endsWith(',con'));
    assert.deepEqual(lines.filter(line => !codes.has(line.slice(line.lastIndexOf(',') + 1))), []);
  }
  const proxima = O.load(read('planets.csv')).find(s => s.name === 'Proxima Cen');
  assert.equal(proxima.planets.at(-1).method, 'Radial Velocity');
  const sirius = O.otherStars([], read('stars.csv')).find(s => s.name === 'Sirius');
  assert.deepEqual([sirius.distance, sirius.spectral], [2.64, 'A0mA1Va']);
});

test('Andromeda\'s satellites are catalog galaxies findable by each of their names', () => {
  const read = name => fs.readFileSync(__dirname + '/' + name, 'utf8');
  const bare = O.otherStars([], read('stars.csv'));
  const m32 = bare.find(s => s.name === 'M32'), m110 = bare.find(s => s.name === 'M110');
  assert.deepEqual([m32.kind, m32.distance, m32.aliases],
    ['galaxy', 763000, ['M 32', 'Messier 32', 'NGC 221']]);
  assert.deepEqual([m110.kind, m110.distance, m110.aliases],
    ['galaxy', 825000, ['M 110', 'Messier 110', 'NGC 205']]);
});

test('a save shared from the app is read, and a damaged one is not', () => {
  // The same links as in ViewpointTests.swift.
  const link = 'eyJuYW1lIjoiQ2Fmw6kgYXQgZHVzayDwn4ySIiwidmlldyI6eyJhbmNob3IiOnsic3RhciI6IlRSQVBQSVNULTEifSwiZGF5c1BlclNlY29uZCI6MC41LCJqZCI6MjQ2MTI2NS4yNSwib2Zmc2V0S20iOlswLDAsLTMwMDAwMDAwMDBdLCJwaXRjaCI6MC4yNSwicGxheWluZyI6ZmFsc2UsInJvbGwiOjAuNSwidmVyc2lvbiI6MSwieWF3IjotMC4yNX19';
  const pin = O.decodeShared(link);
  assert.deepEqual([pin.name, pin.star, pin.jd], ['Café at dusk 🌒', 'TRAPPIST-1', 2461265.25]);
  assert.ok(Math.abs(pin.au - 20.05) < 0.01);
  assert.deepEqual(O.decodeShared('eyJoZWFydCI6eyJwbGFuZXQiOnsibmFtZSI6IlNhdHVybiIsInN0YXIiOiJTdW4iLCJ0aWx0IjowLjUsInpvb20iOjF9fSwibmFtZSI6IlNhdHVybiIsInNjYWxlIjoicmVhbCIsInNwaW4iOjAuMjV9'), { name: 'Saturn', of: 'Planet of the Sun' });
  for (const bad of ['', link.slice(0, 90), 'e30', 'bnVsbA', link + '"><script>']) assert.equal(O.decodeShared(bad), null);
});
