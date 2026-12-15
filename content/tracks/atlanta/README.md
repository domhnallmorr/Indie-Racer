# Atlanta scenery and telemetry-reference AI

Choose **Atlanta Motor Speedway (Placeholder)** in Race Weekend setup, then
**Private Testing**, **Practice**, **Qualifying**, or **Race**. AI sessions use
the shared ICR2 reference-trajectory controller and support up to 27 opponents
plus the player, limited by the 28 pit stalls.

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
ordered lap timing, inspection cameras and a pit lane with 28
stalls. Road boundaries, pit layout and scenery remain provisional. The two
inner source elevation lines have identical profiles; pit extensions beyond
their coverage hold the innermost source height. The `ai/` directory contains
shared reference paths, timing gates, player-derived speed data and authored
racing/passing corridors.

The Georgia sky uses a fixed cloud pattern with colours driven by the same
daylight, sunset and night progression as the track lights. Distance haze
starts 160 m from the camera. Two wooded ridges extend beyond the turn groves.
The ridges and extra infield motorhomes are representative scenery. They
have no collision shapes. The motorhomes share the three existing batches
and use paired parking bays to leave space for their awnings.

Press **Left Arrow** once for the TV view. It rotates to a different camera
set automatically after about half a lap of driving, at the next suitable cut.
TV1 and TV2 use cut distances from
`atlan99.scr` (five and four shots), with framing authored for this scene.
TV3 has nine fixed-zoom cameras mounted on the track side of the outer wall.
Each TV3 shot holds through the close pass before cutting to the next mount.
TV3 has a 10% chance per eligible draw and is skipped on consecutive picks.

The pit road now has a straight central service section parallel to the central
frontstretch, with smooth connections to the apron after Turn 4 and before
Turn 1. A textured, collidable grass verge fills the gap to the bowed racing
surface. Pit pavement is 14 m wide; its nearest edge is 35 m from the
racing surface at start/finish (30 m of grass plus the 5 m apron). Stall positions, pit heading, route and speed-zone boundaries share
the same geometry. The arrangement was visually checked against
[Google Maps satellite imagery](https://www.google.com/maps/@33.383,-84.317,1700m/data=!3m1!1e3)
on 31 October 2026; placement and dimensions are authored approximations for
the existing ICR2 layout, not surveyed measurements or a modern-track rebuild.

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
and repeated rooftop floodlights. Forty-three bays follow the imported frontstretch
bends, ending approximately 250 m beyond start/finish in the racing direction. Dimensions and details are approximations adapted to the existing oval.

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
off-white paint over the Kansas concrete texture. On the outer wall's racing
face, UV2 stores lap fraction and a curvature weight offset by one. The shader
uses these to place static tyre rubs, with heavier deposits in the turns.
The wall caps, rear faces and pit walls carry only weathering.

Asphalt uses the Kansas stone texture for grain and bump detail,
with paving joints, resurfaced sections, tar repairs and loose rubber high on the banking.
Road UVs follow cumulative distance and cross-track metres. Vertex colour red
stores floodlight coverage and green stores the lateral fraction of the recorded
`ai/race_line.json` groove. Curvature controls the strength of the static wear. All imported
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

A grass bank starts directly after the final main-grandstand bay and follows
the outer wall for 180 m toward Turn 1. Its crest starts at half the upper
seating-deck height (11.65 m above the starting wall base) and descends linearly
to the surrounding ground. Its footprint narrows toward the track as it falls:
the track-facing crest moves from 35 m to 8.6 m outside the wall, while the
floodlight line follows the middle of the crest from 42 m to 10 m outside it.
Sloped front and rear faces use the existing grass
shader; the bank has matching collision geometry.

Circuit floodlights use the Texas six-round-lamp fixture design, aimed inward
and downward. Open sections and the backstraight stand frontage have poles
at approximately 30 m intervals. The main stand, Turn 4 suites and Elliott
stand use roof brackets instead; six poles sit on the new frontstretch bank
crest and follow its taper. These replace the previous small authored lights.
As at Texas, fixtures are unlit daytime scenery, not a night-lighting system.

The backstraight has an 18 m asphalt apron from the racing edge to a separate
inner concrete wall, spanning the source straight between Turns 2 and 3.
The apron blends back to the 5 m corner width over 40 m at each end. The
inner wall is 1.2 m high and 0.5 m thick with collision; its run currently
ends at the straight boundaries. Both inner and outer walls share a white
painted concrete shader with subtle pores, panel joints, grime and scuffs.

White transverse lines mark the exact entry and exit boundaries of the pit
speed-limit polygon. Each spans the 14 m pit road with a 0.4 m painted band.

The pit-speed exit line is at the end of the straight service lane, before
the exit merge curve. The speed-zone polygon and exit pose use this same
location. A tangent-matched exit curve removes the previous reverse kink.

Turns 1–2 have a 10 m apron. The collidable grass verge starts at pit-out,
widens smoothly to 20 m halfway through the turn complex, then narrows to
zero 130 m before Turn 2 ends. Over those final 130 m the apron widens
smoothly to the backstraight’s 18 m. A continuous white concrete inner wall
follows the infield edge of the grass and then the widened apron.

Turns 3–4 repeat the 10 m apron and 20 m maximum grass verge, with the
verge peaking halfway through the complex and tapering to zero 130 m
before Turn 4 ends. The apron narrows smoothly from 18 m at the backstraight
to 10 m over the first 60 m, then returns to the frontstretch width beyond
Turn 4. The inner wall continues from the backstraight around the verge
and along the apron toward pit entry.

The Turn 4 apron rounds the bank over the first 1.2 m inside the white
line. From there the pavement is level across the driving lane. The verge
and wall follow its height, which blends back to pit-road height along
the direction of travel. Both ends of the rounded strip share a single
edge with the adjacent flat paving.

At the Turn 3 approach, grass replaces the narrowing backstraight apron
so the inner wall follows one smooth inward sweep, avoiding an outward
dogleg. The combined apron/verge offset grows from 18 m to 30 m at mid-turn.

A 0.6 m high, 0.5 m thick white concrete pit wall runs along the infield
edge of the straight service lane. It tapers to meet the 1.2 m circuit inner
wall at pit entry and exit.
Rendering and collision use the same geometry.

The straight service lane has 28 evenly spaced 10 m long painted stalls,
with shared team canopies, desks, tools and crew behind the inner pit wall.
Stall 1 is assigned to the solo player; each station carries its stall ID
and supports shared team-colour matching.

## Representative infield

The infield is visually guided by Google Maps satellite imagery inspected on
1 November 2026 and the official facility/concessions maps:
- https://www.google.com/maps/@33.383,-84.317,700m/data=!3m1!1e3
- https://www.echoparkspeedway.com/documents/concessionsmap_10x6.pdf

The authored layout includes three garage blocks, a media building, a Victory
Lane courtyard, concrete working aprons, marked parking lots, looping service
roads, team transporters, turn-end motorhomes and small support buildings.
Positions and dimensions are representative and fitted to our existing oval;
this is not a surveyed reconstruction. Existing pit and racing geometry stays
the source for vehicle collision; infield dressing is visual scenery.

Two 30 m scoring/timing pylons sit behind the pit wall beside the pit-speed
entry and exit lines. Their double-sided faces identify PIT IN / PIT OUT with
static lap/position placeholders; they are scenery rather than live timing UI.

Atlanta sets `grip_multiplier` to `0.95` in its session data: 5% less
available player tarmac grip than the default. The track builder preserves it.

## AI speed reference

Run `python tools/build_atlanta_ai.py --speeds-only --telemetry PATH_TO_CSV`
with the matching CFG beside the CSV to update racing and passing speeds.
Omit `--speeds-only` for a full rebuild after editing the track geometry.

The 650 hp, 95% downforce profile uses the fifth of five clean laps from
`practice_2026-12-14T15-26-28_33092543.csv`. The player ran 25.048098 s
on warm tyres with 5.0 degrees front wing and 4.8 degrees rear wing.
The builder checks the timing gates and excludes pit-limited, off-tarmac,
airborne, wall-contact, drafting and dirty-air laps. It maps speed by track
distance and subtracts the AI planner's estimated straight-line wind
contribution before smoothing the trace. Live wind still applies.
The 1,227 samples span 339.4 to 365.3 km/h and integrate to 25.044970 s
on the existing racing line.

The lateral trace stays near the centre except on the frontstretch. There the
AI follows a continuous left arc, clipping both apexes about 2.7 m from the
inside edge. The high groove stays open. The AI checks for 3.4 m of separation
before starting a low pass and leaves room for cars already alongside.
`tools/validate_quad_oval.gd` checks both apexes, a blocked outside lane
and two- and three-wide overlaps with the player. Add `-- --closing` for
a live two-car passing run. Add `--long` to start about 40 m behind.

All paths use current banking heights. Tactical speeds are
bounded by the shared controller limits; driver ratings, fuel, tyre state and AI
strength still change the actual lap pace. The baseline compensates for the
source lap's 30.876 gal average fuel load once, then applies a 1.014 multiplier
calibrated for the 2001 Atlanta roster at strength 100. The speed profile,
calibration factors and input hashes are recorded in `ai/race.lp.json`.

Atlanta's open-wheel AI settings live in `ai/profiles.json`.
`cold_tyre_penalty_scale` is 0.60, reducing the fully cold lap-time penalty
from 2.0 s to 1.2 s. The penalty falls to zero as the tyres warm up.
`ai_max_dirty_air_speed_loss` is 0.015, allowing up to 1.5% lower target
speed in corners depending on wake strength and curvature. The straight-line
tow and warm clean-air speed profile are unchanged.

Validation: `tools/validate_atlanta.gd` checks menu/private testing/scenery;
`tools/validate_atlanta_ai.gd` exercises departure, merging and timed laps. Options
include `--clean`, `--qualifying`, and `--race --field` (27 opponents plus player).
The race check also requests a fuel stop and checks service and rejoin.
Geometry rebuilds retain AI session availability and the current track grip;
rebuild the AI profile after modifying racing geometry.

Atlanta's AI holds its lane through the banked complexes. The roughly 600 m
between them allows a driver to pull out across the quad-oval and carry
an outside pass into Turn 1. The lane change needs room to settle before
turn-in. On pit exit, cars follow the paved apron through Turns 1
and 2 and blend into the inside groove on the backstretch. If traffic blocks the crossing,
AI cars stay low and keep accelerating toward racing speed. They check
again about 70 m farther along the apron and join the inside groove
when the predicted gap is clear. The pit travel lane runs 3.5 m toward
the track from the pit guide. Compact 8 m stall connectors keep cars clear
of neighbouring boxes, with a 30 km/h departure target through the short connector.

For a scheduled stop, the AI commits on the backstretch and finishes
the crossover about 60 m before Turn 3. It runs 5 m inside the white
line around Turns 3 and 4, then eases towards the existing pit entrance.
The braking targets follow the 14 December 2026 practice entries, with
roughly 210 km/h through the main bend and 60 mph at the painted limiter.
Fuel planning includes the longer approach from the backstretch.

Validated on 1 November 2026: private testing/menu checks; two-car clean-air
pace, practice and qualifying; 27-opponent practice release (all joined without
contacts or unsupported road samples); full-field formation/racing over 300 s;
and a complete entry/refuel/departure/rejoin cycle. The full-field race run
recorded no vehicle contacts and retained at least 1.7 m centre-to-road-edge
clearance. These are deterministic headless checks at seed 42, not a guarantee
for every traffic situation or player interaction.

### Race and practice lighting

Race formation and the green flag are in daylight. Sunset follows the race
clock and scales with the selected lap count. The floodlights brighten through
dusk and the checkered flag is under full night lighting, even in a one-lap race.
In a standard one-hour practice, the floodlights start coming on around minute
25 and the track reaches full night around minute 47. Qualifying and private
testing use fixed daylight.

### Low-line pit detection

`pit_lane.exclude_racing_surface` is enabled for Atlanta. Pit-road proximity
and its speed-zone polygon can overlap the low racing groove near Turn 4;
points on the sampled RacingSurface are therefore excluded from pit membership
and pit-speed enforcement. The shared loader caches small road polygons for
these tests. Omission defaults to false for other tracks. Physical pit-road
and racing meshes, the pit-speed lines and the 60 mph pit limit are unchanged.

`tools/validate_atlanta_low_line.gd` checks all racing/passing profile points,
the original false-trigger location, real pit-limiter operation, and drives
an isolated AI on the low groove through Turn 4 without artificial braking.
