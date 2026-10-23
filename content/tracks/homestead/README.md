# Homestead-Miami scenery and solo testing

Choose **Homestead-Miami Speedway (Placeholder)** in Race Weekend setup, then
**Private Testing**. No opponents or pace car are needed. Other session modes
remain disabled until AI paths and race behaviour are developed.

The supplied `Miami.dat` contains `miami.trk`: a 2,421.590 m oval with 16 source
sections. The import preserves its native plan and cubic elevation profiles,
including banking transitions. Racing-surface banking ranges from 2.593 to
6.177 degrees; both turn complexes peak at 6.177 degrees. These are measurements
of the supplied ICR2 geometry, not independently verified 2001 venue dimensions.

Road rendering and collision share the same sampled geometry, with section
boundaries included. A uniform vertical translation keeps the lowest paving
above the placeholder ground without changing any slopes. `source.json` records
the archive hash, elevation method and offset; `banking.json` records sampled
road-edge heights and banking. The original archive remains outside the project.

Includes a textured road, apron, outer collision wall, start/finish markings,
ordered timing gates, inspection cameras and simple frontstraight pit access
with one player stall. The constant 22.86 m road width, pit footprint and scenery
are provisional. Pit paving follows the DAT's flat infield elevation records.
No source textures, scenery or LP opponent profiles are imported. The `ai/`
directory contains shared session reference paths and timing gates only.

The authored scenery follows the supplied trackside and Google Maps photographs:

- A 700 m frontstretch grandstand, fifty rows of blue/cream seating, open steel
  supports, stairs, aisle rails, floodlights and a cream/teal terrace building.
- A continuous catch fence sampled from the actual wall geometry, including
  nonuniform source section boundaries, with inward-leaning upper posts.
- Weathered turquoise outer-wall paint and frontstretch venue lettering.
- A collidable frontstretch pit wall with its track-facing side 30 m inward
  from the outer wall, 1.10 m high and 0.45 m thick. A textured, approximately
  6 m grass verge lies between the racing apron and the wall (on the driver's
  left). The roughly 404 m wall stops short of both pit access transitions;
  the verge tapers at the ends. Offset and dimensions are authored estimates.
- Dry Florida turf, two infield lakes, a winding road course, service lanes,
  paddock hardstanding and low garages, adapted to the imported oval footprint.
- A deterministic row of varied palms outside the backstretch, built from
  tapered trunks and folded/serrated frond geometry.
- Asphalt aggregate, longitudinal paving seams and feathered high/low rubber
  bands that strengthen through corners using measured plan curvature.

These are visual approximations, not a surveyed recreation. Infield roads and
lakes are scenery, not a second driveable course. Scenery does not change the
imported racing surface, collision wall, banking, pit route or session support.
Meshes are batched by material; shaders provide repeatable detail without large
texture downloads. The track has its own daylight/sky configuration.

Additional visual references (reviewed 19 October 2026):

- [Speedway facility facts](https://www.homesteadmiamispeedway.com/track-history/)
  for the terrace, fencing, palms and two infield lakes.
- [Grandstand photographs](https://www.sharingmyinsight.com/travel/nascar-homestead-miami-speedway)
  for the cream/blue seating blocks and horizontal suite glazing.
- [SVRA aerial reference](https://www.svra.com/wp-content/uploads/2013/12/Homestead-Track-Photo.pdf).

All scenery geometry and procedural materials are authored locally; the reference
photographs are not redistributed as game textures.

Rebuild and validate with Python's standard library:

```powershell
python tools/build_homestead.py 'C:\path\to\Miami.dat'
python tools/validate_homestead_elevation.py 'C:\path\to\Miami.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_homestead.gd`.
It checks menu restrictions, solo spawning, source banking versus collision,
road/pit contact heights, ordered lap timing, pit departure, reset and scenery
construction. `tools/capture_homestead.gd` renders overview, pits, grandstand,
palms, corner rubber and top-down infield views into `tmp/homestead_*.png`.

Future work: refined road/pit boundaries, AI paths and pacing,
and race validation. Enable additional `supported_session_modes` when ready.
