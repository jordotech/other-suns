# The Andromeda Galaxy's shape

`Orrery/andromeda.bin` is written by `python3 tools/build-andromeda.py` and drawn at true scale only.

## Sources

Both images come from NASA SkyView, centred on RA 10.68471, Dec 41.26875, 3.6 degrees wide, 900 pixels.

- WISE 3.4 µm places the old stars. Data served by IRSA, https://irsa.ipac.caltech.edu/data_use_terms.html
- GALEX near ultraviolet places the young stars. It is MAST data, which STScI's policy says is mostly CC0 with no
  restrictions on use, and GALEX is none of the listed exceptions. Acknowledging the mission is expected.
  https://archive.stsci.edu/publishing/data-use (read 2026-12-22)

The acknowledgments are in the app's About sheet.

## Real and invented

- Real: where on the sky the light is, the 38 degree position angle, the 77 degree tilt, and the 765 kpc distance.
- Invented: the dots (they are not stars), depth, thickness, the central bulge, and the side of the galaxy hidden
  under M32 and NGC 205, borrowed from the opposite side.
- M32 and NGC 205 (M110) are catalog objects of their own now (#60; `docs/non-stellar-objects.md`), at their
  sourced distances, so the builder writes no dots for them and masks their light out of the disc samples. Files
  written before that hold 300 dots for M32 and 500 for NGC 205; the app drops those two clumps on load
  (`Andromeda.satelliteClumps`), so the satellites are never drawn twice. Regenerating the file makes that drop
  a no-op.
- Distorted: the disc is seen nearly edge on, so laying it flat stretches each clump about four times across.

## File format

Seven bytes a dot: u, v, z as little-endian Int16 thousandths of a kiloparsec in the disc's frame, then the kind
(0 old, 1 young, 2 bulge). The dots are shuffled, so the app draws a prefix of them from far away.
