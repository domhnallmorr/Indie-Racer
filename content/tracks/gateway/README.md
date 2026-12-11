# Gateway International Raceway — scenery and NR2003 pits

Choose **Gateway International Raceway (Placeholder)** in Race Weekend setup.
Practice, Qualifying and Race use the shared open-wheel AI. Private Testing is
available for solo driving.

The supplied `Gateway_98.dat` contains `gateway.trk`: a 2,011.662 m circuit with
29 source sections. Native plan geometry, cubic elevations and banking
transitions are retained, including the different turn complexes. Sampled road
banking ranges from -0.026 to 10.944 degrees; turns 1–2 peak at 10.944 degrees and
turns 3–4 at 9.103 degrees. These measurements describe the supplied ICR2 geometry,
not independently verified 2001 venue dimensions.

Rendering and collision share source heights, sampled approximately every two
metres with source section boundaries included. A uniform vertical translation
keeps the paving above the placeholder ground without changing slopes. The retained
racing surface includes the native banking and longitudinal elevations. The
provisional apron is replaced by the NR2003 pit perimeter
described below, with its inner seam welded to the retained racing edge.

Includes road, outer collision wall, finish markings, ordered lap timing,
inspection cameras and NR2003-derived pit access with 43 stall anchors. The
18.1864 m racing width is retained; scenery remains approximate. `source.json`
records source provenance and assumptions; `banking.json` records sampled road
heights and banking. The source archive stays outside the project.

## Opponent AI

The Godot groove and passing limits use the matching `gateway_js` `race.lp`,
`minrace.lp` and `maxrace.lp` lateral samples. The importer maps their positions
by normalized lap distance and uses the same variable inner road edge as the
pit lane. Paths follow the retained lateral elevation bands. Initial open-wheel
pace is estimated from curvature and local banking.

Run `python tools/build_gateway_ai.py` to rebuild from the cached laterals.
Pass `--lp-dir <gateway_js folder>` to refresh them from the original files.

## NR2003 pit lane

The user-supplied `gateway_js.dat`, `pit0.lp` and adjacent `track.ini` provide
numeric pit geometry: 55 PTF sections, a 689-sample PIT0 lateral route, 43 regular
stall poses, a pace-car stall and a **40 mph / 64.37376 km/h** limit. Material
boundaries, painted lines, grass islands, concrete service paving and low pit
walls come from decoded descriptors; the game creates its own meshes and colours.
The original archive, artwork and LP speed values are not bundled.

The source lap is 2,066.020 m, while the retained ICR2 lap is 2,011.662 m.
Longitudinal positions are normalized to the retained lap. A rigid registration
(rotation and translation, no scale fit) is followed by local inner-edge
alignment to keep source lateral widths in metres. The source inner racing edge
varies by section; it is welded to the existing ICR2 inner edge. The original
placeholder apron is removed because it overlaps Gateway's close-set pit wall
and travel lane. Plan tangents blend over 6 m; heights blend over 12 m from the
retained road into source pit heights translated upward by 0.25 m. This is an
adaptation to the retained oval, not an exact transplant of the NR2003 oval.

The route includes the turns-three/four approach and turns-one/two exit. Source
limiter start/end stations are 1,841.68 m and 231.54 m across start/finish; the
exit stays on the source route through the 643.39 m apron merge marker before
joining the racing reference at 698.82 m. These are NR2003 source distances.
The adapted route is approximately 1,474 m long. All 43 stalls have bay marks,
collision support and pit/limiter coverage. The player uses the first stall.

`pit_source.json` stores numeric descriptors and source hashes for repeatable
builds without the external game installation:

```powershell
# Refresh the compact numeric source from the supplied folder:
python tools/build_gateway_pits.py --source 'C:\path\to\gateway_js'
# Reapply it to the existing ICR2 oval:
python tools/build_gateway_pits.py
```

`build_gateway.py` automatically reapplies this pit layout after rebuilding the
base oval when `pit_source.json` is present. The pit builder preserves the racing
mesh, reference lap, outer wall, timing and unrelated session settings.

## Period scenery

The scenery targets the early-2000s Gateway appearance: silver frontstretch
bleachers with a small press box, separate curved turn-one/two seating, raised
concrete mezzanines, lift towers and a long glazed suite building. The authored
52 frontstretch rows and 45 turn rows are approximate visual proportions, not a
seat-capacity audit.

The infield includes the original winding road-course footprint, a long pale-roof
garage, smaller utility buildings, transporters, a victory-lane canopy, static
scoring pylon and motorhomes inside the broad turns-three/four loop. Catch fencing
and floodlights follow the imported oval wall. The adjacent drag strip has staging
paving, barriers, independent bleachers and a small control tower. A divided road,
low warehouses and sparse trees provide the flat industrial setting. The
backstretch service gates and loading docks provide additional landmarks.

The paved surfaces reuse the project's asphalt and concrete textures. Gateway's
road material follows the imported racing line for the rubbered-in groove, with
paving seams, tar repairs and separate concrete wall joints. A starter's stand
and Gateway wall lettering mark the timing stripe, with a dedicated TV1 shot.
Occupied pit stalls have team-colour timing shelters and numbered boards on the
service apron. Grandstand spectators appear during races.

Races start in daylight and progress through dusk to floodlights based on race
length. The existing oval poles and low pit-apron fixtures light the circuit and
service lane. Practice, qualifying and private testing use daylight.

References inspected 23 October 2026:

- [The Korte Company's original construction record](https://www.korteco.com/construction-projects/gateway-international-raceway/)
  describes the original oval, drag strip, road course and grandstand facilities,
  and specifically records the 1999 turn-two seating improvements, raised
  concrete mezzanine and elevators.
- Its [period aerial photograph](https://www.korteco.com/wp-content/uploads/2018/03/gatewaytrack2.jpg)
  supplies the original infield loop, garage/paddock arrangement, motorhome
  placement, frontstretch seating and open backstretch. Its
  [CART race photograph](https://www.korteco.com/wp-content/uploads/2018/03/gatewaytrack1.jpg)
  supplies the exposed bleacher framework, compact press box and fencing.
  Neither image is assigned an exact race date here.
- [A later satellite view](https://www.myracingcareer.com/images/tracks/gateway_600.jpg)
  cross-checks the relative positions of the oval, curved turn seating, adjacent
  parallel drag strip and highway. It is used for layout context rather than
  treating all present-day details as period-correct.
- [NASCAR's venue history](https://www.nascar.com/news-media/2022/06/02/gateway-101-story-lines-qualifying-format-history-and-more/)
  distinguishes the original Gateway International Raceway from later reopening,
  karting and World Wide Technology branding. Modern branding and the Kartplex
  are not part of this pass.

All meshes, shaders and the layout mask are authored locally. Reference images
are not bundled or used as textures. Stand extents, building dimensions, roof
colours, road-course curves, drag-strip placement and distant structures are
approximate. This is a recognisable first pass, not a surveyed reconstruction of
a specific race weekend. The scenery pass preserves the oval geometry, lateral
banking and timing. The subsequent pit refinement updates the pit paths and footprint. The roval and drag strip are
scenery, not supported alternate racing layouts; scoring-pylon numbers are
decorative.

`scenery.gd` batches procedural meshes by material and uses MultiMesh for trees.
Filtered seat and fence shaders keep fine detail readable at distance. Infield
ground and near perimeter grading have collision; buildings and distant props
are visual only. The verge slopes down from the imported road embankment to the
flat floodplain. Gateway's sky and lighting use a private environment that
restores the shared environment and sunlight when the track unloads.

Rebuild and validate using Python's standard library:

```powershell
python tools/build_gateway.py 'C:\path\to\Gateway_98.dat'
python tools/validate_gateway_elevation.py 'C:\path\to\Gateway_98.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_gateway.gd`.
Additional pit checks: `--headless --path . --script tools/validate_gateway_pits.gd`
and `--headless --fixed-fps 120 --path . --script tools/validate_gateway_pit_drive.gd`.
They check route/tyre/stall collision support, barrier clearance, speed-zone
coverage and a complete low-speed physics traversal.

Checks cover menu restrictions, solo spawning, collision banking for each lateral
road band, road/pit heights, ordered lap timing, pit departure, reset, scenery
assembly, perimeter collision and environment restoration.

`tools/capture_gateway.gd` captures overview, grandstands, turn-one seating,
backstretch, infield, drag strip, pit lane, entry, exit, stalls and real cockpit/mirror views into
`tmp/gateway_*.png`.

Future work: refined scenery detail, opponent paths and pacing, then
race validation before enabling additional `supported_session_modes`.
