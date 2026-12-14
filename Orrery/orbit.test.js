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
