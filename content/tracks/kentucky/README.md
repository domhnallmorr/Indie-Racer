# Kentucky Speedway — scenery and NR2003 pit lane

Choose **Kentucky Speedway (Placeholder)** in Race Weekend setup. Practice,
Qualifying and Race use the shared open-wheel AI. Private Testing is available
for solo driving.

The supplied `kentucky.dat` contains `kentucky.trk`: a 2,421.870 m circuit with
28 source sections and five lateral elevation control lines. The native layout,
cubic elevations and banking transitions are retained. Road mesh columns include
the interior source control lines, preserving changes in slope across the road
instead of flattening each section to a single bank angle.

Sampled edge-to-edge banking ranges from 4.066 to 14.299 degrees. Whole-road
peaks are 14.102 degrees in turns 1–2 and 14.299 degrees in turns 3–4; individual
lateral bands can differ. These describe the supplied ICR2 geometry, not
independently verified dimensions of the 2001 venue.

Rendering and collision use identical source heights sampled approximately every
two metres, including source section boundaries. One uniform vertical translation
keeps paving above the placeholder ground without changing slopes. The apron
includes the last source control line at lateral 14.8336 m. Added pit surfaces
blend from the retained apron into the NR2003 pit heights over 28 m laterally,
with a +0.25 m pit datum.

Includes basic road, apron, outer collision wall, finish markings, ordered timing,
inspection cameras and an NR2003-derived pit complex with 43 stalls. Constant
21.336 m road width remains provisional. `source.json` records
provenance and assumptions; `banking.json` records road-edge and lateral-band
heights and slopes. The original DAT stays outside the project.

## Opponent AI

The Godot groove and passing limits use the matching `Kentucky_js`
`race.lp`, `minrace.lp` and `maxrace.lp` lateral samples. The importer maps
them to the retained oval using normalized lap distance and the same lateral
datum as the pit lane. Paths follow the road's lateral elevation bands, and
the initial open-wheel pace is estimated from curvature and local banking.

Run `python tools/build_kentucky_ai.py` to rebuild from the cached laterals.
Pass `--lp-dir <Kentucky_js folder>` to refresh them from the original files.

## Pit lane

`pit_source.json` caches numeric geometry decoded from the supplied NR2003
`kentucky_js.dat` / `kentucky_js.ptf`, the 806 PIT0 lateral samples in `pit0.lp`,
and stall poses, pace-car pose, merge stations and the 45 mph (72.42048 km/h)
limit from the companion `track.ini`. File hashes are recorded; original
archives, textures, objects and LP speed profiles are not bundled.

The former narrow placeholder is replaced by a separate frontstretch service
lane behind the broad grass island, concrete stall paving, 43 marked bays,
low collision walls, source pavement boundaries and grass/runoff islands.
Entry access runs through turns three and four; the exit continues around turns
one and two toward the backstretch. Transverse painted lines mark the limiter
boundaries. Collision, stall areas and the speed-zone polygon follow the new
layout. Infield terrain starts behind the imported boundary to keep the lane
and stalls clear. Imported grass uses the same procedural turf as the scenery.

The NR reference lap is 2,415.379 m versus the retained ICR2 2,421.870 m.
Rigid horizontal registration gives a 9.991 m RMS residual (18.967 m maximum);
local corrections at equal normalized lap stations attach the pit complex to
the existing oval. The NR inner road datum at lateral 16.768272 m maps to the
ICR2 inner edge at 10.668 m. The narrower NR apron is adapted to the retained
7.5 m apron, with an exact mesh seam and a six-metre plan correction fade.
The pit adaptation retains the road and apron vertices, banking and timing.
This is an adaptation to the ICR2 oval, not an unchanged NR2003 reproduction.

Source entry starts at 1,370 m and reaches the limiter at 2,087.57 m. The
limiter ends at 306.78 m after start/finish. The exit stays on PIT0 through
the later of the 1,000 m merge trigger and 1,038 m apron-hold marker, followed
by an authored 60 m blend to the retained reference groove. All stations in
this paragraph use the NR reference distance. The source's venue year has
not been independently established; the existing early-period scenery remains
an approximation.

## Period scenery

The first pass targets the original 2000s appearance: long blue/yellow lower
grandstands, turn-one and turn-four end sections, the smaller original central
upper stand, and a low blue-roofed suite strip. The two large side towers added
for the 2011 Cup race are absent. The model uses 32 lower seating rows and 33
central upper rows as an approximate structural guide, not a seat-capacity audit.

The infield has paired angular blue-roof garage compounds, transporters, low
media/utility buildings, a victory-lane canopy, two static scoring pylons and a
visual small oval in the frontstretch lawn. Catch fencing and floodlight poles
follow the imported outer wall. Camping terraces, perimeter access roads, grass
parking lanes and shaped wooded hills complete the setting.

References inspected 23 October 2026:

- [INDYCAR's 2007 Meijer Indy 300 gallery](https://www.indycar.com/photos/gallery?g=1869)
  and its [race-day overview](https://d2i8ejbvsgsqtt.cloudfront.net/gallery/indycar/kentucky/2007/20070811-spayne/med/08SP1000-4613.jpg):
  original lower seating profile, blue roofs, fencing, infield lawn and open
  countryside before the Cup-era expansion.
- [Earlier aerial photograph](https://www.city-data.com/picfilesv/picv35349.php):
  blue/yellow seating bands, original central tower, angular garage compounds,
  short oval, outer grass terraces and wooded landscape. The photo is undated;
  its original seating configuration is used as visual evidence, not an exact
  year attribution.
- [ESPN's February 2011 track guide photograph](https://www.espn.com/espn/thelife/photos/gallery/_/id/6116413/image/13/kentucky-speedway-nascar-track-guide-gallery):
  closer view of blue/yellow seating, long suite strip and original central
  upper stand. The article date is not assumed to be the photograph date.
- [July 2011 expansion report](https://roundaboutmadison.com/InsidePages/ArchivedArticles/Speedway/KSP135.html):
  separates the two new upper towers, expanded camping, pit-road relocation
  and new infield hospitality tower from the earlier appearance.
- [Official seating diagram](https://www.kentuckyspeedway.com/documents/season-seating-chart.pdf):
  cross-check for the lower 32-row sections and original central tower; later
  side-tower seating is not included in this reconstruction.

Meshes, shaders and the infield material mask are authored locally; source
photographs are not bundled or used as textures. Building dimensions, stand
extents, roof colours, paddock placement and terrain profiles are approximate.
This is a recognisable first scenery pass, not a surveyed reconstruction of a
specific race weekend. Road, lateral banking and timing retain the ICR2 import;
pit geometry and session pit paths use the adaptation described above.
The small infield oval is scenery, not another supported
driving layout, and the pylon numbers are decorative.

`scenery.gd` groups procedural geometry by material and uses MultiMesh for trees.
Seating and fence shaders filter fine bands at distance. The infield and near
terraces have collision; distant hills and props are visual only. Kentucky uses
its own sky/environment and restores the shared environment and sunlight on
unload.

Rebuild and validate with Python's standard library:

```powershell
python tools/build_kentucky.py 'C:\path\to\kentucky.dat'
python tools/validate_kentucky_elevation.py 'C:\path\to\kentucky.dat'
python tools/build_kentucky_pits.py
```

The first two commands use the original **ICR2** archive. The main builder
automatically reapplies cached pits when `pit_source.json` exists. Refresh the
cache from the separate **NR2003** installation with:

```powershell
python tools/build_kentucky_pits.py --source 'C:\Papyrus\NASCAR Racing 2003 Season\tracks\Kentucky_js\Kentucky_js'
```

Godot runtime validation: `--headless --path . --script tools/validate_kentucky.gd`.
Checks cover menu restrictions, solo spawning, source banking versus collision
for each lateral road band, road/pit heights, lap timing, pit departure, reset,
scenery assembly, terrain collision and environment restoration.

`--headless --path . --script tools/validate_kentucky_pits.gd` checks all 2,174
pit route samples and both tyre tracks, all 43 complete stall footprints,
barrier clearance, limiter coverage and racing-surface exclusion. Maximum
measured route/floor height error is below 0.001 m.

`--headless --fixed-fps 120 --path . --script tools/validate_kentucky_pit_drive.gd`
drives the real player physics through the approximately 1,984 m approach,
service lane and exit. The validated traversal completed with zero wall impacts
or unsupported suspension ticks. This is a low-speed geometry check, not
opponent AI.

`tools/capture_kentucky.gd` captures overview, grandstand, turn, infield, pit and
real cockpit/mirror views to `tmp/kentucky_*.png`.

Future work: refined scenery dimensions/detail, opponent paths and pacing, then
race validation before enabling additional `supported_session_modes`.
