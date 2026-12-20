# Cockpit — Godot 4.7.2

The updated cockpit is the player driving view in **Race Weekend** sessions.
Choose **Private Testing** for a solo drive. Practice starts in the assigned
pit box. Use **WASD** to drive, **Q/E** to shift, and **M** to toggle automatic
shifting. See `docs/driving.md` and `docs/practice.md` for driving and session
controls.

- **Right arrow** (or **5**): cockpit; **1–4:** existing exterior inspection views.
- **Page Up:** cycle T-cam on the roll hoop, forward-facing nose, rear-facing crash structure.
  Use the number pad **+** and **−** to switch cars while keeping the same onboard view.
- **Page Down:** chase the currently selected player or AI car; orbit angle follows the car through turns. **4** returns to player chase.
- **Left arrow:** TV trackside camera.
- **[ / ]:** decrease/increase vertical field of view (45–85°, default 65°).
- **2 / 4 / 6 / 8:** in cockpit, move the seat down / left / right / up by 1 cm.
  Hold to repeat; the number pad also works with Num Lock on. Height is limited
  to 0.73–0.94 m and sideways movement to 12 cm each way. Outside cockpit, the
  existing camera shortcuts and **8** diagnostics remain available.
- **= / −** on the main keyboard move the seat forward / aft by 1 cm.
  Hold to repeat, up to 12 cm each way.
- Seat position and field of view save automatically across sessions and tracks.
  **Home** restores and saves the defaults.
- **H:** show/hide the driving status and black box panels for a clear dash view.
  The mirror, spotter and menus remain available. Closing a menu preserves this choice.
- Exterior views retain right-drag orbit and wheel zoom.

Practice and qualifying pit boxes have a physical monitor in front of the cockpit.
Press **Enter** or click its screen to open a readable close-up. Use mouse,
arrows/Tab and Enter to select **Edit Car Setup**, **Return to Cockpit**, or
**Go to Track**. Edit Car Setup opens a submenu with **Fuel Load** and **Wings**.
Fuel changes apply immediately; Wings contains the body package and wing angles.
**Escape** returns from an editor to the setup submenu, then the main menu, then
the cockpit. Wing setup changes
require Apply and are saved per track; leaving the editor without applying discards
edits. Setup is no longer in F12 and can only be applied while parked in a practice
or qualifying box. The monitor clears before departure and returns on arrival.
Race stops retain LCD refuelling progress and automatic release. Tyre selection
is not implemented.

The separate metric interior source is
`source_art/vehicles/open_wheel/cockpit.blend`; its runtime export is
`content/vehicles/open_wheel/models/cockpit.glb`. Run Blender with
`--background --python tools/build_cockpit.py` to regenerate both (overwrites edits).
The cockpit has a curved painted coaming, a clear wind deflector and a recessed
instrument housing. The upper front suspension links are visual details in
the cockpit model. A stainless braid and separate red and black leads run
behind the left switch plate. A clamped black hose runs above the right-hand
gate. The ignition toggle and reset button are visual details.
In any session, click **N** (Normal), **L** (Lean) or **XL** (Extra Lean) on
the **FUEL MIX** dial. Its amber pointer follows the selected mix, including
changes from F4, comma/period and [wheel buttons](wheel_controls.md).
The dial retains that setting while fuel saving pauses in pit lane or under
yellow. The **H** shortcut hides the HUD and leaves the dial usable.
The right-hand gear lever moves along its slotted
mount on accepted manual or automatic shifts and springs back to centre. Its
shaft and knob share the `GearLeverPivot` node.

The player and AI share one roll-hoop camera interior. The centred 55° view
shows a closed suede rim, three black spokes, a painted helmet crown and
gloves gripping the wheel. The wheel centre sits 415 mm forward of the car's
visual origin. The sleeves use the same
two-bone elbow solver as the exterior AI driver. The wheel turns up to 100°
in either direction. The camera follows the chassis and adds a small vibration
at speed. Its first shadow split covers the nearest 8 m.

Only the driving cockpit renders the LCD. The T-cam has no instrument display.

Rebuild the `cockpit_steering_wheel` Blender source and runtime GLB with
`blender --background --python tools/build_cockpit_steering_wheel.py`.
Reimport the GLB in Godot and run `tools/validate_onboard_cameras.gd`.
Keep the glove wrist centres in sync with `CUFFS` in
`game/camera/player_onboard_instruments.gd` when editing the grip pose.

The interior model sets the dash position. The capture test checks LCD visibility
at 0.76, 0.80 and 0.84 m with the default 65-degree FOV. It also checks both
12 cm lateral limits at the default height. Extreme seat and FOV combinations
can crop cockpit edges.

The builder creates 1024-pixel carbon twill maps with 1.5 mm tows, pebbled foam,
cable braid, satin metal and a finely grained black panel finish. The maps are
packed into the Blend, embedded in the GLB and extracted alongside it by Godot
on import. Keep the generated `cockpit_*.png` files and their
import settings with the model. The builder bakes contact shadows into vertex
colours before joining static meshes by material. The moving lever, fuel
selector (`FuelMixPivot`) and clear deflector are excluded from the bake.

The LCD is drawn by `game/ui/cockpit_dashboard.gd` into a 960×440 viewport and
fitted to a 358 × 172 mm aperture with 4 mm corner radii. It has segmented speed/gear digits,
a sweeping RPM bar, fuel in US gallons, current/last/best lap times and session name.
Readouts refresh at 20 Hz using the existing player state and lap-timing node.
The LCD uses the same green-flag range estimate as F4 for the selected fuel mix.
Below three laps, the fuel field inverts and reads LOW FUEL. Below one lap,
it flashes once per second while keeping the gallons visible. Refuelling to
three laps or more restores the normal readout.

With the Indianapolis or Texas travel suspension enabled, F ARB and R ARB show live front/rear
anti-roll settings as bars and percentages. Longer means stiffer;
100% fills half the 50-150% range. J/K soften/stiffen the front, U/I the rear,
in 5% steps. Adjustments are for the session until saved through pit setup.
Out-laps show dashes until timing is armed. In a race, the lap display shows the
current lap and scheduled distance. Refuelling status and the remaining service
time appear along the bottom.
Unsupported water/oil readings are omitted. Speed is displayed in MPH; this does not
change the physics or session units. See `player_physics.md` for controls and tuning.

The exterior's physical mirrors are hidden from the cockpit camera. A single
wide virtual mirror sits at the top centre of the screen with a rounded housing
and a visible mount.
It uses a horizontally flipped 960×180 rear camera texture with a 100° horizontal
field of view, sharing the track world. It appears and updates only in cockpit
view and omits the player's car. Its pose follows the car each frame, including
pit-box spawning, independently of the driver's seat/FOV settings. Future AI cars
must remain on a mirror-visible layer. This is rear camera rendering, not ray-traced
reflection. Lower mirror resolution/update frequency if full-field performance needs it.

`game/camera/cockpit_view.gd` assembles the interior and instruments only for the
display car in the main scene; the reusable external vehicle scene stays visual-only.
The track uses layer 1, the external player car 2, the driving interior 3,
exterior driver parts 5, T-cam detail 6 and the original player wheel and arms 7.
The selected AI car hides its exterior steering pivot during the T-cam shot.
Inspection sees the external driver; cockpit hides the external driver, wheel,
original lining and placeholder mirrors to prevent overlap with the new interior.

For the player G-Force, `chassis_bodywork.gd` builds a separate cockpit nose from
the painted exterior surface once. It leaves the opening clear for the interior
and lowers the deck by 75 mm at the rim, tapering to zero before the front axle.
Both noses share the player livery and follow the suspension. The driver sees
`CockpitNose` on layer 3. Exterior cameras see the complete `Nose` on layer 5.
The player's `Visual` node sets `cockpit_trim_colour` to match the Tipperary blue.

`tools/capture_cockpit.gd` saves rendered pit, track, race, service and seat-position
views under `builds/cockpit_*.png`. It also saves close-ups of the switches and
shifter from the driver’s eye point. The on-track images use deterministic sample
telemetry in a frozen scene. It checks live readout mapping, lap states, accepted
gear shifts, LCD framing, the H toggle/menu return, camera switching and mirror
update states. Run with a graphical renderer, not `--headless`.

Bar adjustment sensitivity is halved around 100%: the displayed 50–150%
range maps to 75–125% physical stiffness, in 2.5% stiffness increments per click.
