# Kentucky Speedway — first scenery pass

Choose **Kentucky Speedway (Placeholder)** in Race Weekend setup, then **Private
Testing**. No AI opponents or pace car are needed. Other session modes remain
disabled until opponent driving data and race behaviour are developed.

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
includes the last source control line at lateral 14.8336 m, and pit extensions
beyond coverage hold that line's height.

Includes basic road, apron, outer collision wall, finish markings, ordered timing,
inspection cameras and a simple pit lane with one player stall. Constant 21.336 m
road width and pit footprint are provisional. `source.json` records
provenance and assumptions; `banking.json` records road-edge and lateral-band
heights and slopes. The original DAT stays outside the project. No source art or
LP opponent profiles are imported. The `ai/` directory holds shared session paths
and timing gates only.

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
specific race weekend. Existing road, lateral banking, pit geometry, session
paths and timing data are unchanged; the provisional pit footprint still needs
its own accuracy pass. The small infield oval is scenery, not another supported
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
```

Godot runtime validation: `--headless --path . --script tools/validate_kentucky.gd`.
Checks cover menu restrictions, solo spawning, source banking versus collision
for each lateral road band, road/pit heights, lap timing, pit departure, reset,
scenery assembly, terrain collision and environment restoration.

`tools/capture_kentucky.gd` captures overview, grandstand, turn, infield, pit and
real cockpit/mirror views to `tmp/kentucky_*.png`.

Future work: refined scenery dimensions/detail and pit layout, opponent paths and pacing, then
race validation before enabling additional `supported_session_modes`.
