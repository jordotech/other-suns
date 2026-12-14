# Other Suns

A star map and orrery of the known exoplanets. Fly through the host stars and open a system to watch its planets orbit.

**Try it:** https://jordotech.github.io/other-suns/

## Run it

```bash
python3 -m http.server 8000 --directory Orrery
```

Then open http://localhost:8000. There is no build step and nothing to install.

## Test it

Needs Node.js 18 or later.

```bash
node --test Orrery/orbit.test.js
```

## Data

`Orrery/planets.csv` is a snapshot of the Planetary Systems Composite Parameters table (`pscomppars`), downloaded in December 2026. To refresh it:

```bash
curl -fsS -o Orrery/planets.csv "https://exoplanetarchive.ipac.caltech.edu/TAP/sync?query=select+pl_name,hostname,pl_orbper,pl_orbsmax,pl_orbeccen,pl_orbincl,pl_orblper,pl_orbtper,pl_tranmid,pl_rade,pl_eqt,sy_dist,ra,dec,st_teff,st_rad,st_mass,disc_year,discoverymethod+from+pscomppars+order+by+hostname,pl_name&format=csv"
```

The archive has no entry for the Sun, so `orbit.js` holds the eight Solar System planets, from NASA JPL's approximate orbital elements.

The composite table mixes values from different studies, some of them calculated, so do not cite them as research figures.

This research has made use of the NASA Exoplanet Archive, which is operated by the California Institute of Technology, under contract with the National Aeronautics and Space Administration under the Exoplanet Exploration Program.

## What is simplified

- Orbits are drawn flat and face-on.
- Galaxy distances are compressed and orbits enlarged, unless True scale is on.
- Planets with no timing data get a made-up starting position, marked with a dashed orbit.

## Stars without planets

`Orrery/stars.csv` is built from the Yale Bright Star Catalog as packaged by [frostoven/BSC5P-JSON-XYZ](https://github.com/frostoven/BSC5P-JSON-XYZ), licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), reduced to name, position, distance and spectral type:

```sh
python3 -I tools/build-stars.py BSC5P-JSON-XYZ/catalogs Orrery/stars.csv
```

## License

The code is under the [MIT License](LICENSE). The planet data comes from the NASA Exoplanet Archive and is not covered by it.
