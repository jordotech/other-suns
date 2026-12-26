# Close-ups of planets and stars: design

Status: approved by Jordan on 2026-12-26. Step 1, the Solar System close-ups, is built; generic planets and stars are not.

## Intent
Coming close to a planet or a star should show a place, not a dot. The look is cartoon, drawn by us. Worlds nobody has mapped get a look chosen by fixed rules from the data we do have.

Decided by Jordan: our own art, non-realistic; generic looks for unknown worlds; rules for limited data; planets open as a full close-up; stars get a matching catalog. Everything else here is Claude's proposal.

![Earth, from close-up to zoomed out](close-ups/earth-zoom.png)

## Planet view
- Opens with the planet's radius equal to the radius a system's orbits fill today (`Viewport.systemRadius`, about 144 points on an iPhone 17e).
- Zooming out shrinks the planet and brings in its moons, ending at today's layout. One change does it: drop the 20-point cap on `planetRadius` in `Galaxy.planetView`, so the planet stays at `planetShare` of its nearest moon's orbit at every zoom, and open at zoom `1 / (planetShare * inner)`, about 9.3. Moon dots keep their present size.
- Saturn's rings reach 2.27 of its radii, so its ball is drawn at 0.4 of its nearest moon's orbit instead of 0.6, and it opens with the rings filling the width.
- Opens on the day side, north up. The view turns as it does now, and going back returns the system to the angle and zoom it had.
- Every planet opens this view, not only those with moons: Mercury, Venus and all exoplanets too. This reverses "planets without moons are just selected".
- A moon's name is hidden while the planet covers the moon.
- The facts sheet says to zoom out for the moons.
- Saved locations and "recenter" use the new opening zoom. Locations saved earlier keep the zoom they were saved with.

## How a planet is drawn
- A flat map wrapped round a ball: three flat tones of light from the star's direction, a thin rim and a soft glow.
- Solar System bodies turn on their real axis at their real rate, by the app's clock. Past one turn every 4 seconds the turning is held at that rate. So is the sunlight, which would otherwise flash between day and night at fast speeds.
- Exoplanets have no known spin. Those with orbits under 10 days keep one face to their star; the rest turn slowly.
- System view and galaxy dots are unchanged.

## Planet looks
![Planet looks](close-ups/planets.png)

| Family | Radius (Earths) | Planets | Looks, by equilibrium temperature |
|---|---|---|---|
| Rocky | < 1.6 | 1,200 | ice < 170 K, mild < 330, dry < 900, scorched < 1500, lava |
| Haze world | 1.6 to 6 | 3,043 | cold < 330 K, warm < 900, hot |
| Giant | 6 and up | 2,184 | tan bands < 150 K, white cloud < 350, clear blue < 900, dark < 1500, glowing |
| Size unknown | none | 50 | plain purple, no features |

1. A known map wins. Mercury, Earth, Mars and Jupiter are traced from NASA and USGS maps, credited in About. Venus, Saturn, Uranus and Neptune show cloud, so theirs are drawn from their real colours and bands. (Pluto is not one of the app's planets.)
2. The planet's name picks its pattern, so it looks the same on every visit.
3. Never draw what is not known: no oceans, continents or life outside the Solar System.
4. Missing temperature: the family's shape in neutral grey (531 planets).
5. Special atmospheres, such as acid cloud, only from a short list kept by hand with a source for each. The catalog has no atmosphere data. Venus is the first entry.
6. Moons stay small dots, so they need no looks yet. When a moon gets its own close-up: a map where there is one, else a grey or icy ball.
7. Facts say "Artist's impression, from its size and temperature" for anything not mapped.

The 1.6 line follows Rogers 2015 (arXiv 1407.4457); giant temperatures follow Sudarsky 2000 (astro-ph/9910504). The line at 6 and the rocky and haze temperatures are our choices.

## Star looks
![Star looks](close-ups/stars.png)

Shown wherever the app already draws a star's real disk (`StarDot.isDisk`): free roam at true scale, with Realism or the party look on. Disk sizes stay as they are, so a white dwarf stays tiny. Far-off stars stay dots.

First match wins. Counts are catalog rows, before the app merges stars listed in both files:

| Look | Rule | Stars |
|---|---|---|
| Pulsar | host name starts with PSR | 5 |
| White dwarf | radius < 0.03 Suns, name starts with WD, or type D alone | 5 |
| Wolf-Rayet | type W | 7 |
| Carbon star | type C | 21 |
| Brown dwarf | below 2400 K, or type L, T, Y (not LBV) | 6 |
| Red, yellow, blue supergiant | class Ia, Ib or I; LBV counts as blue | 52, 124, 160 |
| Orange, red giant | class II or III, radius of 6 Suns or more, or type S; G and K orange, M and S red | 3,089, 496 |
| Red dwarf | < 3900 K | 426 |
| Orange star | < 5300 K | 1,288 |
| Sun-like | < 6000 K | 2,186 |
| White star | < 10,000 K | 4,052 |
| Blue star | hotter | 1,735 |
| Unknown | no temperature and no usable type | 312: plain pale ball, no features |

- A G, K or M star with no size class counts as a giant when its absolute magnitude is below 3. Without this, red giants such as Mira types read as red dwarfs.
- Colours are natural: red is cool, blue is hot. The app's dots use the brand palette, where hot is purple and cool is pink, so a star's colour shifts as its disk appears. The two fade into each other as the disk grows from 16 to 80 points.
- Flares, spots and patterns are invented, and the facts say so as for planets.
- The few galaxies and clusters are not stars and are unchanged.

## Approaches
- **Metal shader in the existing `Canvas` (recommended):** no new framework, works between the moons in front and behind, sharp at any size. Needs Apple's Metal toolchain on every Mac that builds the app. It is missing from this one, and is a one-time download.
- **Drawing the ball in Swift on the CPU:** what the test build does. No toolchain, but too slow to trust at full size on a phone.
- **SceneKit or RealityKit:** built for spheres, but a second view layered with the `Canvas`, which makes moons passing in front and behind hard.

Maps: about three patterns per generic look plus the traced ones, as small flat-colour PNGs made by a script in `tools/`. Expected near 1 to 2 MB in the app. Drawing them on the phone instead saves that space but moves the art into shader code.

## Order
Each lands as its own PR.
1. Close-up view, the ball, and Solar System maps, with Mercury and Venus opening too.
2. Generic planets, and the view for every exoplanet.
3. Stars.

## Not doing
Close-ups of moons, surface relief, landing, moving clouds, photographic textures, drawn maps for named exoplanets, planets as disks in free roam, the web app.

## Tests and checks
- `OrreryKit`, tests first: the look chosen for a planet and for a star (every row above, and each missing value), same name same pattern, opening zoom, planet always inside its nearest moon's orbit, the point of Earth under the Sun at a known time.
- One UI test: open Earth, zoom out, pick the Moon.
- Frame time on a real phone with `-bench`, before step 2.
