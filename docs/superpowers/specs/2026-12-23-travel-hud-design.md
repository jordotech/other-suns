# Travel HUD: design

Status: approved, being built.

## Intent
While traveling in free roam, show target, distance and ETA without taking new screen space. An optional fighter-jet HUD is there for fun.

## Default (corner readout)
- Top left, plain text, no background, takes no touches:
  - `TGT <destination or none>`, truncated with an ellipsis
  - `RNG <distance left, or from home with no target>`, using the existing `countdownText`
  - `ETA <time>`
- Shown in free roam while moving, or while stopped partway through a trip. Hidden when floating idle.
- While it shows, the Navigate panel drops its distance line. The `destination` and `from-home` identifiers stay on whichever view shows the distance.
- ETA comes from `Trip.untilChange` while traveling forward with a destination, so it includes the final slowdown. Otherwise `—`.
- ETA format: `100y 3d 12h`, `3d 12h`, `3h 00m`, `3m 20s`, `14s`.

## Cockpit HUD (setting)
- A "HUD" button in the Navigate panel, beside the lever's scale, off by default. No Preferences switch.
- Keeps the corner readout and adds a heading tape, pitch ladder (rolls with the view), speed tape, range tape and target lock brackets, in `Theme.turquoise` and `Theme.pink`.
- Visible all through free roam while on, floating idle included. The corner readout still hides when idle.
- While it is on, an iPhone stays in portrait in free roam. Other views and iPad still rotate.
- Lock brackets sit on the destination's position on screen. Hidden with no destination or when it is off screen.
- Heading and pitch come from the camera. Heading is the app's own 0 to 359, not an astronomical bearing.
- Tapes switch between AU and light years as `lengthText` does.

## Center cross
"Center cross" keeps control of the center mark in both modes.

| Cockpit HUD | Center cross | Center of screen |
|---|---|---|
| off | on | today's cross |
| off | off | nothing |
| on | on | HUD circle-and-wings replaces the cross |
| on | off | nothing |

- The lock brackets follow the target, not the center, so they show either way.
- The star tag stays as it is. The mock's `SUN · LOCK` label is dropped, since the tag already names the star.

## Approaches
- **Cross setting governs the center mark (chosen, proposed by Claude):** one mark at most, and the existing preference keeps its meaning.
- **HUD always draws its own center mark:** simpler, but silently overrides "off".
- **Draw both:** two marks on top of each other.

Layouts considered: corner readout (picked by Jordan), reticle readout, inside the panel.

## Not doing
Off-screen target arrow, HUD outside free roam, new fonts.

## Constraints and builder's calls
- The HUD is decorative to VoiceOver; the corner readout is read.
- No blinking with Reduce Motion.
- At accessibility text sizes the tapes and ladder are hidden.
- Tape tick spacing and placement follow the mock; exact values are the builder's.
- Tests first: ETA formatting and ETA-per-trip-state in `OrreryKit`; one UI test for the toggle and the cross table.
