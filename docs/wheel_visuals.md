# Wheels, rims and tyre lettering

The Dallara and G-Force share a polished six-pair spoke design based on the
[Ganassi #33 at Indianapolis](https://www.autosport.com/indycar/news/archive-when-nascars-original-crossover-star-tried-indy-500-double-duty/6517615/)
and the [Penske #68 on display](https://commons.wikimedia.org/wiki/File:Indy500winningcar2001.JPG).
The profiles are visual estimates. In `Chassis Showroom.cmd`, select **Front rim**
(F) or **Rear rim** (B) to inspect the different depths. Use 1 and 2 to switch
cars at the current angle and R to restore the full view.

`WheelVisuals.fit_wheels` replaces the meshes on the four original rim nodes.
Each axle shares a single mesh between the left and right wheels. The original
node transforms face local +Y outwards on both sides. The hub, spokes, barrel,
valve, inboard shroud and brake disc share one surface per wheel. The rim shader
reads reflectance and roughness from the U and V coordinates and approximates the
sky and ground reflections on the turned metal.

Rebuild `content/vehicles/open_wheel/models/rims_2001.glb` from the project root
with Blender 5.1 and reimport it in Godot.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/build_indy_rims.py
godot --headless --path . --import
godot --headless --path . --script res://tools/validate_wheel_visuals.gd
```

The shared vehicle scene includes `game/vehicle/wheel_visuals.gd`, so player and
AI cars use the same visual animation. Each named wheel spins around its existing
hub on local X, carrying its rim assembly and both sidewall markings. Signed
vehicle speed divided by the mesh-derived tyre radius drives the angle; stopping
stops the animation and reversing reverses it. This is a road-speed visual effect,
not a simulation of independent wheel slip or locked brakes.

The curved cream-white Firestone text appears twice per sidewall, on both inner
and outer faces. It uses one shared alpha-cut material and texture, with no changes
to the imported GLB or body livery. `tools/build_tyre_branding.ps1` regenerates this
typographic approximation using Times New Roman Bold Italic; it is not an official
Firestone logo asset.

Run `tools/validate_wheel_visuals.gd` with Godot to check all four hubs, inner and
outer markings, forward/reverse rotation, stationary behaviour and one complete
revolution. A non-headless run also captures the inner sidewall, whole car and a
quarter-turn comparison in `builds/tyre_*.png`.
