# Atlanta scenery and solo testing

Choose **Atlanta Motor Speedway (Placeholder)** in Race Weekend setup, then
**Private Testing**. Opponents, qualifying and racing remain disabled until
their AI data and race behaviour are developed.

The supplied `atlan99.dat` contains `atlan99.trk`: a 2,452.141 m circuit with
17 source sections. The native plan, frontstretch bends, cubic elevation
profiles and banking transitions are retained. Measured road banking ranges
from 4.953 to 24.069 degrees; both main turn complexes peak at 24.069 degrees.
These are measurements of the supplied ICR2 geometry, not independent
verification of the 2001 venue dimensions.

The rendering and collision mesh use identical source heights sampled about
every two metres, with source section boundaries included. One uniform vertical
offset keeps the paving above the placeholder ground without changing slopes.
`source.json` records the source hash and import assumptions; `banking.json`
records sampled edge heights and banking. The original DAT stays outside the
project, and no original textures, scenery or opponent profiles are imported.

Includes a 15.24 m road, apron, outer collision wall, start/finish markings,
ordered lap timing, inspection cameras and a simple pit lane with one player
stall. Road boundaries, pit layout and scenery remain provisional. The two
inner source elevation lines have identical profiles; pit extensions beyond
their coverage hold the innermost source height. The `ai/` directory contains
shared reference paths and timing gates only, not opponent driving data.

Rebuild and validate with Python's standard library:

```powershell
python tools/build_atlanta.py 'C:\path\to\atlan99.dat'
python tools/validate_atlanta_elevation.py 'C:\path\to\atlan99.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_atlanta.gd`.
Checks include menu restrictions, solo spawning, collision banking and road/pit
heights, ordered lap timing, pit departure and reset.

## April 2013 scenery reference

The main grandstand follows the April 2013 Google Street View panorama at the
start/finish line: [trackside reference](https://www.google.com/maps/@?api=1&map_action=pano&pano=DVMvU5qM8YDaEpSbNbPIjQ&heading=333&pitch=0).
It has silver bleachers, stair aisles, a red lower fascia, exposed supporting
columns, two levels of dark suite glazing, cream roof fascia, red venue lettering
and repeated rooftop floodlights. Fifty bays follow the imported frontstretch
bends. Dimensions and details are approximations adapted to the existing oval.

The Turn 4 end continues through eight additional lower bleacher bays. A separate
level, 126 m wide glass-fronted block recreates the distinctive building in the
user's April 2013 reference: six glazed tiers, pale mullions and transoms, tan
projecting plinth, a lower window band with a solid central panel, side glazing,
and eleven rooftop floodlight banks. Seating follows the bend independently of
the straight building facade. Placement and dimensions are visual approximations,
with the existing track surface and wall left intact.

The former Turn 3 Elliott grandstand is also present, following the supplied
2008 iRacing screenshot rather than today's cleared site. Forty-eight rows of
silver bleachers wrap the backstretch end of the corner on exposed cross-braced
steel framing. A continuous elevated single-tier glass suite band has cream
fascia and red Atlanta Motor Speedway lettering. Its bays are sampled along the
outer wall, with curved decks and roof sections sharing their edges. The stand
ends before the separate Turn 4 suite block. Extents and dimensions are visual
approximations; no iRacing assets or textures are included.
Historical context: [2008 Elliott grandstand announcement](https://www.theautochannel.com/news/2008/01/17/075317.html).

The former Weaver backstretch stand is represented by 34 seating bays (476 m)
with 36 terraced rows and a central pale skybox building. The supplied historical
image guides its horizontal glazing bands and projecting floor slabs; the four
window levels and dimensions are approximations. A separately modeled, textured
earth bank supports the seating and extends 54 m past each end, tapering down to
the surrounding ground. This makes both exposed grassy end slopes visible from
the track. The bank also has collision outside the existing outer wall.
The [2005 structural assessment](https://www.ieiusa.com/wp-content/uploads/Atlanta-Motor-Speedway-Assessing-the-Damage.pdf)
identifies the Weaver grandstand and skybox. This is a reconstruction of the
requested earlier layout, not the modern backstretch parking area.

The full outer wall has inward-leaning catch fencing, following actual sampled
wall distances and elevations. The existing collision wall receives weathered
off-white paint. Asphalt uses procedural aggregate, longitudinal paving joints,
irregular tar repairs and corner rubber. Road UVs follow cumulative distance and
cross-track metres, with curvature controlling the rubber strength. All imported
road geometry, banking and collision triangles remain unchanged.

Scenery meshes are batched by material. Reused mesh/fence helpers and turf shading
live under Homestead; Atlanta supplies its own stand design and road/wall shaders.
Reference imagery is not packaged as game textures. The existing placeholder
session restriction remains in force until opponent data is available.

`tools/capture_atlanta.gd` captures overview, pits, trackside grandstand, front
elevation, corner, Turn 3 grandstand, Turn 4 suite and backstretch views to `tmp/atlanta_*.png`. Runtime validation also checks
that scenery builds and road wear distinguishes straight and corner sections.

Future work: detailed pit/road boundaries, opponent paths and pacing,
then race validation before enabling additional `supported_session_modes`.
