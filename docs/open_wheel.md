# Open-wheel cars

## 2001 chassis

`chassis_bodywork.gd` fits either the Dallara or the G-Force to the shared oval car. It swaps meshes on the existing nodes so both cars keep their wheel pivots, collision shapes, cockpit, paint atlas and detachable front wing. Select **2001 G-Force** in `Chassis Showroom.cmd` to inspect the #33.

The G-Force uses the detailed 2001 Dallara panels as a starting point. Its lower wedge nose extends about 255 mm beyond the front wing. The paired blisters, swept endplates, upright mirrors, triangular intake, sidepod shoulders and engine cover follow period views of the [Ganassi #33 at Indianapolis](https://www.autosport.com/indycar/news/archive-when-nascars-original-crossover-star-tried-indy-500-double-duty/6517615/). These proportions are visual estimates. The changes do not affect handling or aerodynamic calculations.

To rebuild `g_force_2001.glb`, run the following from the project root with Blender 5.1 and Godot 4.7.2. The generator reads `dallara_2001_nose.glb`, `dallara_nose.glb`, `g_force_nose.glb` and `open_wheel.glb` from the models folder. Keep the two original nose files for their matching intake geometry.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/build_g_force_2001.py
blender --background --factory-startup --python-exit-code 1 --python tools/build_rear_wing.py
godot --headless --path . --import
godot --headless --path . --script res://tools/validate_indy_500_roster.gd
```

### Speedway rear wing

The Dallara and G-Force share a single 1,080 × 360 mm main plane in `rear_wing_2001.glb`. The 6 mm endplates sit 55 mm lower than on the base car, leaving 15 mm above the highest point of the wing. These are visual estimates based on the [Penske #68](https://commons.wikimedia.org/wiki/File:Indy500winningcar2001.JPG) and the [Ganassi #33](https://www.autosport.com/indycar/news/archive-when-nascars-original-crossover-star-tried-indy-500-double-duty/6517615/). The outer faces retain the existing sponsor artwork. The inner faces use a plain paint sample from the same livery.

Run `tools/build_rear_wing.py` after rebuilding either chassis. It generates the shared panels and fittings from `open_wheel.glb` and adjusts two cross-sections of each carbon support in `dallara_2001_nose.glb` and `g_force_2001.glb` in place. The mounting points, wing span and handling stay fixed. The two support profiles differ slightly in taper.

### Roll-hoop camera

Both chassis use `tcam_shroud.glb` on the existing `RollHoopFairing` node. The housing rises about 160 mm above the intake, estimated from [the #33 at Indianapolis](https://www.autoweek.com/racing/indycar/a1841581/85-nascar-star-tony-stewart-pulls-double-duty-indy-500-2001/). The foot and housing pick up their colours from the two end caps on the original paint atlas. The virtual T-cam sits above the modelled lens to preserve the view over the cockpit.

To rebuild the shroud and check camera clearance, run the following from the project root.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/build_tcam_shroud.py
godot --headless --path . --import
godot --headless --path . --script res://tools/validate_onboard_cameras.gd
```

## Dallara IR-05 oval base

The exterior is adapted from ccjr's Dallara IR-05 STL, supplied by the project owner. Attribution and licence-verification status are in `content/vehicles/open_wheel/ATTRIBUTION.md`.

The source body silhouette is retained except for a 0.225 m shortening of the nose ahead of the front axle. The front wing, endplates and supports move back by the same amount; wheel positions, suspension, cockpit and rear body remain fixed. Road-course wing assemblies are replaced with thinner, smaller single-element oval wings: front span 1.62 m/chord 0.32 m; rear span 1.08 m/chord 0.36 m. Both have smaller endplates and new supports. The rear wing uses two vertical stays, with no diagonal braces. These dimensions are visual approximations based on the supplied oval-racing references, not a certified factory aerodynamic specification.

The source's coarse wheels are replaced with smooth slicks, recessed rims and separate hub pivots. Both front wheel assemblies sit 0.10 m forward of the source axle and 0.825 m from the centreline. The front suspension links reach the widened hubs from their original inboard mounts. Mesh cleanup merges coincident vertices and removes degenerate faces; smoothing preserves sharp creases.

- Archived original: `source_art/vehicles/dallara_ir05/Dallara_IR05_original.stl`.
- Working source: `source_art/vehicles/dallara_ir05/ir05_oval.blend`.
- Runtime: `content/vehicles/open_wheel/models/open_wheel.glb`.
- Approximately 4.775 m long, 2 m wide and 1 m tall; 3.1 m visual wheelbase.
- Blender +Y forward exports to Godot -Z forward and +Y up; origin at ground level.
- Four `WheelFrontLeft/Right` and `WheelRearLeft/Right` objects retain hub origins and parented rims. Wheel spin axis is local X.
- Helmet shell and visor are enlarged together to 115% of the source size about the shell's base centre. The shell is approximately 22.8 cm wide, 29.0 cm long and 26.9 cm tall.
- Fourteen painted parts share a non-mirrored `LiveryUV` atlas. The primary `Livery_RacingRed` name is retained for roster recolouring.
- Existing tuned physics and collision shape remain unchanged. The vehicle Visual node provides a cockpit offset to align the existing instruments and eye position with the imported cockpit.

## Visual road alignment

Four downward road samples fit the visible chassis roll/pitch and height independently of the upright CharacterBody collision box. The player travel suspension also uses these points to sample the road under each tyre. The tyre-contact metadata in `vehicle.tscn` comes from the IR-05 wheel hubs: front X=+/-0.825, Z=-1.342882; rear X=+/-0.823, Z=1.757118, with tyre bottoms at Y=0. Update these points if the exterior wheel layout changes (order: left front, left rear, right front, right rear).

For `basic_car.gd` visual grounding, tilt uses exponential smoothing and height keeps the highest sampled contact supported with 3 mm clearance. Missing support or airborne bodies preserve their last visual pose, and road queries exclude other car bodies. The cockpit receives the same full transform, including its rotated model offset. Dynamics reset also resets the visual pose.

`tools/validate_visual_grounding.gd` checks both AI and player on flat road, both banks, banking entry, a 60 m/s transition sweep, cockpit alignment, reset and airborne behaviour. Optional `-- --capture` saves banked-car screenshots. Current measured gaps: approximately 3–10 mm in settled poses and at most 15 mm during the sweep. Player-physics and car-contact regressions pass. The contact test explicitly removes practice pit-ghost exceptions to exercise racing impacts. The longer `validate_icr2.gd` circulation test still fails Finley West's lap-count requirement; disabling the visual update produces identical lap, trajectory and timing results.

## Rebuild

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.1\blender.exe' --background --python tools/build_ir05_oval.py
& 'C:\Users\domhn\Documents\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --editor --quit
& 'C:\Users\domhn\Documents\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64_console.exe' --path . --script tools/capture_car_2001.gd
```

The IR-05 builder reuses material, wheel, UV and export helpers from `tools/build_open_wheel.py`, but not that script's generic body. Do not run the old builder to update the current car: it generates the superseded generic model. The IR-05 builder deterministically classifies the archived STL's loose parts; a different source file requires re-auditing this mapping.

Rebuilding overwrites the derived GLB, working source, paint template and studio previews. It preserves the archived original STL. Finish geometry edits before painting final liveries, since UV packing may change. See `content/vehicles/open_wheel/liveries/README.md` for the template and per-car skin helper.

`tools/capture_car_2001.gd` retains its historical filename and verifies the current asset: dimensions, wheelbase, oval wing dimensions, UVs and texture replacement isolation. It captures three runtime views and a checker skin. `tools/capture_cockpit.gd` verifies the actual driving view, camera switching and mirror update states. Neutral silhouette previews are `source_art/vehicles/dallara_ir05/oval_grey.png` and `oval_grey_side.png`.
