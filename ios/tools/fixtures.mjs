// Dumps what the web app computes, so the Swift port can be checked against it.
// Run from anywhere: node ios/tools/fixtures.mjs > ios/OrreryKit/Tests/OrreryKitTests/web.json
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';

const orrery = new URL('../../Orrery/', import.meta.url);
const O = createRequire(import.meta.url)(new URL('orbit.js', orrery).pathname);
const read = name => readFileSync(new URL(name, orrery), 'utf8');

// place(), project(), colorOf(), meter() and the scale constants live in the page, so lift their source out of it.
const html = read('index.html');
const lift = name => html.match(new RegExp(`function ${name}\\(.*?\\n}\\n`, 's'))[0];
const liftConst = name => html.match(new RegExp(`const ${name} = .*\\n`))[0];
// drawFocus() sizes the circled star's orbits and fades them in; lift those two expressions, and a galaxy dot's size.
const focusSource = lift('drawFocus');
const orbitRadius = focusSource.match(/const R = (.*);\n/)[1];
const orbitAlpha = focusSource.match(/g\.globalAlpha = (Math\.max\(0, Math\.min\(1, trueScale.*\));\n/)[1];
const dotSize = html.match(/const size = (trueScale \?.*);\n/)[1];
const page = new Function('O', 'cam', 'size', 'trueScale', '$', 'view', 'shown', `
  let W = size[0], H = size[1];
  ${liftConst('PARSECS')}${liftConst('AU')}${liftConst('reach')}${liftConst('arrival')}${liftConst('zoomRange')}
  ${lift('place')}${lift('project')}${lift('colorOf')}${lift('meter')}
  const focusOrbits = (star, arrived) => { const R = ${orbitRadius}; return { R, alpha: ${orbitAlpha} }; };
  const dot = (s, p) => ${dotSize};
  return { place, project, colorOf, meter, reach, arrival, zoomRange, focusOrbits, dot };`)
  .bind(null, O);

const JD = 2461389.123;
const LATER = JD + 137.25;

const hosts = O.load(read('planets.csv'));
const sun = O.sun();
const catalogCsv = read('stars.csv');
const bare = O.otherStars([...hosts, sun], catalogCsv);
const stars = [sun, ...hosts, ...bare];

const bareNames = new Set(bare.map(s => s.name));
const catalogNames = catalogCsv.trim().split(/\r?\n/).slice(1).map(line => line.match(/^("(?:[^"]|"")*"|[^,]*)/)[1].replace(/^"|"$/g, ''));

const all = stars.flatMap(star => star.planets.map(planet => ({ star, planet })));
const named = new Set(['HD 80606 b', 'WASP-12 b', 'Kepler-90 i', 'Kepler-90 b', 'TRAPPIST-1 e', 'TRAPPIST-1 h', 'Proxima Cen b']);
const picked = all.filter(({ star, planet }, i) =>
  star === sun || i % 20 === 0 || named.has(planet.name) || !O.orbit(planet, star.mass));

const starFields = s => ({
  name: s.name, distance: s.distance, ra: s.ra, dec: s.dec, teff: s.teff, radius: s.radius, mass: s.mass,
  planets: s.planets.length, zone: O.zone(s),
});

const planets = picked.map(({ star, planet }) => {
  const orbit = O.orbit(planet, star.mass);
  return {
    star: star.name, name: planet.name, short: O.shortName(planet.name), orbit,
    position: orbit && O.position(orbit, JD), later: orbit && O.position(orbit, LATER),
  };
});

const pickedStars = [...new Set(picked.map(p => p.star))].map(starFields);
const bareSample = bare.filter((s, i) => i % 100 === 0 || s.name === 'HD 31996')
  .map(s => ({ ...starFields(s), spectral: s.spectral }));

const anomalies = [];
for (const e of [0, 0.5, 0.97, 0.999])
  for (let m = -6; m <= 6; m += 0.37) anomalies.push({ m, e, E: O.eccentricAnomaly(m, e) });

const size = [393, 852];
const cameras = [
  { yaw: 0.6, pitch: 0.35, dist: 70, at: [0, 0, 0] },
  { yaw: -2.417, pitch: -1.2, dist: 8, at: page({}, size).place(hosts.find(s => s.name === 'TRAPPIST-1')) },
];
const projections = cameras.map(cam => {
  const { place, project } = page(cam, size);
  return {
    camera: cam, size,
    points: stars.filter((s, i) => s.distance != null && i % 50 === 0).map(s => {
      const xyz = place(s);
      return { star: s.name, xyz, screen: project(xyz) };
    }),
  };
});

// drawOrbits() squeezes each system onto the screen with a closure; lift the lines that build it.
const warpSource = html.match(/\n(\s*const max = .*?)\n\s*const ring = /s)[1];
const warpOf = new Function('orbits', 'cx', 'cy', 'R', 'squash', 'lift', 'spin', 'power', `${warpSource}\nreturn warp;`);
const warps = ['Sun', 'TRAPPIST-1', 'HD 80606', 'Kepler-90'].flatMap(name => {
  const star = stars.find(s => s.name === name);
  const orbits = star.planets.map(p => [p, O.orbit(p, star.mass)]).filter(([, o]) => o);
  return [[180, 400, 300, 0.4, Math.cos(0.35), 0.6], [196, 380, 145, Math.cos(1.1), Math.sin(1.1), 0]].map(([cx, cy, R, squash, lift, spin]) => {
    const warp = warpOf(orbits, cx, cy, R, squash, lift, spin, 0.45);
    return {
      star: name, center: [cx, cy], R, squash, lift, spin, power: 0.45,
      points: orbits.flatMap(([, o]) => [O.position(o, JD), O.point(o, 1)]).map(p => ({ p, screen: warp(p) })),
    };
  });
});

const { colorOf } = page({}, size);
const colors = [null, 2566, 4999, 5000, 5599, 5600, 6199, 6200, 7999, 8000, 30000].map(teff => ({ teff, color: colorOf(teff) }));

const poses = [0, 0.1, 0.25, 0.5, 0.8, 1].map(done => ({ done, ...O.pose([1, 2, 3], [-4, 5, 6], 70, 8, done, false) }));

// True scale: real distances, a near limit that follows the camera, and flights that zoom by ratio.
const trappist = hosts.find(s => s.name === 'TRAPPIST-1');
const trueCameras = [
  { yaw: 0.6, pitch: 0.35, dist: 70, at: [0, 0, 0] },
  { yaw: -2.417, pitch: -1.2, dist: 0.5, at: page({}, size, true).place(trappist) },
];
// Straight ahead of a camera at yaw 0 and pitch 0, depth is z + dist: these straddle both near limits.
const nearCamera = { yaw: 0, pitch: 0, dist: 10, at: [0, 0, 0] };
const nearPoints = [-9.85, -9.7, -9.4, -5].map(z => [1, -2, z]);
const trueProjections = [true, false].flatMap(trueScale => [
  ...(trueScale ? trueCameras : []).map(cam => {
    const { place, project } = page(cam, size, true);
    return {
      trueScale, camera: cam, size,
      points: stars.filter((s, i) => s.distance != null && i % 50 === 0).map(s => {
        const xyz = place(s);
        return { star: s.name, xyz, screen: project(xyz) };
      }),
    };
  }),
  { trueScale, camera: nearCamera, size, points: nearPoints.map(xyz => ({ star: '', xyz, screen: page(nearCamera, size, trueScale).project(xyz) })) },
]);

const truePoses = [[70, 8], [70, 6.08e-8], [1e-7, 300]].flatMap(([from, to]) =>
  [0, 0.1, 0.25, 0.5, 0.8, 0.99, 1].map(done => ({ done, fromDist: from, toDist: to, ...O.pose([1, 2, 3], [-4, 5, 6], from, to, done, true) })));

const lengths = [1e-9, 2.5e-7, 1e-5, 0.0306, 0.03066, 0.031, 1.3, 30, 4000, 12345.678, 1e6].map(parsecs => ({ parsecs, text: O.lengthText(parsecs) }));

// meter() writes the ruler's words and the zoom slider's range into the page; catch them in stand-in elements.
const meters = [true, false].flatMap(trueScale => [[1e-9, false], [6.08e-8, false], [0.004, true], [1.5, true], [8, false], [70, false], [2000, false]]
  .flatMap(([dist, orbits]) => [size, [852, 393]].map(screen => {
    const els = {};
    page({ dist }, screen, trueScale, id => els[id] ??= {}, 'galaxy', orbits ? [{ planet: {} }] : []).meter();
    return { trueScale, dist, size: screen, orbits, from: els.meterFrom.textContent, text: els.meterText.textContent,
      note: els.meterNote.textContent, min: els.zoomBar.min, max: els.zoomBar.max };
  })));

const fitted = ['TRAPPIST-1', 'K2-12', 'HR 8799', 'HD 106906', 'Sun', 'Kepler-90'].flatMap(name => {
  const star = stars.find(s => s.name === name);
  return [true, false].map(trueScale => {
    const dist = page({}, size, trueScale).arrival(star);
    // drawFocus() at the moment of arrival, the camera on the star.
    const { R, alpha } = page({ dist }, size, trueScale).focusOrbits(star, 1);
    return { star: name, trueScale, arrival: dist, R, alpha };
  });
});

const dots = [true, false].flatMap(trueScale => [[0, 70], [3, 8], [9, 0.5], [12, 300]].map(([planets, depth]) => ({
  trueScale, planets, depth, size: page({}, size, trueScale).dot({ planets: { length: planets } }, [0, 0, depth]),
})));

console.log(JSON.stringify({
  jd: JD, later: LATER,
  counts: { hosts: hosts.length, planets: all.length - sun.planets.length, bare: bare.length, stars: stars.length },
  hidden: catalogNames.filter(n => !bareNames.has(n)),
  stars: pickedStars, bare: bareSample, planets, anomalies, projections, warps, colors, poses,
  glide: [-1, 0, 0.1, 0.3, 0.5, 0.7, 0.9, 1, 2].map(p => [p, O.glide(p)]),
  trueProjections, truePoses, lengths, meters, fitted, dots,
}, null, 1));
