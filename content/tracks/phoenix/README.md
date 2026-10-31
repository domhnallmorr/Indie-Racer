# Phoenix placeholder

Choose **Phoenix International Raceway (Placeholder)** in Race Weekend setup.
Practice, qualifying and races now support player-reference AI. Private Testing
remains available for solo driving.

The player uses the current dynamic suspension profile shared with Indianapolis
and Texas, including wheel travel, live anti-roll bars and pit suspension setup.
Mechanical settings are saved separately for Phoenix.

The supplied PHOENIX.DAT's PHOENIX.TRK provides the historical plan, including
the dogleg, at native scale (1,609.802 m). The source archive stays outside the
project. `source.json` records its hash and the import assumptions.

Includes drivable road and apron, an outer collision wall, simple frontstraight
pit access, 28 numbered stalls, start/finish markings, ordered lap timing and
inspection cameras. Banking, transitions and longitudinal elevations come from
the DAT's TRK cubic elevation records, with linear interpolation between its
three lateral control lines. The sampled racing-surface bank ranges from about
-0.50 to 11.50 degrees. Turn 1 has an authored elevation smoothing from 160 to
410 m after start/finish: a quintic road-midpoint profile replaces the source
dip and rebound with a gradual descent, matching source height, grade and
curvature at both ends. Every cross-section moves vertically as a whole,
preserving the original banking angles. Road, walls, apron, pit exit, reference
paths and timing gates follow the adjusted heights. `source.json` records the
profile and coefficients. A global vertical offset keeps the pavement above the
placeholder ground. Width, pit layout and surroundings are placeholders;
this is not a complete recreation of the 2001 venue.

The main-straight outer-edge rise/dip is replaced by a gradual climb from
station 1380 m (late Turn 4) through start/finish to station 142 m. A quintic
profile matches source height, grade and curvature at both ends; the outer
edge's maximum uphill grade is approximately 0.165%. Every lateral point
receives the same vertical correction, preserving the source banking and
its transitions. Road collision, adjoining pavement, walls, pit boxes and
reference paths follow the correction. The profile crosses the lap seam
continuously and is separate from the existing Turn 1 smoothing. Parameters
are recorded under `main_straight_elevation_smoothing` in `source.json`.

The 2001-inspired pit exit now continues around Turns 1–2: a 3.3 m apron,
5 m grass separator and 10 m paved exit lane, tapering into a merge between
430 and 700 m after the finish line. The outside separator is paved alongside
the pit wall up to 190 m, then grass from 190 to 460 m,
opening a paved merge, while grass on the infield side connects to the broad
backstraight verge. The inner wall stays set back throughout this transition.
Dimensions are approximate. The apron
uses the Indianapolis-style cubic crossfall to match the banking tangent at
the road and flatten at the grass. It follows the smoothed racing-surface elevations.
`tools/phoenix_pit_out.py` updates geometry and the pit reference route together;
the main Phoenix builder calls it automatically. It then runs
`tools/phoenix_pit_stalls.py` to prepare 28 individually assigned stalls at 10.5 m
station spacing, from station -110 m to 173.5 m. This spreads them about 17% farther
apart toward pit exit, with roughly 41 m between the last marking and the
limiter at station 220 m. The rear wall stays 23 m inward of the
racing inner edge through station 190 m, removing the halfway narrowing before
blending into the Turn 1 exit. The pit route clears the parked cars, and the
stall and speed-limit zones cover all boxes. Each stall has a canopy workstation
on a level equipment pad and two stacks of three spare tyres behind the rear
wall. These reuse the shared pit equipment and team-colour assignment. The
player starts in box 1 nearest pit exit; up to 27 opponents occupy the other
boxes. Larger rosters use their first 27 manifest entries, retaining their
relative race-grid order. The weekend menu and F12 preview show this capacity.
Interior walls follow the new lane edge.

Authored scenery in `scenery.gd` adds concrete interior collision walls along
the apron and behind the pit lane, leaving the pit merges open. The outside wall
carries a 3.4 m catch fence with steel posts, rails and an inward angled top.
The infield has a level central surface grading into the imported perimeter
elevations and matching drivable collision. These additions
are generated from the road strips in the editor and at runtime, so rebuilding
the imported geometry retains them. Fence mesh is visual only.

The interior wall is set back behind a 13 m grass verge from the Turn 2 pit-out
merge, along the backstraight and around Turns 3–4 to pit entry. The verge
tapers at both ends and shares its inner boundary with the wall and infield
paving. Its collision surface follows the apron edge elevations.

`infield.gd` dresses the interior for an early-2000s-inspired oval weekend:
59 RVs in five shared variants occupy two rows before the dogleg and a further
row along the run toward Turn 3, with awnings, folding chairs, flags, access
aisles and portable toilets. Their positions follow the actual inner wall:
front-row centres sit 10 m behind it, bringing the longest RV noses within
roughly 3 m of the wall. Level gravel pads sample the existing graded terrain
at their corners and close the gap with skirts, keeping the vehicles supported
visually on the sloping perimeter. Two low garage sheds and 28 transporters sit behind the frontstraight
pit workstations. A small service/media block, four hospitality tents, staff
parking, spectators and bins fill out the working paddock. Vehicle meshes reuse
the mile-oval factories and are batched with MultiMesh; other props share one mesh.
The set is visual scenery, with no new collision obstacles or changes to AI,
pit routes or the oval's walls.

The ground layout suggests road-course paving, grass islands, service lanes,
worn concrete and compacted RV hardstanding. `infield_surface.gdshader` paints
these directly onto the existing infield skin using a cached 2048-by-1152
procedural material mask. This avoids overlapping ground planes and distant
depth flicker; the physical support surface remains continuous. The road-course
paving is an artistic approximation for the oval scenery, not a traced circuit,
driveable road-course layout or complete historical reconstruction.

Historical basis and limits of this pass:

- [Phoenix's official history](https://www.phoenixraceway.com/about-phoenix-raceway/)
  dates the 11-turn, 1.51-mile infield course to summer 1991.
- [Contemporary track-news archive](https://promo.espn.com/news/tracks/archive/story/_/page/phoenix-international-raceway-news-archive)
  records permanent garages, media facilities, concessions and restrooms by
  October 1999. Its 2000 Motorhome City reports concern the southwest property;
  they do not establish the location of this infield RV row.
- [NASCAR's historical gallery](https://www.nascar.com/gallery/flashback-phoenix-raceway-changes-through-the-years/)
  documents the grass-lined apron in 2000 and the Turn 4 pedestrian bridge.
- [ENR's 2018 redevelopment report](https://www.enr.com/articles/44408-arizona-raceway-redesign-moves-to-the-finish-line)
  explicitly describes removing infield RV parking to expand the garages. It
  confirms that use before the rebuild, not an exact 2001 campsite plan.

The backstretch RV placement follows the user's recollection. Building positions,
dimensions, occupancy, road-course trace and small props are authored estimates;
the modern 2018 fan-zone and garage complex are not used as period references.
Run `tools/capture_phoenix_infield.gd -- --verify` headlessly to check all recorded
RV footprints against the infield perimeter and other recorded prop footprints
against the level interior. Without `--verify`, it saves ten overview, paddock,
RV, advertising and driver-view screenshots under `tmp/`.

The interior wall now carries a 2.7 m catch fence above its 1.05 m concrete base,
with posts every 4 m, horizontal rails and a short trackward-leaning top. It
follows the existing interior wall, including behind the pit workstations;
the main-straight pit separator remains an unobstructed concrete advertising face.
The additional fence is visual only, like the outer fence.

`advertising.gd` reuses the project's existing period sponsor artwork: five
24 m panels on the outer catch fence before the dogleg, four low-bank hoardings
at Turn 3 and four at Turn 4, 12 isolated outer-wall panels, and 26 closely
spaced panels along the track-facing side of the main-straight pit wall. Wall
graphics follow the imported facets and height changes, including the lap seam.
Bank boards sample the authored bank profiles for their mounting height and
stay below the Turn 3 bleachers. Placements and brand selection are artistic
choices, not a verified Phoenix 2001 advertising inventory. These meshes do
not change walls, track collision, pit routes or AI.

The dogleg's inner racing edge is widened 2.5 m toward the infield through
stations 676.45–806.79 m. Quintic blends ease into this width from 610 m and
return to the source width by 900 m. The outer wall remains on the source
outline, and the added pavement extends the existing banking angle. The inner
white line, apron, grass verge, inner wall and infield boundary follow the
revised edge. The shared reference path and timing gate follow the adjusted
cross-sections; lap stations retain their source distances. The road is
18.288 m wide normally and 20.788 m through the dogleg. The builder records
this local change in `source.json` as `dogleg_inner_widening`.

The Turn 4 inner wall follows a smooth sweep from near the bridge (station
1350 m) to the back of pit entry (1475 m), replacing the previous outward bow
to follow the revised orange annotation. Added collision paving fills the
space between the earlier verge/pit edge and the reprofiled wall.
`scenery.gd` also builds a 0.5 m thick, 1.05 m high frontstraight pit wall,
from station 1450 m through start/finish to station 190 m. Its centre is 0.5 m
inside the racing-surface inner edge, placing its track-facing side 0.25 m
inside the white line. The wall foot follows the apron crossfall. The exposed ends are capped, with entry
and exit access left open. Both this barrier and the inner wall use the
metre-scaled `white_concrete.gdshader`: off-white paint, panel joints, fine
pores, base grime and light tyre scuffing. Their visual meshes also supply collision.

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

The sky mountain profile is scaled to 30% of its previous height using
`mountain_height_scale`; the nearby three-dimensional hills retain their scale.
The sky uses a clear midday blue with cool horizon haze and scattered white
cumulus clouds. `horizon_colour`, `zenith_colour` and `cloud_amount` in the sky
shader control its palette and coverage; the cloud layer is procedural and
continuous around the panorama.
`road_asphalt.gdshader` adds asphalt aggregate, wear and a broad rubbered groove
through both corner complexes. The groove uses lap-station/across-road UV2
coordinates and fades at corner entry/exit. It is visual only.
`grass.gdshader` textures the pit-exit grass and backstretch verge with varied
turf and dry patches. `blue_wall.gdshader` gives the outer concrete wall light-blue
paint, panel joints, grime and light scuffing. These procedural materials need
no external image assets and do not alter collision geometry or grip.

`turn2_grandstand.gd` adds an approximate pre-2006 Bobby Allison Grandstand:
36 rows of closed curved seating (nine red rows at the bottom, eighteen yellow
in the middle and nine blue at the top), steel supports and open end stairs.
Placement covers stations 347.5–455.5 m: 108 m, shortened from the far end to 60%
of the initial length. Two glazed suite bands and a projecting flat roof cover
the first 54 m nearest Turn 1. All swept panels use indexed mesh assembly so
the seating deck and risers remain opaque. The Turn 1 suite complex is moved
10 m along the outer wall from its original placement.
The user's 2001 onboard screenshot is the primary silhouette reference;
dimensions and obscured details are authored approximations. Historical context:
[1998 report describing the Turn 2 stand and suite tower](https://au.motorsport.com/nascar-cup/news/phoenix-has-new-look/1730008/),
[1999 expansion and subsequent 2006 works](https://promo.espn.com/news/tracks/archive/story/_/page/phoenix-international-raceway-news-archive),
and [NASCAR's historical gallery, including a 2000 overview](https://www.nascar.com/gallery/flashback-phoenix-raceway-changes-through-the-years/).
Clearer [contractor photographs](https://www.spectra-electrical.com/project/phoenix-international-raceway-turn-2-suite-additions-renovations)
document a later suite rebuild and are not treated as an exact 2001 reference.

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

`backstretch_bank.gd` follows the user-marked outside of the dogleg toward
Turn 3, from source station 760 to 1170 m. It uses the same earth material as
the Turn 4 bank, with tapered ends and a level crest at world height 8 m,
half its original height (roughly 4 m above the adjacent road). Five separate
open bleachers are grouped toward Turn 3 at stations 938, 984, 1030, 1076 and
1122 m, with 46 m between centres instead of 69 m. Each is 36 m long with
12 rows, wooden bench/deck colouring, closed risers, steel bracing, end stairs
and guardrails. The fifth stand ends just before the bank's final taper.
There are no roofs or suites. Both the bank and stands are visual scenery
outside the existing catch fence; road and barrier collision are unchanged.

The [April 23, 2005 PIR announcement in Jayski's archive](https://promo.espn.com/news/tracks/archive/story/_/page/phoenix-international-raceway-news-archive)
describes temporary wooden bleachers along the backstretch and Turn 3 being
removed with the 2006 grandstand expansion. This supports the construction
style, but does not establish five stands or exact 2001 dimensions: their
count and location follow the user's reference, with authored dimensions.

The road mesh and collision use the same adjusted heights. Apron and pit paving
also follow those elevations; beyond the innermost source control line (15.24 m),
pit extensions hold that line's height. `banking.json` records sampled road-edge
heights and banking for verification. Banking remains source-derived; the Turn 1
correction changes only the longitudinal elevation profile.

Format interpretation follows the cubic altitude calculation in
[ICR2Tools](https://github.com/skchow03/icr2tools/blob/main/icr2_core/trk/trk_utils.py).

The `ai/` folder contains the racing line, aligned passing corridor, measured
speed profile, pit-out settings and shared timing/reference paths. The October 24
13:07 F11 recording supplied 19 complete clean laps; the fastest was 22.597931 s
at 199.8–291.3 km/h, carrying 31.56–30.98 gallons. The racing line uses that
lap's lateral position with +/-20 m cosine smoothing, compressed to the central
quarter of the road to leave at least 3.4 m to each passing path. Through the
dogleg, an authored quintic bias blends in from station 610 m, reaches the
inner apex at 765 m and blends out by 920 m. At the apex the racing car centre
is 5.3 m from the inner edge; the inside passing centre moves from its usual
3.5 m inset to 1.7 m, retaining 3.6 m separation. Turns 1–2 and 3–4 retain
their recorded line. The outside passing path retains its existing inset.
The corridor
has a 1.7 m car-centre edge reserve. Heights and passing lanes follow the current
banking samples, including the widened dogleg. Alternate-lane speeds have a curvature and
acceleration/braking envelope. Authored corner regions protect lane choice
through Turns 1–2, the dogleg and Turns 3–4. Row releases are staggered by 0.3 s
at green, with an 8 s initial lane hold and a 12 m collision-guard gap. The raw
measured speed samples are retained.

The spatially integrated reference is 22.711218 s. A profile baseline compensates
the shared AI fuel penalty at the recorded fuel load, avoiding a second fuel
penalty for the reference lap. Runtime fuel differences, cold/worn tyres,
driver performance, strength and traffic still change actual lap times.
Legacy roster gaps retain 45% of their Mile Oval spread. These are gameplay
reference data, not a claim about historical Phoenix pace.

`tools/build_phoenix_ai.py --telemetry PATH_TO_CSV` rebuilds all Phoenix AI files
from the current geometry and recording (keep the matching CFG). It records
source and banking SHA-256 hashes. After rebuilding the road with the DAT
builder below, rerun this AI builder before using opponents: the road builder
returns the manifest to solo mode until AI is regenerated.

`python tools/plot_phoenix_ai_line.py` plots the base racing line, both passing
paths and the physical road edges, with a separate dogleg close-up. PNG and SVG
outputs are saved to `builds/phoenix_ai_line*`; the lower full-lap panel measures
base-line clearance from the car centre without subtracting car width.

Run `tools/validate_phoenix_ai.gd` headlessly with `--fixed-fps 60` for two-car
pit departures and circulation. User arguments `--field`, `--clean`, `--race`
and `--qualifying` exercise the 27-car field, equal-fuel warm clean-air pace,
formation plus a pit-service cycle, and two timed laps per qualifying car.
The unattended player is skipped in the qualifying fixture. Reports are in
`builds/phoenix_ai_*.json`; `tools/validate_phoenix.gd` also checks the menu,
private testing, all stalls, source banking and collision surfaces.
`tools/validate_phoenix_pit_exit.gd` checks that the yield gate is outside the
racing surface, conflicting traffic blocks departure and clearing it releases
the stopped car. Phoenix reserves the whole crossing corridor, with its gate
140 m before the shared pit-path end because that path already enters the road.

October 24 validation, seed 42: the 27-car race completed five simulated minutes
with no vehicle-contact ticks or missing road-support samples, at least 2.496 m
car-centre clearance to the road edge and 1.884 m maximum path error. Every car
completed repeated timed laps; best laps ranged from 23.001 to 23.624 s. A forced
pit stop completed service and rejoined. The equal-31-gallon warm two-car fixture
measured 23.012 and 23.657 s, while low-fuel qualifying measured 22.484 and
23.109 s. These are fixture measurements with incidents disabled, not guaranteed
pace or collision-free behaviour for every seed and player interaction.
The matching five-minute practice run also passed with all 27 cars joining,
zero vehicle-contact ticks, no missing road support, 1.277 m maximum pit-route
error and at least 3.158 m car-centre clearance to the racing-surface edge.

Rebuild geometry using Python's standard library:

```powershell
python tools/build_phoenix.py 'C:\path\to\PHOENIX.DAT'
```

Future work: detailed scenery, historical pit-layout refinement and further
traffic/pace calibration. This package is one step toward the full 2001
schedule; it does not add the other missing venues.
