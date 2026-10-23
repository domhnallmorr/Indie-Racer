# Phoenix placeholder

Choose **Phoenix International Raceway (Placeholder)** in Race Weekend setup,
then **Private Testing**. No AI files or opponent cars are required.

The player uses the current dynamic suspension profile shared with Indianapolis
and Texas, including wheel travel, live anti-roll bars and pit suspension setup.
Mechanical settings are saved separately for Phoenix.

The supplied PHOENIX.DAT's PHOENIX.TRK provides the historical plan, including
the dogleg, at native scale (1,609.802 m). The source archive stays outside the
project. `source.json` records its hash and the import assumptions.

Includes drivable road and apron, an outer collision wall, simple frontstraight
pit access, one player stall, start/finish markings, ordered lap timing and
inspection cameras. Banking, transitions and longitudinal elevations come from
the DAT's TRK cubic elevation records, with linear interpolation between its
three lateral control lines. The sampled racing-surface bank ranges from about
-0.50 to 11.50 degrees. A single vertical offset keeps the pavement above the
placeholder ground without changing slopes. Width, pit layout and surroundings are placeholders;
this is not a complete recreation of the 2001 venue.

The 2001-inspired pit exit now continues around Turns 1–2: a 3.3 m apron,
5 m grass separator and 10 m paved exit lane, tapering into a merge between
430 and 700 m after the finish line. The outside grass separator ends at 460 m,
opening a paved merge, while grass on the infield side connects to the broad
backstraight verge. The inner wall stays set back throughout this transition.
Dimensions are approximate. The apron
uses the Indianapolis-style cubic crossfall to match the banking tangent at
the road and flatten at the grass. Racing-surface elevations are unchanged.
`tools/phoenix_pit_out.py` updates geometry and the pit reference route together;
the main Phoenix builder calls it automatically. The original stall, pit entry
and speed-limit zone are retained. Interior walls follow the new lane edge.

Authored scenery in `scenery.gd` adds concrete interior collision walls along
the apron and behind the pit lane, leaving the pit merges open. The outside wall
carries a 3.4 m catch fence with steel posts, rails and an inward angled top.
The entire infield is paved, with a level central tarmac area grading into the
imported perimeter elevations and matching drivable collision. These additions
are generated from the road strips in the editor and at runtime, so rebuilding
the imported geometry retains them. Fence mesh is visual only.

The interior wall is set back behind a 13 m grass verge from the Turn 2 pit-out
merge, along the backstraight and around Turns 3–4 to pit entry. The verge
tapers at both ends and shares its inner boundary with the wall and infield
paving. Its collision surface follows the apron edge elevations.

`turn1_suites.gd` adds the pair of grey Turn 1 suite wings, with dark horizontal
window bands based on the supplied reference photo. Each roof has a small
five-row grandstand under an open-sided canopy, with guardrails and exterior
stairs. The enclosed central connection, dimensions and later rooftop layout
are authored approximations, not a surveyed historical reconstruction. The
complex sits outside the catch fence and uses meshes grouped by material.

`front_grandstands.gd` adds three separate frontstraight bleacher stands from
the end of Turn 4 toward the suites. The middle stand is longer and carries a
finish-line booth based on the supplied photograph, including its raised
supports, two main storeys, projecting center bay and upper control room.
Each stand has 24 seating rows, aisles, end stairs, rear bracing and seven
small animated flags in distinct colours. Placement and dimensions are
authored approximations; these structures are scenery outside the wall.

Phoenix overrides the shared city sky with `desert_sky.tres`: a continuous
procedural mountain panorama with brown foreground ridges, hazy distant ranges
and a muted desert sky inspired by the reference images. It is an artistic
backdrop, not surveyed terrain. `desert_ground.gdshader` supplies mottled dry
soil around the circuit. The environment is duplicated for this track so the
shared sky resource used by other venues is unaffected.

`turn4_hill.gd` adds nearby three-dimensional terrain outside Turn 4, inspired
by the supplied track-level screenshot. The rounded, irregular hill rises
about 65 m and has dry soil, instanced desert scrub and scattered rocks.
Its dimensions and placement are authored approximations. It is visual scenery
beyond the outside wall, with no changes to the racing surface or banking.

The same terrain builder also creates `BackstretchHill`, a separate, roughly
38 m high ridge visible from Turn 2 exit. Its elongated crest has gentler
undulations than the Turn 4 hill, with dry soil and scattered desert scrub.
Open ground separates the two hills, preserving the gap in the reference.

`turn4_bridge.gd` adds an interpreted Goodyear Eagle pedestrian bridge at
Turn 4 exit, before the first frontstraight stand. Navy advertising panels,
steel girders, braced supports and switchback stair towers form a plausible
structure based on the supplied ICR2 screenshot; it is not a verified replica.
The bridge underside clears the outside road edge by 7.7 m, with supports
outside the fence and behind the infield wall. A separate earth bank follows
the outside of the circuit from the Turn 3/4 apex to Turn 4 exit, tapering over
45 m at each end. The bridge and bank are visual scenery.

The road mesh and collision use the same source heights. Apron and pit paving
also follow those elevations; beyond the innermost source control line (15.24 m),
pit extensions hold that line's height. `banking.json` records sampled road-edge
heights and banking for verification. No authored banking ramps remain.

Format interpretation follows the cubic altitude calculation in
[ICR2Tools](https://github.com/skchow03/icr2tools/blob/main/icr2_core/trk/trk_utils.py).

The `ai/` folder currently holds shared session reference paths and timing gates
only. There is no AI racing line or speed profile. Practice with opponents,
qualifying and races are disabled by `supported_session_modes` in the manifest.
Existing tracks without that field retain all session modes.

Rebuild geometry using Python's standard library:

```powershell
python tools/build_phoenix.py 'C:\path\to\PHOENIX.DAT'
```

Future work: detailed surfaces and scenery, historical pit layout, opponent
paths/pacing and race validation. Enable additional session modes only when
their required data is ready. This package is one step toward the full 2001
schedule; it does not add the other missing venues.
