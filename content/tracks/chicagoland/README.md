# Chicagoland Speedway

Choose **Chicagoland Speedway (Placeholder)** in Race Weekend setup. Practice,
Qualifying and Race use the shared open-wheel AI. Private Testing is available
for solo driving.

The supplied `Chicagln.dat` contains `Chicagln.trk`: a 2,407.070 m circuit with
15 source sections. The native layout, including the curved backstretch, cubic
elevations and banking transitions are preserved. Sampled road banking ranges
from 5.080 to 18.148 degrees; both main turn complexes peak at 18.148 degrees.
These figures describe the supplied ICR2 geometry, not independently verified
2001 venue dimensions.

Rendering and collision use identical source heights sampled approximately
every two metres, including source section boundaries. A uniform vertical shift
keeps paving above the placeholder ground without changing slopes. The apron
includes the last source control line at lateral 15.24 m. The racing surface
and apron retain their ICR2 geometry; separate pit surfaces blend into them.

Includes textured paving, apron, outer collision wall, finish markings, ordered lap
timing, inspection cameras and an NR2003-adapted pit lane with 43 stalls. The
constant 16.4592 m racing width and scenery remain provisional. `source.json`
records source provenance and assumptions; `banking.json` records sampled heights
and slopes. The original DAT stays outside the project.

## Opponent AI

The Godot groove and passing limits use the matching NR2003 Chicagoland
`race.lp`, `minrace.lp` and `maxrace.lp` lateral samples. The importer maps
them to the retained oval using normalized lap distance and the same lateral
datum as the pit lane. Paths follow the retained lateral elevation bands.
Initial open-wheel pace is estimated from curvature and local banking.

Run `python tools/build_chicagoland_ai.py` to rebuild from the cached laterals.
Pass `--lp-dir <NR2003 Chicagoland folder>` to refresh them from the original files.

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

The racing surface has paved seams, fine tar repairs and a rubber groove that
follows the authored racing line and strengthens on the high banking. Paving
receives shadows from cars, the wall and trackside structures. A starter's
stand and wall lettering mark the timing stripe, with a dedicated TV1 shot.
Spectators fill sections of the lower stands in races, leaving the chequered
seat graphics legible. Three signed, gated service roads and clusters of
motorhomes frame the backstretch. Their placement is authored for this
early-2000s layout.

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

The track reuses the project's asphalt and concrete textures and timing
canopies. Stand dimensions, building positions, seating graphics, terrain
profiles and outer grounds are approximate. Pylon numbers are decorative.
The pit lane uses the NR2003 data described below. The original oval and its
banking are retained.

`scenery.gd` groups meshes by material and uses MultiMesh for distant trees.
Seat and fence shaders filter fine patterns at distance. Infield ground and
near grass banks have collision; buildings, ponds and distant props are visual
only. Chicagoland uses its own sky/environment and restores the shared
environment and sunlight when unloaded.

## NR2003 pit geometry

`pit_source.json` caches numeric data from the user-supplied NR2003
`chicagoland.dat` / `chicagoland.ptf`, `pit0.lp`, and adjacent `track.ini`.
The PTF supplies pavement, concrete, paint and grass boundaries, cross-section
heights and ground barriers. PIT0 supplies lateral route samples on its 3 m
lattice; `track.ini` supplies all 43 stall poses, the pace stall, entry/exit
markers and the **45 mph (72.42048 km/h)** limit. Source files are read only;
no original artwork, scenery meshes or opponent speeds are copied.

The NR2003 reference lap is 2,414.661 m versus the retained ICR2 lap's
2,407.070 m. A rigid registration has 4.717 m RMS error, so local reference
corrections align pits to the existing oval. The approximately 5.1844 m datum
difference aligns the inner road edges. Within the road/apron, route heights
and positions interpolate the retained mesh; farther inward, heights blend over
28 m to the PTF surface at a +0.25 m datum. This is an adapted layout, not an
exact surveyed reconstruction. The straight pit boundaries retain their PTF
boundary modes, rather than bending with the frontstretch.

The 2,034-point route is approximately 1,915 m long, including approach and exit.
It stays on the apron through the 1,025 m source merge marker, then joins the
racing reference over 60 m. Speed enforcement ends at the source pit-lane end,
with transverse markings at both limiter boundaries. All 43 stalls have locally
authored markings and are covered by the pit and speed zones. Each stall has
a timing canopy, desk, crew and equipment behind the wall, with team colours
assigned from the active roster. The infield mesh stops behind the imported
service fringe.

Rebuild and validate with Python's standard library:

```powershell
python tools/build_chicagoland.py 'C:\path\to\Chicagln.dat'
python tools/validate_chicagoland_elevation.py 'C:\path\to\Chicagln.dat'
python tools/build_chicagoland_pits.py
```

The first two commands require the original **ICR2** archive. The main builder
automatically reapplies the cached pits. Refresh the numeric cache from NR2003:

```powershell
python tools/build_chicagoland_pits.py --source 'C:\Papyrus\NASCAR Racing 2003 Season\tracks\chicagoland'
```

Godot runtime validation: `--headless --path . --script tools/validate_chicagoland.gd`.
Checks cover available session modes, solo spawning, collision banking for each lateral
road band, road/pit heights, ordered lap timing, pit departure, reset, scenery
assembly, grass-bank collision and environment restoration.

`--headless --path . --script tools/validate_chicagoland_pits.gd` checks every
route sample and both tyre tracks, all 43 stall footprints, barrier clearance,
limiter coverage and racing-surface exclusion. Maximum measured route/floor
height error is approximately 0.002 m.

`--headless --fixed-fps 120 --path . --script tools/validate_chicagoland_pit_drive.gd`
drives the real player physics through the full route at low speed. This checks
physical driveability. The validated traversal completed with zero wall impacts
and zero unsupported suspension ticks.

`tools/capture_chicagoland.gd` captures overview, grandstands, turn one,
backstretch, camping, infield, pit lane, pit overview, entry, exit and real
cockpit/mirror views into `tmp/chicagoland_*.png`.

Future work includes refining scenery, road boundaries and AI pace.
