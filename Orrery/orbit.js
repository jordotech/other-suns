// Catalog parsing and Keplerian motion. Loaded by the page and by node tests.
(function (O) {
  const TAU = 2 * Math.PI, RAD = Math.PI / 180;

  function fields(line) {
    return [...line.matchAll(/("(?:[^"]|"")*"|[^,]*)(,|$)/g)]
      .map(m => m[1].replace(/^"|"$/g, '').replace(/""/g, '"'));
  }

  // Hosts the archive lists under a survey number although people know them by another name.
  const KNOWN_AS = { 'KOI-351': 'Kepler-90' };

  // Other names an object is found by (#60): Andromeda's satellites are Messier objects with
  // NGC numbers too. The app's search carries the same list (Catalog.alsoKnownAs).
  const ALSO_KNOWN_AS = {
    M32: ['M 32', 'Messier 32', 'NGC 221'],
    M110: ['M 110', 'Messier 110', 'NGC 205'],
  };

  // "Kepler-90 i" is labelled "i"; a name without a planet letter stays whole.
  O.shortName = name => / [a-z]$/.test(name) ? name.slice(-1) : name;

  O.load = function (csv) {
    const [head, ...lines] = csv.trim().split(/\r?\n/);
    const keys = fields(head), stars = new Map();
    for (const line of lines) {
      const f = fields(line), r = Object.fromEntries(keys.map((k, i) => [k, f[i]]));
      const n = k => r[k] ? Number(r[k]) : null;
      const alias = KNOWN_AS[r.hostname];
      if (alias) r.pl_name = r.pl_name.replace(r.hostname, alias);
      let star = stars.get(r.hostname);
      if (!star) stars.set(r.hostname, star = {
        name: alias || r.hostname, distance: n('sy_dist'), ra: n('ra'), dec: n('dec'),
        teff: n('st_teff'), radius: n('st_rad'), mass: n('st_mass'), planets: [],
      });
      star.planets.push({
        name: r.pl_name, period: n('pl_orbper'), axis: n('pl_orbsmax'), ecc: n('pl_orbeccen'),
        incl: n('pl_orbincl'), argPeri: n('pl_orblper'), periastronTime: n('pl_orbtper'),
        transitTime: n('pl_tranmid'), radius: n('pl_rade'), temp: n('pl_eqt'),
        year: n('disc_year'), method: r.discoverymethod,
      });
    }
    return [...stars.values()];
  };

  // Rough temperature of each spectral class, used only for a dot's colour.
  const CLASS_TEMP = { O: 30000, B: 15000, A: 8800, F: 6800, G: 5600, K: 4500, M: 3200 };

  // The bright-star catalog's stars that are not already in the list of planet hosts.
  O.otherStars = function (hosts, csv) {
    const [, ...lines] = csv.trim().split(/\r?\n/);
    const near = (a, ra, dec) => Math.abs(a.dec - dec) < 0.02 && Math.abs(a.ra - ra) * Math.cos(dec * RAD) < 0.02;
    return lines.flatMap(line => {
      const [name, ra, dec, distance, spectral, , kind, con] = fields(line);
      if (hosts.some(h => near(h, Number(ra), Number(dec)))) return [];
      return [{
        name, ra: Number(ra), dec: Number(dec), distance: distance ? Number(distance) : null, spectral,
        // No spectral class (for example "~") means no temperature is known; none is invented.
        teff: CLASS_TEMP[spectral.match(/[OBAFGKM]/)?.[0]] ?? null, radius: null, mass: null, planets: [],
        kind: kind || 'star', con: con || null, aliases: ALSO_KNOWN_AS[name] || [],
      }];
    });
  };

  // A shared view travels in the address as letters, digits and hyphens, the most an artifact link keeps.
  // Order: view-mode-numbers-star, then -pickN, -showplanets or -showbare, and -tint when they apply. Numbers are in thousandths, "n" marks a negative one.
  const NUMBERS = ['yaw', 'pitch', 'dist', 'zoom', 'tilt', 'jd', 'speed', 'trueScale', 'width', 'height'];

  O.encodeView = v => ['view', v.mode,
    ...NUMBERS.map(k => {
      // A camera distance under 1 travels as its (negative) logarithm, so thousandths are enough.
      const n = k === 'dist' && v[k] < 1 ? Math.log10(v[k]) : Number(v[k]);
      return String(Math.round(n * 1000)).replace('-', 'n');
    }), v.star].join('-')
    + (v.pick == null ? '' : `-pick${v.pick}`)
    + (v.show && v.show !== 'all' ? `-show${v.show}` : '') + (v.tint ? '-tint' : '');

  O.decodeView = function (text) {
    const [tag, mode, ...rest] = text.split('-');
    const numbers = rest.slice(0, NUMBERS.length);
    if (tag !== 'view' || !['g', 's', 'a'].includes(mode) || numbers.length < NUMBERS.length
      || !numbers.every(n => /^n?\d+$/.test(n))) return null;
    let star = rest.slice(NUMBERS.length).join('-');
    const extra = star.match(/(-show(planets|bare))?(-tint)?$/);
    star = star.slice(0, extra.index);
    const pick = star.match(/-pick(\d+)$/);
    if (pick) star = star.slice(0, pick.index);
    const v = { mode, star, ...(extra[2] && { show: extra[2] }), ...(extra[3] && { tint: true }), ...(pick && { pick: Number(pick[1]) }) };
    NUMBERS.forEach((k, i) => v[k] = Number(numbers[i].replace('n', '-')) / 1000);
    v.trueScale = v.trueScale === 1;
    if (v.dist < 0) v.dist = 10 ** v.dist;
    return v;
  };

  // A save shared from the iOS app, written by SharedLink.swift: what open.html says about it, a pin's distance and
  // date or whose planet or moon it is. null when it holds none.
  O.decodeShared = function (text) {
    if (!/^[\w-]{1,4096}$/.test(text)) return null;
    try {
      const bytes = Uint8Array.from(atob(text.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
      const { name, view, heart } = JSON.parse(new TextDecoder().decode(bytes));
      if (typeof name !== 'string') return null;
      if (view) {
        const pin = { name, star: view.anchor.star, au: Math.hypot(...view.offsetKm) / 149597870.7, jd: view.jd };
        return typeof pin.star === 'string' && Number.isFinite(pin.au) && Number.isFinite(pin.jd) ? pin : null;
      }
      const { star, system, planet, moon } = heart, object = star ?? system ?? planet ?? moon;
      if (typeof object.name !== 'string') return null;
      return { name: object.name, of: moon ? `Moon of ${moon.planet}` : planet ? `Planet of ${planet.star === 'Sun' ? 'the Sun' : planet.star}` : '' };
    } catch { return null; }
  };

  // Share of a flight covered after share p of its time: ease in, ease out.
  O.glide = p => p <= 0 ? 0 : p >= 1 ? 1 : p < 0.5 ? 4 * p ** 3 : 1 - 4 * (1 - p) ** 3;

  // The Solar System, from JPL's approximate elements at J2000 (the archive lists only other stars' planets).
  // name, year in days, orbit in AU, eccentricity, mean longitude, longitude of perihelion, size in Earths, K,
  // tilt from Earth's orbital plane, longitude of the ascending node
  const SOLAR = [
    ['Mercury', 87.969, 0.38710, 0.20563, 252.251, 77.457, 0.383, 440, 7.005, 48.331],
    ['Venus', 224.701, 0.72333, 0.00677, 181.980, 131.602, 0.949, 227, 3.395, 76.680],
    ['Earth', 365.256, 1.00000, 0.01671, 100.466, 102.937, 1, 255, 0, 0],
    ['Mars', 686.980, 1.52371, 0.09339, 355.453, 336.060, 0.532, 210, 1.850, 49.560],
    ['Jupiter', 4332.59, 5.2029, 0.04839, 34.396, 14.728, 11.21, 110, 1.304, 100.474],
    ['Saturn', 10759.22, 9.5367, 0.05386, 49.954, 92.599, 9.45, 81, 2.486, 113.662],
    ['Uranus', 30688.5, 19.189, 0.04726, 313.238, 170.954, 4.01, 58, 0.773, 74.017],
    ['Neptune', 60182, 30.070, 0.00859, 304.880, 44.965, 3.88, 46, 1.770, 131.784],
  ];
  O.sun = () => ({
    name: 'Sun', distance: 0, ra: 0, dec: 0, teff: 5772, radius: 1, mass: 1,
    planets: SOLAR.map(([name, period, axis, ecc, longitude, perihelion, radius, temp, tilt, node]) => ({
      name, period, axis, ecc, radius, temp, tilt, node, incl: null, argPeri: perihelion, transitTime: null,
      periastronTime: 2451545 - (((longitude - perihelion) % 360 + 360) % 360) / 360 * period,
    })),
  });

  // Rough habitable zone as [inner, outer] in AU, or null when the star's size or heat is unknown.
  O.zone = star => {
    if (!star.radius || !star.teff) return null;
    const root = star.radius * (star.teff / 5772) ** 2; // square root of the luminosity
    return [0.95 * root, 1.67 * root];
  };

  // Which stars the galaxy shows: 'all', 'planets' or 'bare' (none known).
  O.shows = (star, show) => show === 'all' || (show === 'planets') === star.planets.length > 0;

  // true or false, or null when it cannot be told.
  O.hasZonePlanet = star => {
    if (!star.planets.length) return false;
    const zone = O.zone(star);
    if (!zone) return null;
    const axes = star.planets.map(p => O.orbit(p, star.mass)?.axis);
    if (axes.some(a => a >= zone[0] && a <= zone[1])) return true;
    return axes.includes(undefined) ? null : false;
  };

  // Galaxy camera part way through a flight: what it looks at, and from how far.
  // True scale spans nine powers of ten, so it zooms by ratio, pulls back mid-flight
  // and closes on the target early enough to keep it on screen.
  O.pose = function (from, goal, fromDist, toDist, done, trueScale) {
    if (done >= 1) return { at: [...goal], dist: toDist };
    const k = O.glide(done), left = trueScale ? (1 - k) ** 2 : 1 - k;
    const at = goal.map((v, i) => v - (v - from[i]) * left);
    if (!trueScale) return { at, dist: fromDist + (toDist - fromDist) * k };
    const gap = Math.hypot(...goal.map((v, i) => v - from[i]));
    return { at, dist: fromDist * (toDist / fromDist) ** (k * k) + gap * 0.8 * Math.sin(Math.PI * k) };
  };

  // A length in parsecs as two significant figures of light years, or of AU when it is small.
  O.lengthText = function (parsecs) {
    const years = parsecs * 3.26156, small = years < 0.1;
    const value = small ? parsecs * 206265 : years;
    return `${Number(value.toPrecision(2)).toLocaleString('en-US', { maximumSignificantDigits: 2 })} ${small ? 'AU' : 'light years'}`;
  };

  O.eccentricAnomaly = function (mean, e) {
    const m = mean - TAU * Math.round(mean / TAU);
    // Bisection-guarded Newton: plain Newton can diverge near e = 1.
    let lo = -Math.PI, hi = Math.PI, E = e > 0.8 ? Math.PI * Math.sign(m) : m;
    for (let i = 0; i < 60; i++) {
      const f = E - e * Math.sin(E) - m;
      if (Math.abs(f) < 1e-12) break;
      if (f > 0) hi = E; else lo = E;
      E -= f / (1 - e * Math.cos(E));
      if (E <= lo || E >= hi) E = (lo + hi) / 2;
    }
    return E;
  };

  // Returns null when neither the period nor the orbit size is known.
  O.orbit = function (p, starMass) {
    const mass = starMass || 1;
    let period = p.period, axis = p.axis;
    if (!period && !axis) return null;
    if (!period) period = 365.25 * Math.sqrt(axis ** 3 / mass);
    if (!axis) axis = Math.cbrt(mass * (period / 365.25) ** 2);
    const e = Math.min(Math.max(p.ecc || 0, 0), 0.999);
    // Archive argument of periastron is the star's; transit is at true anomaly 90° - omega.
    const omega = (p.argPeri ?? 90) * RAD;
    let t = p.periastronTime, phaseKnown = true;
    if (t == null && p.transitTime != null) {
      const nu = Math.PI / 2 - omega;
      const E = 2 * Math.atan(Math.sqrt((1 - e) / (1 + e)) * Math.tan(nu / 2));
      t = p.transitTime - (E - e * Math.sin(E)) * period / TAU;
    }
    if (t == null) {
      phaseKnown = false;
      t = [...p.name].reduce((h, c) => (h * 31 + c.charCodeAt(0)) % 9973, 7) / 9973 * period;
    }
    // tilt and node place the orbit out of the reference plane; only the Solar System has them.
    // The archive's inclination is relative to our line of sight, so it cannot be used for this.
    return { period, axis, e, omega, periastronTime: t, phaseKnown, tilt: (p.tilt || 0) * RAD, node: (p.node || 0) * RAD };
  };

  // Point [x, y, z] in AU at eccentric anomaly E. For other stars Earth lies toward +y and z is 0.
  O.point = function (o, E) {
    const x = o.axis * (Math.cos(E) - o.e), y = o.axis * Math.sqrt(1 - o.e * o.e) * Math.sin(E);
    const c = Math.cos(o.omega), s = Math.sin(o.omega);
    const px = x * c - y * s, py = x * s + y * c;
    if (!o.tilt) return [px, py, 0];
    // Swing the flat orbit about the line where it crosses the reference plane.
    const cn = Math.cos(o.node), sn = Math.sin(o.node);
    const along = px * cn + py * sn, across = py * cn - px * sn, flat = across * Math.cos(o.tilt);
    return [along * cn - flat * sn, along * sn + flat * cn, across * Math.sin(o.tilt)];
  };

  O.position = (o, jd) => O.point(o, O.eccentricAnomaly(TAU * ((jd - o.periastronTime) % o.period) / o.period, o.e));

  // How far a screen point is from a line drawn through these points.
  O.pathDistance = (path, x, y) => path.slice(1).reduce((best, [bx, by], i) => {
    const [ax, ay] = path[i], dx = bx - ax, dy = by - ay;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy || 1)));
    return Math.min(best, Math.hypot(x - ax - t * dx, y - ay - t * dy));
  }, Infinity);

  // How strongly to show the orbits of a star the camera is passing: only within 1.5 units of it, faded out before the near limit at 0.2.
  O.flyby = (distance, depth) => Math.max(0, Math.min(1, (1.5 - distance) / 0.3, (depth - 0.2) / 0.3));
})(typeof module === 'object' ? module.exports : (window.O = {}));
