# Kansas: early-2000s scenery first pass

Choose **Kansas Speedway (Placeholder)** in Race Weekend setup, then **Private
Testing**. No AI opponents or pace car are required. Other session modes remain
disabled until opponent paths and race behaviour are developed.

The supplied `Kansas.dat` contains `Kansas.trk`: a 2,415.885 m circuit with 26
source sections. Its native plan, cubic elevation profiles and banking transitions
are retained. Sampled road banking ranges from 5.102 to 14.995 degrees, with both
main turn complexes peaking at 14.995 degrees. These figures describe the supplied
ICR2 geometry, not independently verified 2001 venue dimensions.

Rendering and collision use identical source heights sampled approximately every
two metres, including all source section boundaries. One uniform vertical offset
keeps paving above the placeholder ground without altering slopes. The 7.5 m apron
includes the final source control line at lateral 15.24 m; pit extensions beyond
source coverage hold that line's elevation.

Includes road, apron, outer collision wall, finish markings, ordered lap
timing, inspection cameras and a simple pit lane with one player stall. The
constant 16.764 m road width, pit footprint and scenery remain provisional.
`source.json` records archive provenance and assumptions; `banking.json` records
sampled road-edge heights and banking. The original archive stays outside the
project. No source textures, scenery or LP opponent data are imported. The `ai/`
directory holds shared reference paths and timing gates only.

## Scenery

`scenery.gd` adds Kansas's long frontstretch grandstand, the wings toward turns
one and four, green lower seating, blue upper seating, yellow venue lettering,
aisles and support steel. A continuous cream/gold suite facade with dark glass,
blue stair towers and an open communications structure sits behind the central
stand. The turns and backstretch stay open rather than receiving a full ring
of grandstands. The seating is empty for Private Testing.

The grass banking is actual mesh terrain with matching collision. Its cross
sections start at the existing outside road edge, rise to a broad crest roughly
8 m higher, include service-road and motorhome terraces, then descend to the
surrounding ground about 210 m beyond the wall. This profile is an authored
approximation of the visible earthworks, not a surveyed elevation model.
It does not alter the existing racing surface, its banking, or the barrier.
The same terrain positions place grandstand footings, lamps and motorhomes.

The infield contains six long blue-roof garages, hauler rows, low cream service
buildings, a central plaza, victory-lane and fuel canopies, a scoring pylon and
motorhomes. Grass follows the back of the existing provisional pit lane and the
apron, with a mown front lawn. Modern road-course paving and the casino are
omitted. A low wooded horizon and sparse distant trees frame the open grounds.

All visuals are authored geometry, shaders and SVG masks; no reference photos
or map tiles are bundled. `infield_layout.svg` encodes asphalt, parking markings
and concrete on a single graded surface. `seat_lettering.svg` contains simple
block lettering. Row stripes and fence wire filter below pixel size to reduce
shimmer in the cockpit and mirrors. Buildings, seating and vehicles are visual
props; the terrain and original track barrier provide collision. Pylon numbers
are decorative, not live timing. The private sky and sunlight settings restore
the host environment when the track is removed.

This is a first pass inspired by the early venue, not a reconstruction of a
specific race weekend. Building footprints, stand dimensions, earthwork heights,
colours, parking and vegetation remain approximate. The pit footprint and racing
width retain the existing import assumptions described above.

## References and period choices

- [Google Maps: Kansas Speedway](https://www.google.com/maps/search/?api=1&query=Kansas+Speedway):
  current satellite view checked for the grandstand footprint, paired garage
  rows, outside service roads and broad grass terraces. Current imagery also
  includes later additions, so it is not used as an exact 2001 plan.
- [Newmark Zimmer's Village West aerial photographs](https://nmrkzimmer.com/project/village-west/)
  ([view from the west](https://nmrkzimmer.com/wp-content/uploads/2023/05/Aerial-from-West-Kansas-Speedway.jpg),
  [frontstretch detail](https://nmrkzimmer.com/wp-content/uploads/2023/05/Aerial-from-South-Turn-1-Kansas-Speedway.jpg)):
  older venue views used for the cream/blue suite building, garage arrangement,
  open backstretch, grass slopes and lawns. The host upload date does not date
  the photographic content.
- [Kansas Speedway photograph, 2 May 2010](https://commons.wikimedia.org/wiki/File:The_Kansas_Speedway.jpg):
  pre-reconfiguration seating colours, blue garage roofs, grass infield and
  outside backstretch bank. Used for visual reference only.
- [NASCAR: By the numbers, Kansas](https://www.nascar.com/news-media/2013/10/02/by-the-numbers-kansas/amp/):
  the oval was repaved and reconfigured with progressive banking in 2012.
  The supplied early-period geometry is preserved instead of adopting that
  later racing-surface specification.

## Validation

Rebuild and validate with Python's standard library:

```powershell
python tools/build_kansas.py 'C:\path\to\Kansas.dat'
python tools/validate_kansas_elevation.py 'C:\path\to\Kansas.dat'
```

Godot runtime validation: `--headless --path . --script tools/validate_kansas.gd`.
Checks cover menu restrictions, solo spawning, road/pit collision heights,
collision banking, ordered lap timing, pit departure, reset, scenery construction,
grass-bank rise and collision, and environment restoration.

Run `--path . --script tools/capture_kansas.gd` with a graphical Godot build to
capture overview, frontstretch, backstretch, grass-bank, embankment, infield,
pit and two real cockpit/mirror views into `tmp/kansas_*.png`. It uses the normal
game scene and static batching. Geometry rebuilds leave the separate scenery
scripts and authored masks intact.

Future work: refine period measurements and textures, road and pit boundaries,
opponent paths and pacing, then race validation before enabling additional
`supported_session_modes`.
