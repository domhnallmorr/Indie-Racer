# Indianapolis Motor Speedway

The Turn 4 exit has an 8.84 × 6.70 m video board about 99 m down the
straight opposite H Stand, angled back towards J Stand. Two more boards
stand over Tower Terrace, two over the Grand Prix garages and one over the
Media Center. The
[first installation announcement](https://au.motorsport.com/f1/news/irl-indy-installs-seven-large-screen-video-displays/1734060/)
gives the screen dimensions. The
[2000 expansion announcement](https://au.motorsport.com/indycar/news/irl-indianapolis-motor-speedway-installs-more-large-video-screens/1785307/)
describes the rooftop installations. The [January 2000 announcement](https://www.theautochannel.com/news/date/20000127/news006838.html)
places one screen on the Media Center roof. Its track-facing position and
6.25 m support height are estimates to clear the Tower Terrace roofline.
All six share a four-second, 16 fps replay of the project's cars from
two Indianapolis TV positions. The video shader samples a single 8 × 8
frame atlas without rendering extra views during play. To regenerate it,
run `godot --path . --script tools/render_indianapolis_replay.gd` with a
graphical renderer and reimport the WebP.

`turn_four_infield.gd` also builds a TV scaffold, red and white tyre stacks,
grass lettering, PA speakers and a gated service road to a recovery post
with a pickup, tow truck, ambulance and crew. These are decorative and add
no collision bodies. `tools/capture_indianapolis_turn_four.gd` checks the
displays, paving and wall clearance. With rendering enabled it also saves
cockpit, trackside and aerial views as `tmp/indianapolis_turn_four_*.png`.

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
The track-side pit wall is 0.525 m high and 0.55 m thick. At runtime
`track.gd` follows its samples with a 0.36 m thick collidable second wall
on the pit side, tapering back at both ends. The 1.32 m gap represents
the [pit-board signalling channel introduced for 1994](https://doctorindy.com/2018/05/01/the-grass-strip/).
The dark floor approximates the recess over continuous paving. This uses
part of the pit pavement while keeping the guide and service targets fixed.
In races, signalmen appear in the channel at green. Each stands 5.25 m
downstream of their assigned box to clear the tower. When their car comes
within 165 m on the straight they lift and turn a numbered board over the
apron, then retract it after the pass. Cars in pit lane, retired entries
and finishers do not trigger boards.
The divider starts 290 m after Turn 4's geometric exit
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
Its two header panels use an original approximation of the 85th Indy 500
race badge. The exact race-day artwork has not been verified.
Both faces display the first 33 places, with the top eight repeated on the
Pagoda. The tower straddles the channel on two curved concrete walls with
rounded openings and a clear passage below the display. The pedestal shape
and dimensions are estimates from the reference photo. The display uses the game's timing order.
In races it shows the grid, then the current lap and car numbers. In practice
and qualifying it shows only classified times. A player without a roster
number appears as P. The 34th entry in a full field appears on the pylon
when it reaches the top 33. Two amber reflectors rotate during formation
and cautions. The starter signals green at starts and restarts, yellow for
cautions, white on the final lap and chequered at the finish.
[IMS pylon history](https://www.indianapolismotorspeedway.com/news-multimedia/news/2014/07/22/new-ims-scoring-pylon-combines-old-and-new)
· [Original caution lights](https://www.indianapolismotorspeedway.com/news-multimedia/news/2014/06/30/new-scoring-pylon-ready-for-new-home-at-ims)

### Race weekend scenery

The Turn 3 field has 952 parked vehicles for the race, 571 for qualifying
and 212 for practice. These are deterministic scenery counts. The rows have
cross aisles, canopies, folding tables, coolers, food trailers and portable
toilets. Shared meshes populate the viewing hill alongside the original
picnic groups. Additional lots, trees, houses and service buildings extend
the scenery beyond the short chutes.

Pit boards use assigned car numbers. Timing staff and equipment carts use
the same team colours as the canopies. Photographers and TV crews stand
behind the pit wall. The garage compound has 24 transporters, support cars
and May 2001 banners. The wind animation also drives the US flags. A stationary
broadcast blimp appears over the south end on race day. Private testing omits
the event crowds, temporary parking, pit boards, officials and airship.

The surface shader layers repaired panels, paired tyre streaks and stronger
corner-exit wear over the existing groove. Completed laps across the field
increase the intensity of the rubber, marbles and wall marks. The wear is
visual and does not change grip or record individual impacts.

Run `godot --path . --script tools/capture_indianapolis_race_day.gd` to
exercise the timing, flag changes and wear with controlled session events.
The graphical run saves `tmp/ims_event_*.jpg`. Use `--headless` for assertions
alone. Add `-- --practice`, `-- --qualifying` or `-- --private_testing` to
verify the other session types.

### Grandstands for May 2001

The 17 groups use the imported oval as their baseline. The outside front
straight uses the lower roofline that preceded the 2016 rebuild. The table
records model dimensions. Row counts, heights and boundaries are estimates
based on seating guides and period accounts. Distances run from the bricks
toward Turn 1, with negative values on the approach.

| Stand | Start to end (m) | Lower rows | Upper rows | Roof lip (m) |
|---|---:|---:|---:|---:|
| [C](https://indymotorspeedway.com/standmap_c.html) | -447 to -277 | 32 | 10 | 18.4 (suites only) |
| [Paddock](https://indymotorspeedway.com/standmap_paddock.html) | -267 to 103 | 38 | 12 | 22.0 |
| [A](https://indymotorspeedway.com/standmap_a.html) | 103 to 200 | 38 | 12 | 22.0 |
| [B](https://indymotorspeedway.com/standmap_b.html) | 200 to 298 | 36 | 8 | 19.6 |
| E | 298 to 500 | 16 | 5 | 15.6 |

The trackside reference supplied for the front straight guides the projecting
penthouse beam, recessed supports, open gallery and forked canopy posts.
The image is undated. The model retains the pre-2016 seating layout and
the enclosed press rooms at the bricks. Seat depth controls the shade on
each spectator and the corresponding distant crowd strip.

The front aisles of C, Paddock, A and B lead onto a 1.8 m wide walkway
above a concrete base and recessed steel frame. The model has 41 flights
of ten steps with paired rails and paved landings beside the outer wall.
The dimensions and spacing are estimates from the supplied trackside photo.
E retains its separate banked approach. The grandstand capture script
includes a Paddock stair view and checks the landing geometry.

The [IMS seating guide](https://www.indianapolismotorspeedway.com/-/media/IMS/pdf/seasonalstaff/STANDS--MOUNDS.pdf?la=en)
informs the box numbering, direction and landmarks. Individual box widths
and aisle locations are approximate. The [former press rooms](https://indymotorspeedway.com/j/01/01qual3.htm)
occupy the gap between the Paddock tiers opposite the bricks. The shorter
[E Stand](https://www.indymotorspeedway.com/standmap_e.html) has 16 lower
rows. Its five-row penthouse covers 24 of the 32 sections. The last eight
continue around Turn 1 in the open. C Stand spans 170 m, ending 10 m before
the Paddock. The ten uncovered upper rows have cream and red chairs with
glazed suites behind them.

The southern Vistas have raised two-row rear decks, stairs and racing flags.
Most Southwest Vista sections still have timber benches. H and J have
galvanised benches, following the [grandstand refurbishment history](https://au.motorsport.com/automotive/news/irl-indianapolis-motor-speedway-refurbishes-grandstands/1941508/).
The longer Northeast Vista starts at lap distance 2,130 m, preserving the
open middle of the backstretch. Its camera platforms and kiosks draw on the
[1996 extension](https://au.motorsport.com/indycar/news/irl-indianapolis-practice-notes-96-05-08/1668617/)
and [opening day in 2001](https://indymotorspeedway.com/j2001-05-06.html).

Spectators occupy all stand groups in practice, qualifying and races.
Deterministic clusters of vacant seats vary with session. Nearby spectators
use the shared mipmapped fan atlas with 128 × 192 pixel cells. A small
fraction of fans move subtly. A race start temporarily raises the standing
fraction and the finish holds it high. Beyond about 245 m, race crowds switch to
mipmapped rows that preserve the aisles. Private testing and the editor
leave the stands empty. The counts are visual targets for the model.
Run `tools/bake_crowd_rows.gd` after changing the atlas to regenerate
the distant row and the flat grandstand texture. Run
`tools/validate_grandstand_crowd.gd` to check the atlas and flag reactions.
Run `tools/capture_indianapolis_grandstands.gd` for practice, or add
`-- --race-crowd`, `-- --qualifying` or `-- --empty` to check each mode.

Tower Terrace on the infield/Turn 4 side of the Pagoda is now 380 m long,
ending 20 m before the nearest edge of the Pagoda's widest roof. Its continuous
32-row lower seating has partially enclosed bays underneath and supports six separate shallow eight-row upper sections,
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
surveyed replica or an exact reconstruction of the 2001 seating configuration.
Row counts, heights and individual bay dimensions are authored for this project.
Modern maps provide additional context for the placement of the stands.

- [IMS official race-day map](https://www.indianapolismotorspeedway.com/-/media/IMS/maps/gate-stands/2026/pdf/9_I500_Race-Day_Gate.pdf)
- [IMS official stand guide](https://www.indianapolismotorspeedway.com/-/media/IMS/pdf/2025/Seasonal_staff/power_point/2025_stands_mounds.pdf)
- [IMS maps and seating viewer](https://www.indianapolismotorspeedway.com/events/indy500/plan-ahead/maps-hub)

The stands are procedural scenery in `grandstands.gd`, visible both in the
editor and at runtime. Their meshes are batched by stand and material and use
no physics collision bodies. The track generator preserves this scenery.

The Pagoda glazing uses the session's moving low cloud field and the
camera's reflected view direction, with individual pane tints and shading
under the eaves. It does not render a second view of track objects.
The photo-inspired Pagoda in `pagoda.gd` is aligned with start/finish behind
the pit lane, in the gap between the terraces. Five glazed storeys have stepped
canopies, exposed steel supports, balcony rails, timing fascia and roof flags.
The upper side windows are left clear for 2001. The [Bombardier sponsorship
and rooftop advertising space](https://indymotorspeedway.com/v1/02news1.htm)
were reported in March 2002.
Its proportions are approximate. Material-batched scenery adds no road collisions.
The finish marking is now a 0.9144 m Yard of Bricks spanning the racing surface,
apron and full pit pavement, centred on the existing timing line. Staggered brick
and mortar detail comes from `bricks.gdshader`; the overlay adds no physical bump.

`gasoline_alley.gd` depicts the 2001-era garage compound on the Turn 1 side of
the Pagoda. A signed opening passes beneath Pit Road Terrace into the paved
paddock, with three 32-bay concrete garage blocks, Legends Row, a supplier
building and a transporter lot. Pit Road Terrace sits 43 m inside the racing edge, in front of
36 Grand Prix garage doors and 12 hospitality suites. The two runs leave a
clear passage to Gasoline Alley. Legends Row sits farther into the paddock
to make room. The four-storey Media Center sits east of the service drive
behind the Pagoda end of Tower Terrace, leaving the gap beside the Pagoda open.
Its 90 m frontage is an estimate based on the [Tower Terrace section guide](https://www.indymotorspeedway.com/standmap_tt.html)
and [IMS facility map](https://www.indianapolismotorspeedway.com/-/media/IMS/maps/2025/25_MAP_IMS_MASTER.pdf).
[2000 Speedway changes](https://au.motorsport.com/indycar/news/irl-indianapolis-motor-speedway-sports-new-look-in-2000/1779895/)
· [Grand Prix construction timeline](https://au.motorsport.com/f1/news/us-gp-construction-timeline/1838071/)

The compound is scenery and uses the existing infield ground collision.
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

`backstretch_trees.gd` places 88 trees outside the backstraight and across
the adjoining golf course. Planting alongside the track is typically 27–33 m
behind the wall, moved back near the workshop and Northeast Vista.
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
checked all 17 sections and absence of added collision bodies, and visually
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
