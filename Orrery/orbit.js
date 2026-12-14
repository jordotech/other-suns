// Catalog parsing and Keplerian motion. Loaded by the page and by node tests.
(function (O) {
  const TAU = 2 * Math.PI, RAD = Math.PI / 180;

  function fields(line) {
    return [...line.matchAll(/("(?:[^"]|"")*"|[^,]*)(,|$)/g)]
      .map(m => m[1].replace(/^"|"$/g, '').replace(/""/g, '"'));
  }

  // Hosts the archive lists under a survey number although people know them by another name.
  const KNOWN_AS = { 'KOI-351': 'Kepler-90' };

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

  // A shared view travels in the address as letters, digits and hyphens, the most an artifact link keeps.
  // Order: view-mode-numbers-star. Numbers are in thousandths, "n" marks a negative one.
  const NUMBERS = ['yaw', 'pitch', 'dist', 'zoom', 'tilt', 'jd', 'speed', 'trueScale', 'width', 'height'];

  O.encodeView = v => ['view', v.mode,
    ...NUMBERS.map(k => String(Math.round(Number(v[k]) * 1000)).replace('-', 'n')), v.star].join('-');

  O.decodeView = function (text) {
    const [tag, mode, ...rest] = text.split('-');
    const numbers = rest.slice(0, NUMBERS.length);
    if (tag !== 'view' || !['g', 's', 'a'].includes(mode) || numbers.length < NUMBERS.length
      || !numbers.every(n => /^n?\d+$/.test(n))) return null;
    const v = { mode, star: rest.slice(NUMBERS.length).join('-') };
    NUMBERS.forEach((k, i) => v[k] = Number(numbers[i].replace('n', '-')) / 1000);
    v.trueScale = v.trueScale === 1;
    return v;
  };

  // Share of a flight covered after share p of its time: ease in, ease out.
  O.glide = p => p <= 0 ? 0 : p >= 1 ? 1 : p < 0.5 ? 4 * p ** 3 : 1 - 4 * (1 - p) ** 3;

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
    return { period, axis, e, omega, periastronTime: t, phaseKnown };
  };

  // Point in the orbital plane (AU) at eccentric anomaly E. Earth lies toward +y.
  O.point = function (o, E) {
    const x = o.axis * (Math.cos(E) - o.e), y = o.axis * Math.sqrt(1 - o.e * o.e) * Math.sin(E);
    const c = Math.cos(o.omega), s = Math.sin(o.omega);
    return [x * c - y * s, x * s + y * c];
  };

  O.position = (o, jd) => O.point(o, O.eccentricAnomaly(TAU * ((jd - o.periastronTime) % o.period) / o.period, o.e));
})(typeof module === 'object' ? module.exports : (window.O = {}));
