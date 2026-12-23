# Non-stellar objects in stars.csv

Audit for #49, 2026-12-19, extended for #60. `Orrery/stars.csv` (9,103 rows, from the Bright
Star Catalogue via `tools/build-stars.py`, plus the two rows that script appends) contains a
handful of fuzzy objects that are not stars. They now carry a `kind` other than `star`, written
from the reviewed lists in `tools/build-stars.py`.

How the audit was done, over every row rather than only the suspicious ones:

- 22 rows have spectral type `~` (unknown). Of those, exactly 5 also have `vmag` 0 — the catalog's
  stand-in for no measured magnitude — and those 5 are the non-stars below. The other 17 are
  HD-numbered stars and iot Cas AB, all with real magnitudes; they stay `star`.
- No other row's name matches a cluster, galaxy, or nebula designation (NGC, Messier, IC, Caldwell,
  Trumpler, Melotte, Collinder, "Cluster", "Nebula", "Galaxy"); the only NGC/Messier names in the
  file are NGC 2281, NGC 2808, and M 67, all below. Every remaining row is an HD star or a named
  star with a spectral type and a magnitude.

## The seven non-stars

- 47 Tuc Cluster — `globular cluster` — https://science.nasa.gov/asset/hubble/47-tucanae-4/
  NASA: 47 Tucanae (NGC 104) is a globular cluster in Tucana, about 15,000 light years (4.6 kpc) away.
  The CSV distance, 4,310.34 pc (about 14,100 light years), sits inside the published range
  (Wikipedia gives 4.45 kpc), so it is unchanged. Apparent magnitude (V) 4.09:
  https://en.wikipedia.org/wiki/47_Tucanae
- Andromeda — `galaxy` — https://en.wikipedia.org/wiki/Messier_31
  The row's coordinates (RA 10.68471, Dec 41.26875) are the Andromeda Galaxy's (M31), 765 kpc
  (2.50 million light years) away, apparent magnitude (V) 3.44 — both from that M31 source.
  The catalog distance, 166.67 pc, is plainly wrong for that object, so it is corrected to
  765,000 pc in `tools/build-stars.py` and the CSV. Effect: Andromeda moves from among the nearby
  stars to far outside the star cloud (compressed scale places it at the square root of its
  distance, about 875 units out, past the 300-unit zoom limit from the Sun, so it is reached by
  search or flight rather than by zooming out), and its facts say about 2.5 million light years.
- NGC 2281 — `open cluster` — https://en.wikipedia.org/wiki/NGC_2281
  An open cluster in Auriga at 528 pc (about 1,720 light years), apparent magnitude (V) 5.4.
  The CSV distance, 527.43 pc, matches, so it is unchanged.
- M 67 — `open cluster` — https://en.wikipedia.org/wiki/Messier_67
  Messier 67 is an open cluster in Cancer; distance estimates run 800–900 pc, apparent
  magnitude (V) 6.1. The CSV distance, 883.0 pc, is inside that range, so it is unchanged.
- NGC 2808 — `globular cluster` — https://en.wikipedia.org/wiki/NGC_2808
  A globular cluster in Carina at 31.3 kly (9.6 kpc), apparent magnitude (V) 6.2.
  The CSV distance, 8,928.57 pc (about 29,100 light years), is close to NASA/ESA's rounded
  30,000 light years (9,000 pc), so it is unchanged.
- M32 — `galaxy` — https://en.wikipedia.org/wiki/Messier_32
  Not in the bright-star catalog; appended by `tools/build-stars.py` (#60). Messier 32 (NGC 221)
  is a compact dwarf elliptical galaxy, a satellite of the Andromeda Galaxy, about 8,000 light years
  across, at RA 00h 42m 41.8s, Dec +40° 51′ 55″ (RA 10.67417, Dec 40.86528), 763 ± 24 kpc
  (2.49 million light years) away, apparent magnitude (V) 8.08 — all from that source. The CSV
  distance is 763,000 pc.
- M110 — `galaxy` — https://en.wikipedia.org/wiki/Messier_110
  Not in the bright-star catalog; appended by `tools/build-stars.py` (#60). Messier 110
  (NGC 205) is a dwarf elliptical galaxy, a satellite of the Andromeda Galaxy, about
  17,000 light years across (17,050 ly estimated), at RA 00h 40m 22.05s, Dec +41° 41′ 07.5″
  (RA 10.09189, Dec 41.68542), 825 ± 28 kpc (2.69 million light years) away, apparent
  magnitude (V) 8.5 — all from that source. The CSV distance is 825,000 pc, so M110 sits
  behind Andromeda (765 kpc) as the measurements have it, not at Andromeda's distance.

## Brightness

The catalog's `vmag` 0 for five of these is its stand-in for "not measured". Drawn as a real
magnitude 0, each would sit among the brightest stars in the sky (Andromeda included, at
765,000 pc). So `tools/build-stars.py` carries a reviewed `VMAGS` list with each object's
sourced apparent visual magnitude above, and the two appended rows carry theirs the same way;
the CSV rows carry those values, and the app's
brightness then derives from a real magnitude and the distance, with no fallback inventing
brightness for them. (The web page reads the same CSV but does not draw by magnitude.)

## Column order

`kind` sits before `con` (`name,ra,dec,distance,spectral,vmag,kind,con`) because
`tools/build-constellations.py` owns the last column: it strips a trailing `con` and re-appends it,
so a `kind` after `con` would break a rerun of that script. Readers of the first six columns are
unaffected either way.
