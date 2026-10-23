# Richmond: early-2000s scenery first pass

Choose **Richmond International Raceway (Placeholder)** in Race Weekend setup,
then **Private Testing**. Opponent practice, qualifying and races remain disabled
until AI driving data and race behaviour are developed.

The supplied `nrichmon.dat` contains `nrichmon.trk`: a 1,207.546 m circuit with
18 source sections. Its plan, cubic elevation profiles, banking transitions and
longitudinal undulations are retained. Sampled road banking ranges from 2.148 to
14.820 degrees, with peaks of 14.518 degrees in turns 1–2 and 14.820 degrees in
turns 3–4. These values describe the supplied ICR2 track, not independently
verified dimensions of the 2001 venue.

Rendering and collision use identical source heights, sampled approximately
every two metres plus all source section boundaries. A uniform vertical offset
keeps the lowest paving above the placeholder ground without altering slopes.
The 6.5 m apron explicitly includes the source cross-slope break at lateral
15.24 m. Pit extensions beyond the source coverage hold that innermost height.

Includes road, apron, outer collision wall, finish markings, ordered lap timing,
inspection cameras and a simple frontstretch pit lane with one player stall.
Constant 24.2824 m road width, pit layout and scenery dimensions are provisional.
`source.json` records the source hash and import assumptions; `banking.json`
records sampled edge heights and banking. The original archive stays outside
the project. No original textures, scenery or LP opponent profiles are imported.
The `ai/` directory holds shared session reference paths and timing gates only.

## Scenery and period choices

`scenery.gd` builds an early-2000s interpretation around the imported oval:

- Lower Capital, Commonwealth and Veranda frontstretch seating, with a modest
  press box and suite buildings. The much taller 2007 Commonwealth Tower is
  deliberately absent.
- Dogwood seating and suites around turns one and two, Henrico lower seating
  and its upper backstretch tier, and Old Dominion/Colonial turn-three and
  turn-four stands. This preserves the enclosed bowl lost in later removals.
- Aluminium bleacher rows, aisles, railings, exposed steel supports, continuous
  catch fencing and daylight floodlight structures.
- A graded infield, garages, media building, hauler parking, fuel canopy,
  utility buildings and a simple scoring pylon. Its numbers are decorative,
  not connected to session timing.
- Mown green grass, instanced deciduous trees and a low wooded Virginia sky.

This is a period-inspired first pass, not a surveyed reconstruction of a
particular race weekend. Stand positions and the broad silhouette follow the
references; row counts, heights, individual suite blocks, building footprints,
tree placement and paddock details are authored approximations. The mixed-date
seating chart is used for stand names and locations, not as a 2001 blueprint.
The infield is intentionally the older utilitarian layout, without the modern
fan-zone redevelopment. No downloaded photographs or map tiles are bundled.

`bleachers.gdshader` filters row stripes over each pixel to avoid distant row
shimmer, including in cockpit mirrors. `catch_fence.gdshader` similarly filters
wire detail. `infield_layout.svg` is an authored channel mask: red paving,
green parking markings and blue concrete. `grounds.gdshader` applies these to
the same graded surface as the grass, avoiding overlapping paving planes.
Buildings, stands and fence wires are visual props; the original outside wall
remains the track barrier. The graded ground has collision. Scenery adds no AI
or racing-line data. Richmond's duplicated environment and sunlight adjustment
are restored when the track is removed, leaving other circuits' settings intact.

Reference trail:

- [1998 track photographs reproduced by Daily Downforce](https://dailydownforce.com/does-nascar-have-an-attendance-problem/):
  old Veranda press box, bare aluminium seating and the enclosed stadium form.
- [Older seating chart from Vivid Seats](https://www.vividseats.com/richmond-international-raceway-tickets/venue/1420)
  ([chart image](https://d2o50i5c2dr30a.cloudfront.net/5c901c6f-496c-403c-91ec-19fa9fdf3e19.jpg)):
  stand names and locations, including Henrico and Old Dominion; this chart also
  contains the later Commonwealth Tower, excluded from this build.
- [WTVR, January 2016](https://www.wtvr.com/2016/01/05/rir-to-remove-backstretch-seating):
  remaining backstretch seating removed in 2016 after earlier removals in 2013.
- [Racing News, January 2016](https://racingnews.co/2016/01/07/richmond-international-raceway-removing-grandstands/):
  identifies the Henrico Tower removal in October 2013.
- [Motorsport.com, Richmond spotlight, 2007](https://au.motorsport.com/nascar-cup/news/richmond-int-l-raceway-jeff-burton-spotlight/2141052/):
  dates the new Commonwealth Tower to 2007, outside this scenery's period.

## Validation

Rebuild and validate with Python's standard library:

```powershell
python tools/build_richmond.py 'C:\path\to\nrichmon.dat'
python tools/validate_richmond_elevation.py 'C:\path\to\nrichmon.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_richmond.gd`.
Checks cover menu restrictions, solo spawning, road/pit collision heights,
collision banking, ordered lap timing, pit departure, reset, period scenery
construction and environment restoration. `tools/capture_richmond.gd` captures
overview, frontstretch, backstretch, Dogwood, infield, pit and real cockpit/mirror
views into `tmp/richmond_*.png` using the normal game scene and static batching.

Rebuilding geometry does not regenerate the separate scenery scripts or mask.
Future work: refine period measurements and textures, road and pit boundaries,
opponent paths and pacing, then race validation before enabling additional
`supported_session_modes`.
