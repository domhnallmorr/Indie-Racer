# Kansas: early-2000s scenery and NR2003 pit lane

Choose **Kansas Speedway (Placeholder)** in Race Weekend setup. Practice,
Qualifying and Race use the shared open-wheel AI. Private Testing is available
for solo driving.

The supplied `Kansas.dat` contains `Kansas.trk`: a 2,415.885 m circuit with 26
source sections. Its native plan, cubic elevation profiles and banking transitions
are retained. Sampled road banking ranges from 5.102 to 14.995 degrees, with both
main turn complexes peaking at 14.995 degrees. These figures describe the supplied
ICR2 geometry, not independently verified 2001 venue dimensions.

Rendering and collision use identical source heights sampled approximately every
two metres, including all source section boundaries. One uniform vertical offset
keeps paving above the placeholder ground without altering slopes. The 7.5 m apron
includes the final source control line at lateral 15.24 m. The oval and apron
retain their original vertices; added pit surfaces blend from the apron into
the NR2003 pit elevations over 28 m laterally, with the pit floor at +0.25 m.

Includes road, apron, outer collision wall, finish markings, ordered lap
timing, inspection cameras and an NR2003-derived pit complex with 43 stalls. The
constant 16.764 m racing width and scenery remain provisional.
`source.json` records archive provenance and assumptions; `banking.json` records
sampled road-edge heights and banking. The original archive stays outside the
project. No source textures, scenery or LP speeds are imported.

## TV cameras

Press **Left Arrow** for the TV view. TV1 uses five trackside shots and TV2
uses four elevated shots. Their cut stations follow Atlanta's timing scaled
to the Kansas lap, with mounts and framing tuned for Kansas. TV3 uses nine
fixed-zoom outer-wall cameras that hold through each close pass. The game
rotates sets automatically at a suitable cut.

## Opponent AI

The builder maps the NR2003 Kansas `race.lp`, `minrace.lp` and `maxrace.lp`
lateral samples to the retained oval using normalized lap distance and
the same lateral datum as the pit lane. It reduces the racing line's
lateral sweep to leave a 4.2 m passing groove on each side. All three
paths follow the banking and retain 1.7 m of clearance to the road edges.
The speed profile uses a provisional open-wheel estimate based on curvature
and banking. Kansas uses a 102 m/s straight-line cap and 42 m/s² lateral
acceleration before banking. The same limits apply when building both passing
lanes. The racing line targets 362–367 km/h and a 23.667 s reference lap.

The AI pit exit curve in `ai/pit_out.lp.json` measures distance back from
the inside-groove join. It targets 248 km/h with 490 m left and 310 km/h
with 60 m left. The 45 mph limiter still applies in the marked zone.
Under green, the player controls the gap to departing AI on the apron.

Drivers can carry an inside or outside pass through a bend if they
complete the lane change before turn-in. The driver checks the full lap
for at least 3.4 m of outside separation before using the continuous high
line. The 20 m following reserve remains in effect. See the
[passing window and full-field tests](../../../docs/passing_windows.md).

Run `python tools/build_kansas_ai.py` to rebuild from the cached samples.
Pass `--lp-dir <NR2003 Kansas folder>` to refresh them from the original files.

## Pit lane

`pit_source.json` caches numeric geometry decoded from the supplied NR2003
`kansas.dat` / `kansas.ptf`, PIT0 lateral samples from `pit0.lp`, and the 43
stall poses, pace-car pose, merge stations and 45 mph (72.42048 km/h) limit from
the companion `track.ini` in the same local installation. Source hashes are
recorded there; the original archive and LP file are not bundled.

The pit complex replaces the former apron-following placeholder with a service
lane behind the broad tri-oval grass island, concrete stall paving, bay outlines,
low collision walls, entry access and an extended apron exit around turns one
and two. Surface descriptors determine pavement widths and grass/runoff islands;
PIT0 determines the passing route. Matching collision meshes, stall areas and
limiter polygons cover the new layout. Painted transverse lines mark the limiter
start and end. The exit route continues beyond the limiter to the source merge
station near the backstretch.

On a normal pit stop the AI leaves the racing line over 190 m of the
backstretch. It reaches the middle of the apron about 80 m before Turn 3,
holds roughly 240–245 km/h through the bend and brakes into pit road.
`tools/build_kansas_pits.py` generates this separate approach in
`ai/reference_paths.json`. It rejoins PIT0 about 55 m before the limiter.

The NR reference lap is 2,413.239 m, compared with the retained ICR2 2,415.885 m.
A rigid horizontal registration has 5.969 m RMS residual; local corrections at
equal normalized lap stations attach the pit complex to the existing oval.
The NR lateral datum is offset by 5.48944 m to match the retained racing edges,
and a small width correction joins the apron seam. This is an adaptation to
the ICR2 track, rather than an unchanged reproduction of the NR2003 circuit.

## Scenery

`scenery.gd` adds Kansas's long frontstretch grandstand, the wings toward turns
one and four, green lower seating, blue upper seating, yellow venue lettering,
aisles and support steel. A continuous cream/gold suite facade with dark glass,
blue stair towers and an open communications structure sits behind the central
stand. The turns and backstretch stay open rather than receiving a full ring
of grandstands. The seating is empty for Private Testing.

The grass banking is actual mesh terrain with matching collision. Its cross
sections start at the existing outside road edge, rise to a broad crest roughly
8 m higher, include service-road and motorhome terraces, then descend to the
surrounding ground about 210 m beyond the wall. This profile is an authored
approximation of the visible earthworks, not a surveyed elevation model.
It does not alter the existing racing surface, its banking, or the barrier.
The same terrain positions place grandstand footings, lamps and motorhomes.

The infield contains six long blue-roof garages, hauler rows, low cream service
buildings, a central plaza, victory-lane and fuel canopies, a scoring pylon and
motorhomes. Grass follows the imported pit/runoff boundary, with a mown front
lawn. The fuel canopy sits behind the service lane. Modern road-course paving and the casino are
omitted. A low wooded horizon and sparse distant trees frame the open grounds.

All visuals are authored geometry, shaders and SVG masks; no reference photos
or map tiles are bundled. `infield_layout.svg` encodes asphalt, parking markings
and concrete on a single graded surface. `seat_lettering.svg` contains simple
block lettering. Row stripes and fence wire filter below pixel size to reduce
shimmer in the cockpit and mirrors. Buildings, seating and vehicles are visual
props; the terrain and original track barrier provide collision. Pylon numbers
are decorative, not live timing. The private sky and sunlight settings restore
the host environment when the track is removed.

## Surface textures

`textures/asphalt.png`, `textures/concrete.png` and `textures/grass.png` are
original raster albedo assets generated with the built-in OpenAI image tool.
The complete prompts are recorded in `textures/generation.json`. No NR2003
texture assets are used. Asphalt and concrete repeat at a three-metre scale;
short-cut turf repeats at two metres, with broad colour variation and subtle
mowing stripes breaking up the grass.

`surface_materials.gd` supplies shared materials to the road, apron, pit surfaces,
infield and outside earth banks. The circuit has road-aligned paving seams, fine
tar repairs and a darker rubber groove weighted toward the corners. Concrete
has slab joints. Mipmaps, anisotropic sampling and derivative-filtered markings
reduce distant shimmer; texture-derived bump lighting adds surface detail.
This material pass does not change the road mesh, banking or collision heights.

This is a first pass inspired by the early venue, not a reconstruction of a
specific race weekend. Building footprints, stand dimensions, earthwork heights,
colours, parking and vegetation remain approximate. Pit geometry uses the source
adaptation described above; racing width retains the original import assumption.

## References and period choices

- [Google Maps: Kansas Speedway](https://www.google.com/maps/search/?api=1&query=Kansas+Speedway):
  current satellite view checked for the grandstand footprint, paired garage
  rows, outside service roads and broad grass terraces. Current imagery also
  includes later additions, so it is not used as an exact 2001 plan.
- [Newmark Zimmer's Village West aerial photographs](https://nmrkzimmer.com/project/village-west/)
  ([view from the west](https://nmrkzimmer.com/wp-content/uploads/2023/05/Aerial-from-West-Kansas-Speedway.jpg),
  [frontstretch detail](https://nmrkzimmer.com/wp-content/uploads/2023/05/Aerial-from-South-Turn-1-Kansas-Speedway.jpg)):
  older venue views used for the cream/blue suite building, garage arrangement,
  open backstretch, grass slopes and lawns. The host upload date does not date
  the photographic content.
- [Kansas Speedway photograph, 2 May 2010](https://commons.wikimedia.org/wiki/File:The_Kansas_Speedway.jpg):
  pre-reconfiguration seating colours, blue garage roofs, grass infield and
  outside backstretch bank. Used for visual reference only.
- [NASCAR: By the numbers, Kansas](https://www.nascar.com/news-media/2013/10/02/by-the-numbers-kansas/amp/):
  the oval was repaved and reconfigured with progressive banking in 2012.
  The supplied early-period geometry is preserved instead of adopting that
  later racing-surface specification.

## Validation

Rebuild and validate with Python's standard library:

```powershell
python tools/build_kansas.py 'C:\path\to\Kansas.dat'
python tools/validate_kansas_elevation.py 'C:\path\to\Kansas.dat'
python tools/build_kansas_pits.py
```

The first two commands require the original **ICR2** archive. The main builder
automatically reapplies cached pits when `pit_source.json` exists. Refresh that
cache from the separate **NR2003** installation with:

```powershell
python tools/build_kansas_pits.py --source 'C:\Papyrus\NASCAR Racing 2003 Season\tracks\kansas'
```

Run `--headless --path . --script tools/validate_kansas.gd` for runtime validation.
Checks cover session availability, solo spawning, road/pit collision heights,
collision banking, ordered lap timing, pit departure, reset, scenery construction,
grass-bank rise and collision, and environment restoration.

Run `--headless --path . --fixed-fps 120 --script tools/validate_kansas_passing.gd -- --no-telemetry --seed=42`
and repeat with `--seed=1234` to check the 22-car AI field from formation
through 145 seconds of racing.

Run `--headless --path . --fixed-fps 120 --script tools/validate_kansas_exit.gd -- --no-telemetry`
to check AI exit speeds and player following on both sides of the limiter line.
Use `tools/validate_kansas_entry.gd` with the same options to check the
apron line, corner pace, limiter approach and return to the stall.

`--headless --path . --script tools/validate_kansas_pits.gd` additionally checks
all 2,188 pit route samples, both tyre tracks, all 43 complete stall footprints,
barrier clearance, source limiter coverage and racing-surface exclusion. The
measured maximum route/floor height error is about 0.016 m.

`--headless --fixed-fps 120 --path . --script tools/validate_kansas_pit_drive.gd`
drives the real player physics through the approximately 2,064 m approach,
pit lane and exit. The validated traversal completed with zero wall impacts or
unsupported suspension ticks. It is a low-speed geometry check, not opponent AI.

Run `--path . --script tools/capture_kansas.gd` with a graphical Godot build to
capture overview, frontstretch, backstretch, grass-bank, embankment, infield,
pit lane, pit overview, entry, exit and two real cockpit/mirror views into
`tmp/kansas_*.png`. It uses the normal
game scene and static batching. Geometry rebuilds leave the separate scenery
scripts and authored masks intact.

Future work includes refining period measurements, textures, racing-surface
boundaries and opponent pacing, and testing full races with pit stops.
