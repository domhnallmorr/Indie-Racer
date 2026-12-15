# Nashville Superspeedway: NR2003 pit lane

Choose **Nashville Superspeedway (Placeholder)** in Race Weekend setup. Practice,
Qualifying and Race use the shared open-wheel AI. Private Testing is available
for solo driving.

The supplied `nashvile.dat` contains `nashvile.trk`: a 2,139.391 m circuit with
27 source sections. Native plan geometry, cubic elevation profiles and banking
transitions are retained. Sampled banking ranges from 6.203 to 14.036 degrees;
both main turn complexes peak at 14.036 degrees. These measurements describe
the supplied ICR2 geometry, not independently verified 2001 venue dimensions.

Rendering and collision use identical source heights, sampled approximately
every two metres with source section boundaries included. A uniform vertical
translation keeps paving above the placeholder ground without changing slopes.
The retained apron includes the last ICR2 source control line at lateral 15.24 m
and ends at 15.7296 m. New pit surfaces blend laterally over 28 m into decoded
NR2003 elevations, with a +0.25 m vertical offset.

Includes slab-jointed concrete, a rubbered-in groove, an asphalt apron, weathered
collision walls, finish markings, ordered lap timing, inspection cameras and
NR2003 pit access with 43 stall anchors. The retained road has a constant 18.288 m width.
`source.json` records provenance and assumptions; `banking.json` records sampled
edge heights and banking. The original DAT stays outside the project.

## Opponent AI

The Godot groove and passing limits use the matching `nashvilleSS09`
`race.lp`, `minrace.lp` and `maxrace.lp` lateral samples. The importer maps
them to the retained oval using normalized lap distance and the same lateral
datum as the pit lane. The initial open-wheel pace is estimated from curvature
and banking.

Run `python tools/build_nashville_ai.py` to rebuild from the cached laterals.
Pass `--lp-dir <nashvilleSS09 folder>` to refresh them from the original files.

## Rolling starts and restarts

The leader can launch from Turn 4 through 30 m past the authored corner exit,
once the pace car is clear. On the opening lap the pace car pulls away on the
backstretch, ahead of Nashville's long apron approach. The field releases by
rows at the start and in single file after a caution.

## Fuel and tyre stints

The nominal 35-gallon tank covers 47 racing laps, matching the Kansas and
Homestead stint settings. The shared calibration scales tyre life with the
fuel range, giving 40% nominal tyre condition at the end of a full-fuel stint
at the baseline wear rate. Race AI retain their seeded fuel-range variation
and reserve enough fuel to reach their assigned stalls.

## NR2003 pit geometry

`pit_source.json` contains compact numeric data decoded from the supplied
`nashvilleSS09.dat` / `nashvilleSS09.ptf`, `pit0.lp` and adjacent `track.ini`.
It records hashes, 59 PTF sections, surface boundaries, low ground walls,
43 angled stall poses, the pace-car anchor and pit event distances. The original
archive, textures, scenery objects and LP speeds remain outside the project.

The NR reference lap is 2,145.804 m, compared with the retained ICR2 lap of
2,139.391 m. A rigid registration (4.213 m RMS before local correction), followed
by local reference alignment, adapts the pit layout to the retained oval. Pit
mesh rows match the retained apron exactly; the plan correction fades over 6 m.
The NR inner road edge at lateral 6.598702 m maps to ICR2 lateral 8.2296 m. Consequently,
this is an adaptation of the supplied track geometry, not an exact NR2003 copy.

The PIT0 lateral samples use a 3 m lattice. The 1.79 km game route includes the
long turn-three approach, frontstretch pit road and turn-one/two apron exit.
The speed-limited lane is straight. Its pavement, walls, stall geometry,
markings and driving path share the same alignment, with blended approaches
at both ends.
Pavement bands, paint, grass islands and concrete stall strip follow PTF edges;
43 locally authored bay outlines follow the source stall positions and angles.
The 45 mph (72.42048 km/h) limiter uses source event positions, with a documented
0.75 m end allowance to contain the front corner of the angled first stall after
registration. Track pavement is excluded from pit classification. Grass scenery
starts at the imported outer pit/infield boundary, avoiding pavement overlap.

## Early-2000s scenery

The 2001 IRL layout includes the tall central silver grandstand, upper red seating
blocks, two temporary seating sections on the Turn 4 side, a stepped white/glass
control tower, continuous catch fencing and floodlight poles. The paddock has three long pale-roof
garages, media/utility buildings, a victory-lane canopy and transporters.
The white water tower, camping vehicles, open grass slopes,
perimeter road and wooded horizon establish the surrounding rural setting.

Scenery references:

- The 2001 Harrah's Indy 200 broadcast still guides the event seating. A gap
  separates the short Turn 4 exit bleachers from the longer section toward the
  main stand. The frontstretch past start/finish has an open Turn 1 side.
- The race broadcast also guides the group of eight fence hoardings through the
  Turns 3–4 apex. The boards use period artwork from the game's shared signage
  as a stand-in for the original sponsors.
- [LawlerWood development aerial](https://www.lawlerwood.com/img/superspeedway-03.jpg):
  original facility arrangement, lower event seating wings, garage roofs, grass
  earthworks, water tower and countryside. The gallery does not date this image;
  it is a visual reference, not proof of a particular year's event configuration.
- [UPI's June 2020 reopening report](https://www.upi.com/Sports_News/2020/06/03/Nashville-Superspeedway-to-host-first-NASCAR-Cup-Series-race-in-2021/9891591187206/):
  pre-reopening photograph of silver seating, red centre sections and stepped
  glazed control building.
- [Aerial plan reference](https://app.myracingcareer.com/en/track/nss/): central
  stand footprint and the long garage/paddock arrangement.
- [Official facility map](https://www.nashvillesuperspeedway.com/documents/nss-facility-map.pdf):
  landmark cross-check only; modern event branding and hospitality additions
  are not treated as early-2000s features.
- [NASCAR's 2020 reopening announcement](https://www.nascar.com/news-media/2020/06/03/nascar-cup-series-to-race-at-nashville-superspeedway-in-2021/):
  distinguishes the 2001–2011 operation from later refurbishment, temporary
  seating expansion and surrounding industrial development.

All mesh geometry, material masks and shaders are authored locally. Reference
photos are not bundled or used as textures. Building dimensions, seat counts,
wing extents, terrain profiles and landmark positions are approximate; this is
a recognisable period-oriented pass rather than a surveyed reconstruction.
The source road, banking and timing data are retained. The central office,
victory canopy and fuel shelter sit behind the imported pit wall.

`scenery.gd` batches procedural details by material. Distant trees and the race
crowd use MultiMesh. Spectators fill the main stand and both temporary sections
during race sessions and darken into the evening. An Atlanta-style starter's
stand sits over start/finish. Kansas-style canopies and timing equipment sit
behind the pit wall, with canopy trim matched to the team assigned to each bay.
The Indianapolis-style scoring tower shows the grid, then the leader's lap and
the top eight car numbers from race timing. It stands on the infield side of
pit road. Garage and canopy fixtures light the pits, leaving the tri-oval lawn
clear. The lawn uses the shared Kansas grass texture with Nashville's mowing
and infield paving masks.

Filtered shader bands keep seating and fence wire readable at driving distance.
The infield and outer slopes have collision; buildings and other props are visual
only. The track owns a separate sky/environment
and restores the shared scene environment when unloaded.

Race formation starts in evening light with the floodlights partly on. The
green-flag clock brings the oval and pit lane to full night at about three
quarters of the estimated race duration, or at the checkered flag on a
shorter run. One-hour Practice reaches night at about minute 45. Qualifying
and Private Testing use fixed daylight.

Rebuild and validate using Python's standard library:

```powershell
python tools/build_nashville.py 'C:\path\to\nashvile.dat'
python tools/validate_nashville_elevation.py 'C:\path\to\nashvile.dat'
# Rebuild pits from cached numeric source, without the original NR2003 files:
python tools/build_nashville_pits.py
# Refresh that cache from the supplied NR2003 track folder:
python tools/build_nashville_pits.py --source 'C:\Papyrus\NASCAR Racing 2003 Season\tracks\nashvilleSS09'
```

The base oval builder reapplies cached NR2003 pits automatically.

Godot runtime validation: `--headless --path . --script tools/validate_nashville.gd`.
Checks cover menu restrictions, solo spawning, collision banking, road/pit
contact heights, ordered lap timing, pit departure, reset, scenery assembly,
outer terrain collision and environment restoration. `tools/capture_nashville.gd`
captures overview, grandstand, infield, pit entry/exit and real cockpit/mirror views into
`tmp/nashville_*.png`.

Additional pit checks:

```powershell
Godot --headless --path . --script tools/validate_nashville_pits.gd
Godot --headless --fixed-fps 120 --path . --script tools/validate_nashville_pit_drive.gd
```

The first checks every route sample, tyre footprint, all stall centres/corners,
barrier clearance, collision heights and limiter coverage. The second drives the
real player physics through the complete route at approximately 12 m/s. It is a
low-speed validation controller, not opponent AI. The validated traversal had no
barrier impacts or unsupported ticks; peak suspension heave speed was 0.109 m/s.

Future work: refined scenery detail, opponent AI paths and pacing, followed by
race validation before enabling additional `supported_session_modes`.
