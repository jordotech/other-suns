# Moon data sources

Research for #33, Part 1. Checked **2026-12-17**. Every source below was
opened and read on that date; counts, columns and sample rows are from the
live pages, not from memory. Nothing here is built yet — Part 2 (the
`tools/` script and `Orrery/moons.csv`) is scoped at the end.

## Summary

Use three JPL Solar System Dynamics (SSD) tables, joined on the JPL
satellite code where possible:

1. **Planetary Satellite Mean Elements** — the orbits. This is the source.
2. **Planetary Satellite Physical Parameters** — radius (and GM) for the
   ~45 largest moons only. Most moons will have no radius; the CSV must
   allow that.
3. **Planetary Satellite Discovery Circumstances** — discoverer and year.

There is **no JPL API for the mean-elements table** (checked the full
`ssd-api.jpl.nasa.gov` API list). The tables are HTML pages; the build
script fetches and parses them once, offline, and commits the CSV — the
same pattern as `tools/build-stars.py`. Horizons and SPICE kernels are the
exact-position upgrade and are far more than this app needs (see below).

There are **no confirmed exomoons** as of 2026-12-17. The NASA Exoplanet
Archive has no moon table. Two famous candidates exist and both are
disputed; if they are ever shown they must be labelled unconfirmed (see
"Exomoons" below).

## Terms for all JPL SSD data

JPL's FAQ, "I'd like to publish information from your site on my site. Do I
need permission?" (https://ssd.jpl.nasa.gov/faq.html), checked 2026-12-17:

> No permissions are needed. The data provided on this site are considered
> public domain. However, use of information from this site does not imply
> NASA/Caltech/JPL endorsement. We recommend a source citation such as:
> "NASA/JPL Solar System Dynamics. Data retrieved on (Downloaded Year,
> Month, Date). (Title of the Page). https://ssd.jpl.nasa.gov"
> ... If the data obtained is subsequently modified, that modification
> should be made clear.

So: public domain, no permission needed, citation recommended, no implied
endorsement, note modifications. The CSV header and the About/README credit
should use that citation form with the retrieval date. The SSD API fair-use
policy (one request at a time, cache, identified User-Agent, do not embed
the APIs in a website) applies to API calls; a one-off page fetch by a
build script, with the result committed, is the local/cached pattern JPL
asks for.

## 1. Planetary Satellite Mean Elements (orbits — chosen)

- **Where:** https://ssd.jpl.nasa.gov/sats/elem/ (main table; a grouped
  version is at https://ssd.jpl.nasa.gov/sats/elem/sep.html)
- **Checked:** 2026-12-17. The page carries no "last updated" date; the
  data itself is current — it includes ephemerides SAT455/SAT459 (Saturn
  irregulars), URA184 (Uranus inner moons, epoch 2025-01-01, JWST data),
  NEP098/NEP104/NEP105 (Neptune), JUP347 (Jupiter irregulars), JUP365
  (regular Jovian), MAR099 (Phobos/Deimos), SAT441 (main Saturnian),
  PLU060 (Pluto), DE405/LE405 (Moon). References on the page run to 2025.
- **Warning on the page, verbatim in substance:** these mean orbital
  parameters are *not intended for ephemeris computation*; accurate
  ephemerides come from Horizons; mean elements describe the general shape
  and orientation of an orbit. That is exactly a picture on a phone.
- **Rows:** 461 rows (IDs 0–460) covering Earth 1, Mars 2, Jupiter 115,
  Saturn 292, Uranus 30, Neptune 16, Pluto 5. Two traps:
  - **Puck appears twice** (URA182 equatorial, epoch 2000, and URA184
    Laplace, epoch 2025), so there are 460 unique moons. The script must
    dedupe by code (715), preferring the newer ephemeris/epoch.
  - Saturn has 292 rows here but 293 in Discovery Circumstances, so one
    recognised Saturnian moon has no mean elements yet. The join must
    tolerate a moon present in one table and absent in another.
- **Columns:** `ID, Planet, Satellite, Code, Ephemeris, Frame, Epoch (TDB),
  a (km), e, ω (deg), M (deg), i (deg), node (deg), P (days), Papsis (yr),
  Pnode (yr), R.A. (deg), Dec. (deg), Tilt (deg), Ref.`
  - `Code` is the JPL satellite ID (Io = 501, Titan = 606, Moon = 301) —
    the join key.
  - `a` is semi-major axis in km, often rounded (Io: 421800). `P` is the
    sidereal period in days and is **always positive**; retrograde orbits
    are shown by `i > 90°` (Triton: i = 157.3°, P = 5.8792 d). The renderer
    must take direction from inclination, not from the sign of P.
  - `Papsis`/`Pnode` (precession periods) are sometimes `-` (missing),
    e.g. Margaret, Sao, Pluto's moons. Parse `-` as empty.
  - `R.A.`/`Dec.`/`Tilt` describe the Laplace plane and are only filled
    for Laplace-frame rows.
- **Reference frames (`Frame` column) — this is the part that bites:**
  - Earth: `ecliptic`.
  - Mars: `Laplace` (local Laplace plane).
  - Jupiter: regular moons `Laplace`, irregulars `ecliptic`.
  - Saturn: regular moons `Laplace`, irregulars `ecliptic`.
  - Uranus: the five classical moons and Puck (URA182 row) `equatorial`;
    inner moons (URA184) `Laplace` with Tilt = 180.0°; irregulars
    `ecliptic`. Drawing Uranus's moons in the ecliptic instead of its
    equatorial plane would put them on completely the wrong tilt — the
    planet's ~98° obliquity is the whole point of that system.
  - Neptune: regular moons `equatorial` (Triton included, hence
    i = 157.3° to Neptune's equator), irregulars `ecliptic`.
  - Pluto: `equatorial`.
  - Keep `frame` as a CSV column, as #33 specifies. Part 3 decides how
    much of the tilt to draw; the data must not throw it away.
- **Epochs are mixed:** mostly 2000-01-01.5 TDB, Uranus inner moons
  2025-01-01.0, outer irregulars (Uranus/Neptune) 2020-01-01.0. Keep
  `epoch` in the CSV if mean anomaly `M` is kept; M is meaningless without
  it. (For a first version that only draws orbit shapes, M/ω/node could be
  dropped — but keeping them costs a few KB and lets Part 3 place moons on
  their orbits. Recommendation: keep a, e, i, ω, node, M, epoch, frame.)
- **Sample row (Io):** `Jupiter | Io | 501 | JUP365 | Laplace |
  2000-01-01.5 | a=421800 km | e=0.004 | ω=49.1 | M=330.9 | i=0.0 |
  node=0.0 | P=1.762732 d`
- **Sample row (Triton):** `Neptune | Triton | 801 | NEP098 | equatorial |
  2000-01-01.5 | a=354800 km | e=0.000 | i=157.3 | node=177.7 |
  P=5.8792 d`
- **How to fetch it:** there is no file download and no API for this table.
  The SSD API index (https://ssd-api.jpl.nasa.gov/doc/, checked
  2026-12-17) lists Fireball, Horizons, Horizons File/Lookup, SBDB and
  other small-body services — SBDB/SB Satellites are asteroids and comets,
  not planetary satellites. The rendered page contains the full table.
  Whether the rows are embedded in the HTML or injected by JavaScript from
  a JSON payload could not be confirmed from a rendered read; a third-party
  project that uses this page reports the elements are embedded in the
  page HTML (table id `sat_elem`). **First step of Part 2 is a spike:**
  fetch the page with a plain HTTP client and grep for `Io`; if the rows
  are absent, inspect the page's network requests for the JSON endpoint
  and use that. Either way it is one fetch, parsed offline.
  - Horizons can return mean elements per body in its object data sheet
    (e.g. Enceladus: a = 238.04×10³ km, P = 1.370218 d, Laplace plane),
    but that is ~460 individual API calls under a one-at-a-time fair-use
    policy to reproduce a table JPL already publishes. Not the route;
    useful only as a spot check.

## 2. Planetary Satellite Physical Parameters (radius/GM)

- **Where:** https://ssd.jpl.nasa.gov/sats/phys_par/ (grouped:
  https://ssd.jpl.nasa.gov/sats/phys_par/sep.html)
- **Checked:** 2026-12-17. No "last updated" date on the page.
- **Columns:** `Planet, Satellite, Code, GM (km³/s²) value/sigma/ref,
  Mean Radius (km) value/sigma/ref, Mean Density (g/cm³) value/sigma/ref`.
  There is **no mass column and no rotation column** (the ticket guessed
  both): mass is derived from GM (mass = GM / G), density is already
  derived by JPL from GM and mean radius (ref `*`).
- **Coverage is the catch: only ~45 moons** — Earth 1, Mars 2, Jupiter 9
  (Galileans, Amalthea, Thebe, Adrastea, Metis, Himalia), Saturn 15,
  Uranus 5, Neptune 8, Pluto 5. The other ~415 moons, nearly all of them
  small irregulars, have no radius here. So `radius_km` in the CSV will be
  empty for most rows, and Part 3 needs a default dot size. (Radii for
  irregulars exist in the discovery literature as estimates from assumed
  albedo, but there is no single vetted table; do not invent them.)
- It also lists **planet GM values** (Earth 398600.436 DE440, Jupiter
  126686531.9 JUP365, Saturn 37931206.23 SAT441, Uranus 5793951.3 URA111,
  Neptune 6835099.97 NEP097, Mars 42828.37362 MAR097, Pluto 869.3 PLU060,
  all km³/s²) — exactly what the Kepler period-from-axis consistency test
  in #33 needs. Note the planet GMs come from slightly older ephemerides
  than some mean-element rows (URA111 vs URA182/184); that is fine at the
  few-percent level the test checks.
- **Sample row (Titan):** `Saturn | Titan | 606 | GM=8978.13710±0.00025
  [SAT441] | Mean Radius=2574.76±0.02 km | Density=1.8814 g/cm³`
- **Sample row (Io):** `Jupiter | Io | 501 | GM=5959.91547 [JUP365] |
  Mean Radius=1821.49±0.50 km | Density=3.5276 g/cm³`
- Mean-radius references are mostly Archinal et al. 2018 (IAU WGCCRE 2015
  report), with Pluto-system values from Nimmo et al. 2017 / Stern et al.
  2018.

## 3. Planetary Satellite Discovery Circumstances (discoverer/year)

- **Where:** https://ssd.jpl.nasa.gov/sats/discovery.html
- **Checked:** 2026-12-17. No "last updated" date on the page, but it is
  current: it lists 2026 MPEC references and moons designated as recently
  as S/2024 J1.
- **Coverage:** 460 satellites including Pluto's, **excluding Earth** (the
  Moon has no discoverer; the facts line should say known since antiquity
  or omit it). Counts: Mars 2, Jupiter 115, Saturn 293, Uranus 29,
  Neptune 16, Pluto 5.
- **Columns:** `IAU number, IAU name, provisional designation, year
  discovered, discoverer(s)/spacecraft mission, references`, grouped under
  per-planet headings. **There is no JPL code column**, so this table joins
  to the other two by name/designation, and names are not perfectly
  consistent across JPL's own tables:
  - Mean Elements has `Magaclite` and truncated `Philophrosyn`; Discovery
    has `Megaclite` and `Philophrosyne`.
  - Provisional designations are formatted differently: `S2010_J_1`
    (Mean Elements) vs `S/2010 J1` (Discovery). Normalise by stripping
    `S`, `/`, `_` and spaces before joining.
  - Some moons have a provisional designation and no IAU name yet; the CSV
    name should fall back to the designation in readable form (S/2010 J1).
- **Year is not always one year:** Themisto `1975, 2000`, Janus
  `1966, 1980`, Epimetheus `1977, 1980` (seen, lost, recovered). Keep the
  year as a string, or take the first year and keep the full string for
  facts. Discoverer can be a long list (seven names for Callirrhoe) or a
  mission (`Voyager Science Team`, `Cassini Imaging Science Team`) — keep
  verbatim; Part 3 can truncate for display.
- **Sample row (Io):** `I | Io | | 1610 | Galileo | IAU WGPSN`
- **Sample row (Titan):** `VI | Titan | | 1655 | C. Huygens | IAU WGPSN`

## 4. Horizons and SPICE kernels (exact positions — not chosen)

- **Horizons** (https://ssd.jpl.nasa.gov/horizons/, API docs
  https://ssd-api.jpl.nasa.gov/doc/horizons.html): exact ephemerides for
  all 461 natural satellites, plus per-body data sheets. Fair use: one
  request at a time, cache, identified User-Agent, do not embed the API in
  a website. Right tool for spot-checking a value; wrong tool for bulk
  data the mean-elements table already gives, and the app must not call it
  at runtime.
- **NAIF SPICE SPK kernels**
  (https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/satellites/):
  the ephemerides named in the mean-elements table as binary kernels —
  `jup365.bsp` ~1.1 GB, `sat441.bsp` ~630–660 MB, `jup347.bsp` ~879 MB,
  and so on, spanning centuries. Exact positions, but gigabytes and a
  SPICE reader for a phone picture. Noted as the upgrade path only if mean
  elements ever prove not good enough, which for orbit shapes they will
  not. (Kernel sizes from secondary documentation checked 2026-12-17, not
  from downloading them.)

## Exomoons

Checked 2026-12-17:

- **No exomoon has been confirmed.** That is the plain statement the app
  should make. A 2026 review of the field states no exomoon has yet been
  unambiguously confirmed despite 5,600+ known exoplanets, and catalogues
  24 proposed candidates from the literature.
- **NASA Exoplanet Archive has no moon table.** Its TAP table list
  (https://exoplanetarchive.ipac.caltech.edu/docs/TAP/usingTAP.html)
  contains Planetary Systems (`ps`), Composite Parameters (`pscomppars`),
  stellar hosts, Kepler/K2/TESS candidate tables, spectra, microlensing —
  no satellite/exomoon table. The host planets Kepler-1625 b and
  Kepler-1708 b are ordinary rows in `ps`/`pscomppars`; their candidate
  moons are not in the Archive.
- **exoplanet.eu** does list "Exomoon Kepler-1625 b I"
  (https://exoplanet.eu/catalog/exomoon_kepler_1625_b_i--6600/) with
  status **Controversial**, last updated 2022-10-06. Caution: its
  semi-major axis (0.98 AU) and period (287.4 d) are the *planet's* orbit
  around the star, not the moon's orbit around the planet (~40 planet
  radii). Copying that row naively would draw the moon in the wrong place
  by orders of magnitude. No Kepler-1708 b-i entry was found there.
- **The two candidates from the ticket, verified:**
  - **Kepler-1625 b-i** — Teachey & Kipping 2018 (Hubble transit of
    Kepler-1625 b): a Neptune-sized candidate (~4 Earth radii, ~19 Earth
    masses in later summaries) at ~0.022 AU / ~40 planet radii from a
    Jupiter-sized planet at 0.98 AU. Challenged by Kreidberg et al. 2019
    (data-reduction artefact) and Heller & Hippke 2023 (limb-darkening
    systematics); Kipping's team replied in 2024 that it remains a viable
    candidate. Status: disputed, unconfirmed.
  - **Kepler-1708 b-i** — Kipping et al. 2022, *Nature Astronomy* 6, 367:
    the sole survivor of a survey of 70 cool giant planets; ~2.6 Earth
    radii at ~12 planet radii (~0.005 AU) from a Jupiter-sized planet at
    1.64 AU; 4.8σ, ~1% false-positive probability in the discovery paper,
    which itself says future observations are necessary to validate or
    reject it. Heller & Hippke 2023 found moonless models fit better.
    Status: disputed, unconfirmed.
  - Newer claims exist beyond the ticket's scope (a possible exomoon-like
    body around the brown dwarf CD-35 2722 B reported in *Nature* in July
    2026, and JWST candidate moons around the isolated giant planet
    STORM 58 in December 2026, both via secondary summaries — not verified
    against the papers here). Neither host is a planet in the app's
    catalogue, so neither changes the plan.
- **Recommendation:** Part 2 ships Solar System moons only, plus the plain
  "no confirmed exomoons" fact. If candidates are added later, hand-enter
  the two Kepler candidates from their papers (not from exoplanet.eu),
  label them "Unconfirmed candidate" with paper and year, and draw them
  distinctly, as #33 requires.

## What Part 2 should build (scoped from the above)

- `tools/build-moons.py`, modelled on `tools/build-stars.py`: fetch the
  three JPL pages once (identified User-Agent, one request at a time),
  parse the tables, join, write `Orrery/moons.csv` with a header comment
  naming the sources, retrieval date, and the JPL citation, and noting
  that values were selected/rounded (a modification, per the FAQ).
  First step is the fetch spike described in §1.
- Columns: `parent, name, code, a_km, e, i_deg, node_deg, omega_deg,
  mean_anomaly_deg, epoch, frame, period_days, radius_km, discoverer,
  year_discovered`. Radius/discoverer/year may be empty (radius for ~415
  moons; discoverer/year for Earth's Moon). Dedupe Puck by code, preferring
  URA184. Normalise provisional designations for the discovery join and
  handle the Magaclite/Megaclite and Philophrosyn/Philophrosyne spellings
  explicitly; fail the build on any other unmatched name so a future JPL
  rename is caught, not silently dropped.
- Expected size: ~460 rows, a few tens of KB.
- Tests as #33 specifies, with published values from the tables above:
  Io a=421800 km P=1.762732 d; Europa 671100 / 3.525463; Ganymede
  1070400 / 7.155588; Callisto 1882700 / 16.690440; Titan 1221900 /
  15.945448; Moon 384400 / 27.322; Phobos 9375 / 0.3187; Triton 354800 /
  5.8792 with i=157.3. Period-from-axis via Kepler's third law with the
  planet GMs in §2 must match P within a few percent for every row — note
  `a` is rounded to ~100 km and irregular-moon periods to ~1 day in places
  (e.g. Sycorax P=1286 d), so the tolerance must accommodate the source's
  own rounding.
- Credit in About, `Orrery/index.html` and README using JPL's citation
  form. Nothing visible changes until Part 3 is scoped.

## Sources

All checked 2026-12-17:

- JPL SSD, Planetary Satellite Mean Elements —
  https://ssd.jpl.nasa.gov/sats/elem/
- JPL SSD, Planetary Satellite Physical Parameters —
  https://ssd.jpl.nasa.gov/sats/phys_par/
- JPL SSD, Planetary Satellite Discovery Circumstances —
  https://ssd.jpl.nasa.gov/sats/discovery.html
- JPL SSD FAQ (public-domain terms and citation form) —
  https://ssd.jpl.nasa.gov/faq.html
- JPL SSD/CNEOS API documentation index (no satellite-elements API;
  fair-use policy) — https://ssd-api.jpl.nasa.gov/doc/
- NASA Exoplanet Archive, TAP user guide (table list, no moon table) —
  https://exoplanetarchive.ipac.caltech.edu/docs/TAP/usingTAP.html
- exoplanet.eu, Exomoon Kepler-1625 b I (status Controversial, updated
  2022-10-06) — https://exoplanet.eu/catalog/exomoon_kepler_1625_b_i--6600/
- Kipping et al. 2022, "An exomoon survey of 70 cool giant exoplanets and
  the new candidate Kepler-1708 b-i", *Nature Astronomy* 6, 367–380.
- NASA Science, "Discovery Alert: A Flood of New Planets, Plus Hint of an
  'Exomoon'", 2022-04-13 (Kepler-1708 b-i as second candidate, both
  requiring more observations to validate).
