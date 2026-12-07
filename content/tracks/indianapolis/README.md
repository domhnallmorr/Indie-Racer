# Indianapolis Motor Speedway

A starter's flag stand sits on the outside wall at the start/finish bricks,
based on the user's photograph. The approximate 6.3 m-high rounded platform
has pale tubular rails, a single flanged support column, cantilever braces,
rear access ladder, twin-light mast and a small hanging timing camera.
Six material batches provide decorative geometry above the catchfence.
`tools/capture_indianapolis_flag_stand.gd` captures detail, approach and
start/finish alignment views in `tmp`.

Forty-five mixed trees form a loose infield belt behind the backstraight
spectator bank, from approximately 1640 m to 2280 m around the circuit.
Trunks sit 13–35 m beyond the bank's rear toe, with varied sizes, rotation
and paired clusters. Ten MultiMesh batches reuse the outside planting's
tree meshes. `tools/capture_indianapolis_infield_trees.gd` captures overhead,
driver and spectator-bank views in `tmp`.

An orange broadcast cherry picker stands behind the Turn 1 end of South Vista
on the Turn 1–2 short chute (reference distance 744 m). Its carrier is 52 m
outside the racing edge, beyond the rear stairs. A telescopic boom raises a
camera operator and broadcast camera to a 31 m platform, visible above the
grandstand from the circuit. Wheels, deployed stabilisers, hydraulic ram,
guardrails and camera equipment use nine material batches without collision.
This is authored event scenery, with approximate dimensions.
`tools/capture_indianapolis_broadcast_lift.gd` checks placement and captures
overview, basket and track views in `tmp`.

A 30 cm white speed-limit line spans the 17 m pit road, centred 6 m before
the pit-wall nose. The 80 km/h zone starts at that marker. The former long
divider's pale base now matches the asphalt, removing the broad stripe on
the approach. `tools/indianapolis_pit_layout.py` derives the marker and zone
from the current wall; `tools/capture_indy_pit_entry.gd` checks the boundary
and captures overhead and driver views.

AI pit departures accelerate to a 240 km/h cruise after the 80 km/h pit-speed
zone, then ramp toward the racing-line speed over the final 600 m before joining.
The former 140 km/h cruise held cars back through turns 1 and 2. Stall departure
remains capped at 55 km/h and the merge still yields to traffic.
`tools/validate_indy_pit_exit_speed.gd` checks departure pace, route tracking,
the pit limiter and blocked/cleared merges; `--baseline` compares the old cruise.

A decorative overhead utility line follows the outside of the backstraight
from behind the Turn 2 stands to behind the Turn 3 stands (reference distances
1100–2520 m). Thirty-five 18 m timber poles sit 12 m beyond the outer wall
along the open straight, in front of the maintenance building's 30 m setback.
The line transitions to a 65 m setback behind the grandstands at both ends,
remaining clear of the Turn 2 suites. Crossarms,
insulators, three gently sagging conductors, a lower communications cable and
end stays are batched into four scenery meshes. Placement and dimensions are
authored approximations. `tools/capture_indianapolis_power.gd` captures detail,
track-level and overview views in `tmp`.

A grass viewing bank follows the infield side from 315 m after Turn 2
exit to the midpoint of the Turn 3–4 short chute (reference 1619.734–2812.839 m).
Its photo-estimated profile rises 2.4 m above surrounding ground over an 18 m
slope, has a 4 m crest, and slopes back down over 18 m. The toe starts 24 m
inside the racing edge, clear of the inner wall and north slow lane. Both ends
blend to ground over 75 m. It uses the shared turf material and matching
collision geometry. Twenty-four race-day groups with fans, folding chairs and
striped blankets follow the crest from the approach into Turn 3. A worn footpath
follows the rear toe, with narrower tracks up the bank toward the groups.
The paths are part of the turf material and remain visible in practice.
Two smaller infield viewing hills sit inside Turns 1 and 2, each with seven
race-day groups. The low First Turn Terrace stands upstream of the Turn 1 hill.
The Turn 4 infield has a low access fence behind the inner wall, representing
the closure after the original road course was installed. Footprints and details
are approximate. [2001 Turn 3 photos](https://indymotorspeedway.com/j2001-05-06.html)
· [2002 Turn 1 and Turn 2 account](https://indymotorspeedway.com/j2002-05-05.html)
· [Infield history](https://www.indymotorspeedway.com/500party.html)

`tools/capture_indianapolis_grass_bank.gd` checks surface support.
`tools/capture_indianapolis_spectators.gd` captures the cockpit and overhead views.
Pass `-- --turns` for overhead views of all four corners.

A photo-inspired, unlettered water tower stands on the southward extension of
the backstraight's outer wall. Its corrected lateral placement follows the
user's marked screenshot, retaining the 390 m southward setback beyond the
south perimeter. Its approximate 52 m height and 23 m tank diameter are
estimated from the photograph. The pale tank, conical underside, central pipe,
eight supporting legs and four levels of cross-bracing are decorative scenery.
`tools/capture_indianapolis_water_tower.gd` reports the horizontal placement and
saves close and track-level views in `tmp`.

The backstraight midpoint now includes a photo-inspired maintenance workshop,
with its front facade 30 m outside the outer wall (reference distance 1807.233 m).
The approximate 42 m workshop has three recessed bays, grey blockwork, vents,
bollards and a low hipped roof; an attached 24 m office wing has a lower roof.
A paved forecourt, carts, parked cars and shrubs complete the site. Nearby trees
are moved behind the building. Its golf-course affiliation is unconfirmed;
the model follows the supplied photographs rather than a surveyed footprint.
`tools/capture_indianapolis_maintenance.gd` saves front, track-level and approach
views in `tmp`. The building is decorative scenery beyond the track barrier.

Select **Indianapolis Motor Speedway** in Weekend Setup. The content catalog
automatically discovers this package. Reference length is 4023.36 m (2.5 miles).

The user's `ims2000/Ims2000.dat` supplies the TRK plan geometry; `RACE.LP`,
`MINRACE.LP` and `MAXRACE.LP` supply the racing groove and lateral bounds.
Source hashes and transformations are recorded in `source.json`. Original game
textures and scenery are not included.

| Section | Banking | Racing width |
| --- | --- | --- |
| Each of the four turns | Up to 9.266607 degrees | Up to 60 ft / 18.288 m |
| Short chutes | About 4.214 degrees at their midpoints | 50 ft / 15.24 m |
| Long straights | 0 degrees away from transitions | 50 ft / 15.24 m |

Widths are horizontal, excluding the apron. A **provisional 12 ft / 3.6576 m
apron** is provided throughout; the user supplied no Indianapolis apron
dimension. A cubic cross-section matches the banking slope at the road edge
and returns smoothly to level at the infield edge. Its maximum dip is 8.9 cm;
24 lateral segments give the visual mesh and collision the same rounded shape.
The inner white line sits 0.6 m toward the outer wall from the banking edge.

Banking follows the user's extracted ICR2 `banking_profile.csv`, with linear
interpolation between its 1,582 samples. Source distances are scaled from
13,200.3335 ft to the track's 4,023.36 m lap, matching the TRK plan scaling.
This includes the wider full-bank plateaus, banked short chutes, and slight
negative entry camber (minimum about -0.1573 degrees). The source CSV and its
SHA-256 hash are preserved in the package and `source.json` for reproducible builds.
Horizontal width changes retain the existing 220 m quintic transitions,
starting 40 m before turns and ending 40 m after them. The apron remains
anchored to the inner racing edge. Visual and collision geometry share the
same approximately 2 m samples, and AI reference/groove/corridor heights are
regenerated from that banking.

Track, apron and pit paving use a local-coordinate asphalt shader with fine
aggregate, larger grain and weathering. The racing surface adds subtle paving
seams and feathered rubber following the authored AI groove in all four turns,
fading over 65 m at each corner boundary. Lap/lateral coordinates and groove
offsets are vertex attributes; no additional collision geometry is introduced.
Grass strips and the surrounding ground share the existing turf atlas at a
3 m scale, with mirrored tiling and broad colour variation. Both materials
fade fine detail with pixel footprint to reduce distant shimmer.

MIN/MAX bounds map to car-centre limits 1.7 m from each road edge. RACE preserves
its relative lateral position between those limits, with 12 m smoothing. Passing
lanes are newly authored and maintain the controller's required separation.
Imported speeds are retained (reference lap about 39.172 seconds). Roster-relative
driver variation uses the existing anchor. `baseline_speed_scale: 1.03` raises
runtime AI race pace by 3% based on October 16 player/AI telemetry; the imported
speed samples, driver spread and strength slider sensitivity are preserved.
Strength 100 now corresponds to approximately the former 112. The multiplier
also applies to fuel/tyre-adjusted speed planning and braking previews; pit
limits and formation speeds retain their existing settings. Equal-fuel,
fresh-tyre driving feedback is still needed to refine this provisional tuning.

The package includes walls, catch fencing, timing gates, 34 pit boxes and a
separate pace-car box. The 2001 Indianapolis 500 roster starts three abreast
and uses the additional pit box for the player. Each bay is 14.3 m long and 6 m
wide, with stopping targets centred between matching yellow boundaries.
The 34 race bays occupy 486.2 m; the row extends along the straight
and the pace-car bay follows the final race bay. The pit-service and 80 km/h
zones cover the expanded row. `python tools/indianapolis_pit_layout.py` updates
the existing package without rebuilding racing geometry or AI data; the full
generator applies the same layout. `tools/validate_indianapolis_pit_layout.gd`
checks all 34 spawns, service targets, pavement and zone coverage, and saves
`tmp/indianapolis_34_pit_boxes.png` when run with rendering.
The authored adjacent pit road follows the
frontstretch and continues through turns 1/2 to a backstretch merge. The pit
limit is 80 km/h. Paved access covers the AI's entry and exit blends.
The 2001 race screenshots guide the pit-out depiction: a grass divider through
Turn 1, paved separation in the short chute, and returning grass near the Turn 2
apex. The latter tapers away 150 m after the geometric Turn 2 exit. Pit-out
narrows to 10 m with yellow edges and a white guide, plus infield grass panels
and two approximate paved access breaks in the short chute. Widths and taper
positions are visual estimates. `python tools/indianapolis_pit_out.py` reapplies
these surfaces and the rounded apron without rebuilding the racing surface or
AI paths. The full builder applies the same changes. Run
`tools/validate_indianapolis_pit_out.gd` for collision probes and rendered views.
The 17 m pit pavement now sits beside the apron with a concrete divider,
removing the frontstretch grass gap. Boxes move 14.5 m toward the straight.
The pit wall is 0.525 m high and 0.55 m thick. It starts 290 m after Turn 4's geometric exit
and ends 25 m before Turn 1, while the pit route
continues through Turns 1/2. A continuous inner wall follows the infield edge
of the apron/pits, with open entry/rejoin routes. After Turn 2 the inner wall
holds its infield offset along the entire backstretch, leaving the grass intact;
it now holds that offset through Turns 3/4 and the pit-entry approach.
A screenshot-inspired north slow lane starts 220 m before Turn 3, tapering
inward over 160 m to an 8 m paved lane separated from the apron by a 9.8424 m
grass verge. The verge tapers away over the final 100 m into the existing
pit-entry paving. The inner wall sits 21.5 m inside the racing edge, behind
the lane. Grass, paving and the relocated barrier have matching collisions.
These widths are authored approximations from the supplied Google Maps image.
`python tools/indianapolis_slow_lane.py` reapplies this layout to the existing
geometry without rebuilding AI/session data; the full generator also applies it.
`tools/capture_indianapolis_slow_lane.gd` checks surface/wall collisions and,
when run with rendering, saves north-end overview and entry images in `tmp`.
A roughly 30 m scoring pylon sits on the divider 75 m after start/finish.
Its two faces show decorative position numbers, not live race standings.
These placements use the supplied photograph as an approximate visual reference.
Grandstands now include 17 approximate IMS sections: covered Paddock/A/B/E/C
stands, open H/J stands, the southwest/south/southeast and
northeast/north/northwest vistas, plus Tower Terrace, Pit Road Terrace and First Turn Terrace.
They have stepped seating, aisle steps, railings, open steel supports and
canopy trusses. Populated stands use the same race-day spectator sprites as
Homestead and Phoenix. The east backstretch retains
the large gap shown on the reference map. Pit Road Terrace sits 43 m inside
the racing edge; Tower Terrace sits 32.525 m inside, clear of pit road and boxes.

The main covered stand begins 440 m after the geometric Turn 4 exit and runs
continuously to the midpoint/apex of Turn 1 (766.906 m along the track reference).
Paddock/A/B/E retain their section names but share exact endpoints, a continuous
roof and matching tier profiles. The supplied street-view photo guides a 24-row
lower bowl and separate 20-row upper deck with an open gap, exposed lattice
girders, columns, knee braces, roof trusses/purlins, pale benches and aisle rails.
Southwest Vista starts beyond the extended covered stand to avoid overlap.
Dimensions and steel details are visual approximations. The capture tool checks
two tiers in each covered section, exact extent/continuity and no scenery collisions.

The C Stand placeholder is now a separate 170 m double-tier stand immediately
upstream of the Paddock, toward Turn 4, with a 10 m gap to the main grandstand.
The supplied second street-view photo guides its pale lower benches, individual
cream/red upper seats, glazed upper rear gallery and exposed steel frame.
The upper tier has 10 rows at 0.30 m rise, half the previous seating depth,
and is uncovered. Only the rear gallery has a narrow roof with a 0.6 m eave;
it stops behind the seats. The adjoining main grandstand retains its canopy.
It occupies reference distances 3576.069–3746.069 m. The capture tool verifies
the length and gap and saves `indianapolis_stands_c_stand.png` and
`indianapolis_stands_c_stand_gap.png` in `tmp` for visual review.

Tower Terrace on the infield/Turn 4 side of the Pagoda is now 380 m long,
ending 20 m before the nearest edge of the Pagoda's widest roof. Its continuous
32-row lower seating supports six separate shallow eight-row upper sections,
each 57.5 m long with five 7 m gaps. The upper gaps also separate the glazed
rear rooms and their short eaves. Pale benches, aisles, rails and exposed steel
rakers follow the supplied street-view reference; structural details and the
upper gap widths are visual approximations. The six upper sections are separate
material-batched nodes. The capture tool verifies length, count and clearances,
and saves `indianapolis_stands_tower_terrace*.png` in `tmp`.
The lower tier and all six upper sections use the shared race-day spectator
sprites. Run `tools/capture_indianapolis_grandstands.gd` with
`-- --race-crowd --tower-terrace` for cockpit and overhead captures of both tiers.

Tower Terrace's gap to the infield face of the pit wall is now 10.475 m,
half its original 20.95 m clearance. Its longitudinal layout and Pagoda gap
are unchanged. Indianapolis `pit_stations.gd` adds 34 shared team workstations
behind the infield wall, one aligned with each race box, with canopies, desks,
equipment and two three-tyre stacks per station (68 stacks / 204 tyres).
One continuous concrete apron follows the inner wall from the pit-entry access
lane through all 34 workstation bays. It extends beneath Tower Terrace to the
rear pedestrian walkway.
Canopy colours follow assigned cars; tyres use a shared MultiMesh. These props
have no collision bodies. The pit-layout validation checks all workstation
mesh bounds between wall and terrace and within each 14.3 m bay, as well as
34 spawns and 306 pavement/service-zone probes. The close preview is
`tmp/indianapolis_pit_canopies.png`.

The infield behind Tower Terrace has a concrete pedestrian concourse, an asphalt
service lane and marked reserved parking with grass islands. The lane joins an
approximation of Pagoda Plaza, with the brick stripe continuing through the
plaza, small vendor stands and picnic tables. The layout is scenery based on
opening-day descriptions and the original road-course construction record.
[2000 opening-day account](https://indymotorspeedway.com/j/00/00prac1.htm)
· [IMS construction timeline](https://au.motorsport.com/f1/news/us-gp-construction-timeline/1838071/)

Placement and canopy grouping are reference-inspired approximations, not a
surveyed replica or an exact reconstruction of the 2000 seating configuration.
Row counts, heights and individual bay dimensions are authored for this project.
References consulted on 29 September 2026:

- [IMS official race-day map](https://www.indianapolismotorspeedway.com/-/media/IMS/maps/gate-stands/2026/pdf/9_I500_Race-Day_Gate.pdf)
- [IMS official stand guide](https://www.indianapolismotorspeedway.com/-/media/IMS/pdf/2025/Seasonal_staff/power_point/2025_stands_mounds.pdf)
- [IMS maps and seating viewer](https://www.indianapolismotorspeedway.com/events/indy500/plan-ahead/maps-hub)

The stands are procedural scenery in `grandstands.gd`, visible both in the
editor and at runtime. Their meshes are batched by stand and material and use
no physics collision bodies. The track generator preserves this scenery.

The photo-inspired Pagoda in `pagoda.gd` is aligned with start/finish behind
the pit lane, in the gap between the terraces. Five glazed storeys have stepped
canopies, exposed steel supports, balcony rails, timing fascia and roof flags.
Its proportions are approximate. Material-batched scenery adds no road collisions.
The finish marking is now a 0.9144 m Yard of Bricks spanning the racing surface,
apron and full pit pavement, centred on the existing timing line. Staggered brick
and mortar detail comes from `bricks.gdshader`; the overlay adds no physical bump.

`gasoline_alley.gd` depicts the 2001-era garage compound on the Turn 1 side of
the Pagoda. A signed opening passes beneath Pit Road Terrace into the paved
paddock, with three 32-bay concrete garage blocks, Legends Row, a supplier
building and a transporter lot. The footprint is approximate and fitted to the
oval. The compound is scenery and uses the existing infield ground collision.
`tools/capture_indianapolis_pits.gd` checks the terrace opening and numbered
bays and renders the pit-side entrance, garage lanes and overhead layout.
[2001 aerial photograph](https://commons.wikimedia.org/wiki/File:Ims_aerial.jpg)
· [2001 entrance photo](https://indymotorspeedway.com/j2001-05-06.html)
· [Garage layout and numbering](https://doctorindy.com/2024/04/22/indy-500-garage-area-assignments/)

`hall_of_fame_museum.gd` depicts the original museum between Turns 1 and 2,
with its ribbed white façade, Hall of Fame entrance, fountain lawn and parking
loop. The Gate 2 approach and infield access lanes connect the site to the
paddock. The tunnel mouth is visual scenery with a recess in the rendered
ground. The ground collider follows the original oval scene. The footprint
and painted bays are approximate. [2001 aerial photograph](https://commons.wikimedia.org/wiki/File:Ims_aerial.jpg)
· [Original façade](https://commons.wikimedia.org/wiki/File:IMS_HOF_Museum.jpg)
· [Period tunnel account](https://www.rvtowster.com/Travel%20by%20year/2000/indy,_2000.htm)

`usgp_course.gd` depicts the original Formula One infield leg, including
the north sweep, the southern S-bends and the return toward the South Short
Chute. Its asphalt, white edge lines, red-and-white kerbs and gravel and paved
runoff fit inside the oval wall. The shared main straight and banked turn use
the oval's existing surfaces. The traced alignment and runoff boundaries are
approximate. The road course is scenery and adds no collision bodies.
[2001 aerial photograph](https://commons.wikimedia.org/wiki/File:Ims_aerial.jpg)
· [2003 county aerial survey](https://gis.indy.gov/server/rest/services/Imagery/2003Photography_StatePlane/MapServer)
· [IMS Formula One history](https://www.indianapolismotorspeedway.com/history/formula-one)

`turn2_suites.gd` adds the Turn 2 VIP Suites centred at the Turn 2 exit,
with Southeast Vista shortened to clear the building. Its approximate 135 m exterior includes a service
base, three glazed suite/balcony levels, white chairs, pale railings, end cores
with glazed stair strips, and a flat overhanging roof. Dimensions and placement
are fitted to this track, not surveyed. Nine material batches add no collisions.
References: the supplied Google Maps screenshot, the
[IMS suite listing](https://www.indianapolismotorspeedway.com/events/grandprix/hospitality/turn-2-vip-suites)
and [exterior/balcony photos](https://www.indymotorspeedway.com/standmap_T2_Suite.html)
(consulted 30 September 2026). `capture_indianapolis_pits.gd` also checks the
scenery batches and saves `tmp/indianapolis_suites*.png` from infield/track level.

`backstretch_trees.gd` places 51 golf-course trees outside the backstraight,
between the Turn 2 suites and Northeast Vista. Trunks sit roughly 30 m behind
the outer wall (27–33 m, with occasional companions 6 m farther back).
Deterministic spacing, rotations and sizes vary ten shared tree types from the
mile-oval tree library, rendered in ten MultiMesh batches without collisions.
The capture script verifies the tree count and saves
`tmp/indianapolis_backstretch_trees.png` for visual review.

Rebuild and verify from the source directory:

```powershell
python tools/build_indianapolis.py 'C:\path\to\ICR2\TRACKS\ims2000'
python tools/validate_indianapolis_geometry.py
godot --headless --path . --script tools/validate_indianapolis.gd
godot --path . --script tools/capture_indianapolis.gd
godot --path . --script tools/capture_indianapolis_grandstands.gd
```

Validated with Godot 4.7.2: requested widths, apron dimensions, closed seams,
AI clearance, collision banks in all four turns, flat long straights,
formation reaching green, two AI cars completing laps, and pit service
followed by rejoin. The preview capture saves overview and banking images in
`tmp`. Full-field endurance and player handling calibration remain untested.
The sandbox run also reports unavailable player telemetry output and engine
certificate-store/shutdown warnings; these do not fail the track checks.

The generator writes data only; the scene and renderer are hand-authored.

Banking update (10 October 2026): replaced the authored banking ramps with
the supplied ICR2 profile. All 2,013 road cross-sections match the interpolated
CSV within 0.000021 degrees. Road/AI horizontal coordinates and imported speeds
are preserved. AI corner marker heights follow the rebuilt groove. Godot
collision probes confirm the four turn plateaus and both banked short chutes.
The runtime check covers formation, two AI cars completing laps, pit service,
and rejoin; the banking preview was rendered and visually reviewed.

Grandstand validation: rendered the integrated scene with static batching,
checked all 16 sections and absence of added collision bodies, and visually
reviewed frontstretch, track-level, north/south vista and overview captures.
Images are saved as `tmp/indianapolis_stands_*.png`.

Runtime road collision optimization (10 October 2026): `road_collision.gd`
reduces straight, level eight-quad ribbons to two triangles where their edges
are collinear within 0.1 mm and area/winding checks pass. It uses the mesh's
actual collision vertices. Other strips retain their original faces, including
all 18,910 banked/transition triangles. The road collider falls from 32,192 to
25,892 triangles; the visible mesh, apron, pit road and barriers are unchanged.
`tools/validate_indy_road_collision.gd` checks 40,240 support/edge rays against
the original collider. See `docs/indy_practice_profile_2026_10_10.md` for timing
results and the repeatable exported-game benchmark.

Pit-layout validation (30 September 2026): geometry checks pass for continuous
paving, wall dimensions/seam and pylon placement. The runtime probe passed
formation, two AI cars completing laps, pit service and rejoin. Visual captures
from `tools/capture_indianapolis_pits.gd` are saved as `tmp/indianapolis_pits_*.png`.
