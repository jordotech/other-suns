# IAU constellation boundaries

From CDS catalog [VI/49](https://cdsarc.cds.unistra.fr/viz-bin/cat/VI/49), Davenhall & Leggett 1989, after Delporte 1930. Downloaded on 17 December 2026 from the VizieR mirror at https://vizier.cfa.harvard.edu/ftp/cats/VI/49/ while CDS's own FTP returned 404. The catalog's ReadMe states no licence; the boundaries are the IAU's 1930 definitions, used here as public domain, with credit to CDS VI/49.

- `constbnd.dat`: the boundaries in B1875.0, one closed counter-clockwise ring per constellation with the neighbour across each edge (Bill J. Gray, 2007). `tools/build-constellations.py` reads it.
- `bound_20.dat.gz`: the same boundaries in J2000 with interpolated points, as downloaded (2024 revision). `tools/test-constellations.py` checks the precession against it.
