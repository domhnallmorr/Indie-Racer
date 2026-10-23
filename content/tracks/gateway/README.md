# Gateway International Raceway — first scenery pass

Choose **Gateway International Raceway (Placeholder)** in Race Weekend setup,
then **Private Testing**. No AI opponents or pace car are required. Other session
modes remain disabled until opponent paths and race behaviour are developed.

The supplied `Gateway_98.dat` contains `gateway.trk`: a 2,011.662 m circuit with
29 source sections. Native plan geometry, cubic elevations and banking
transitions are retained, including the different turn complexes. Sampled road
banking ranges from -0.026 to 10.944 degrees; turns 1–2 peak at 10.944 degrees and
turns 3–4 at 9.103 degrees. These measurements describe the supplied ICR2 geometry,
not independently verified 2001 venue dimensions.

Rendering and collision share source heights, sampled approximately every two
metres with source section boundaries included. A uniform vertical translation
keeps the paving above the placeholder ground without changing slopes. The apron
includes the inner source control line at lateral 10.8712 m; pit extensions beyond
source coverage hold that line's height.

Includes basic road, apron, outer collision wall, finish markings, ordered lap
timing, inspection cameras and simple pit access with one player stall. Constant
18.1864 m road width, pit footprint and scenery remain provisional. `source.json`
records source provenance and assumptions; `banking.json` records sampled road
heights and banking. The source archive stays outside the project. No original
textures, scenery or LP opponent profiles are imported. The `ai/` directory holds
shared session paths and timing gates only.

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
low warehouses and sparse trees provide the flat industrial setting.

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
a specific race weekend. The oval geometry, lateral banking, pit footprint,
session paths and timing data remain unchanged. The roval and drag strip are
scenery, not supported alternate racing layouts; scoring-pylon numbers are
decorative. Pit dimensions still need their own refinement pass.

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
Checks cover menu restrictions, solo spawning, collision banking for each lateral
road band, road/pit heights, ordered lap timing, pit departure, reset, scenery
assembly, perimeter collision and environment restoration.

`tools/capture_gateway.gd` captures overview, grandstands, turn-one seating,
backstretch, infield, drag strip, pit lane and real cockpit/mirror views into
`tmp/gateway_*.png`.

Future work: refined scenery detail and road/pit boundaries, opponent paths and pacing, then
race validation before enabling additional `supported_session_modes`.
