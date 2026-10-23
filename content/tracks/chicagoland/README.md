# Chicagoland Speedway — first scenery pass

Choose **Chicagoland Speedway (Placeholder)** in Race Weekend setup, then
**Private Testing**. No opponents or pace car are required. Other session modes
remain disabled until AI paths and race behaviour are developed.

The supplied `Chicagln.dat` contains `Chicagln.trk`: a 2,407.070 m circuit with
15 source sections. The native layout, including the curved backstretch, cubic
elevations and banking transitions are preserved. Sampled road banking ranges
from 5.080 to 18.148 degrees; both main turn complexes peak at 18.148 degrees.
These figures describe the supplied ICR2 geometry, not independently verified
2001 venue dimensions.

Rendering and collision use identical source heights sampled approximately
every two metres, including source section boundaries. A uniform vertical shift
keeps paving above the placeholder ground without changing slopes. The apron
includes the last source control line at lateral 15.24 m; pit extensions beyond
source coverage hold that line's height.

Includes basic paving, apron, outer collision wall, finish markings, ordered lap
timing, inspection cameras and a simple pit lane with one player stall. Constant
16.4592 m road width, pit footprint and scenery remain provisional. `source.json`
records source provenance and assumptions; `banking.json` records sampled heights
and slopes. The original DAT stays outside the project. No original textures,
scenery or LP opponent profiles are imported. The `ai/` directory holds shared
session paths and timing gates only.

## Period scenery

The first pass targets the opening-era 2001–2003 appearance: blue frontstretch
seating, a yellow upper centre with two chequered flags, shallow turn-one/four
end sections and the original central glass-fronted press/suite building. The
authoring uses 66 main seating rows and 32 end-section rows as approximate
proportions, not a seat-capacity audit. The large two-storey glazed box, smaller
blue upper box, support columns, lift towers and roof fixtures are separate
procedural geometry.

The infield has four blue-roof garages arranged in two pairs, transporter aprons,
a central media building, utility buildings, a victory-circle canopy and a static
scoring pylon. Long camping lanes and motorhomes occupy the back half and turn
ends. Catch fencing follows the imported outer wall. Raised grass camping banks
along the curved backstretch, perimeter roads, open grass parking, retention
ponds and sparse distant trees complete the setting.

References inspected 23 October 2026:

- [Heidi Walczak's 2002 Tropicana 400 grandstand photograph](https://www.carsandracingstuff.com/library/c/chicagolandspeedway02.jpg),
  identified in [the Crittenden Automotive Library](https://www.carsandracingstuff.com/library/c/chicagolandspeedway.php):
  original blue/yellow seating, chequered flags, exposed framing, glass-fronted
  central tower, smaller upper box and stand-top fixtures.
- [NASA-attributed satellite view](https://www.carsandracingstuff.com/library/c/chicagolandspeedway01.jpg)
  from the same library: four-garage layout, landscaped central axis, infield
  camping lanes, short end stands and open turns. The capture date is not
  established, so it supplies layout context rather than an exact year claim.
- [NASCAR's aerial photograph](https://cf.nascar.com/nascar-galleries/gallery-images/2017/08/24/big_thumbnail/Chicagoland_Aerial.jpg)
  in its [track gallery](https://www.nascar.com/gallery/chicagoland-speedway/):
  surrounding grass parking, outer camping ridges, circulation roads and ponds.
  Later race-week branding and lighting are not copied into the period model.
- [Official track facts](https://www.chicagolandspeedway.com/track-history/):
  grandstand scale and four-garage arrangement. Current published capacity or
  suite counts are not treated as an exact opening-year seating specification.
- [Musco's installation chronology](https://www.musco.com/nascar_quick-facts/)
  dates Chicagoland's full race lighting to 2008, consistent with the
  [September 2007 announcement](https://www.dailyherald.com/20070925/other-sports/joliet-speedway-to-install-lights-for-nascar-races/).
  This model retains the modest grandstand fixtures visible in the 2002 photo
  and omits the later perimeter floodlight system.

All meshes, shaders and SVG material masks are authored locally; reference
photographs are not bundled or used as textures. Stand dimensions, building
positions, seating graphics, terrain profiles and outer grounds are approximate.
This is a recognisable first pass, not a surveyed reconstruction of a specific
race weekend. Existing oval geometry, lateral banking, pit footprint, session
paths and timing data are unchanged. The provisional pit dimensions still need
their own accuracy pass, and pylon numbers are decorative.

`scenery.gd` groups meshes by material and uses MultiMesh for distant trees.
Seat and fence shaders filter fine patterns at distance. Infield ground and
near grass banks have collision; buildings, ponds and distant props are visual
only. Chicagoland uses its own sky/environment and restores the shared
environment and sunlight when unloaded.

Rebuild and validate with Python's standard library:

```powershell
python tools/build_chicagoland.py 'C:\path\to\Chicagln.dat'
python tools/validate_chicagoland_elevation.py 'C:\path\to\Chicagln.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_chicagoland.gd`.
Checks cover menu restrictions, solo spawning, collision banking for each lateral
road band, road/pit heights, ordered lap timing, pit departure, reset, scenery
assembly, grass-bank collision and environment restoration.

`tools/capture_chicagoland.gd` captures overview, grandstands, turn one,
backstretch, camping, infield, pits and real cockpit/mirror views into
`tmp/chicagoland_*.png`.

Future work: refined scenery detail and road/pit boundaries, opponent paths and pacing,
then race validation before enabling additional `supported_session_modes`.
