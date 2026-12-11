# Cockpit — Godot 4.7.2

The updated cockpit is the player driving view in **Race Weekend** sessions.
Choose **Private Testing** for a solo drive. Practice starts in the assigned
pit box. Use **WASD** to drive, **Q/E** to shift, and **M** to toggle automatic
shifting. See `docs/driving.md` and `docs/practice.md` for driving and session
controls.

- **Right arrow** (or **5**): cockpit; **1–4:** existing exterior inspection views.
- **Page Up:** cycle T-cam on the roll hoop, forward-facing nose, rear-facing crash structure.
  The player car's T-cam shows the open-top Dallara-style wheel.
- **Page Down:** chase the currently selected player or AI car; orbit angle follows the car through turns. **4** returns to player chase.
- **Left arrow:** TV trackside camera.
- **[ / ]:** decrease/increase vertical field of view (45–85°, default 65°).
- **2 / 4 / 6 / 8:** in cockpit, move the seat down / left / right / up by 1 cm.
  Hold to repeat; the number pad also works with Num Lock on. Height is limited
  to 0.73–0.94 m and sideways movement to 12 cm each way. Outside cockpit, the
  existing camera shortcuts and **8** diagnostics remain available.
- **Home:** reset seat position and field of view. Adjustments are session-only.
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
The cockpit has a curved painted coaming, tapered carbon tub and a recessed
instrument housing. The shoulder pads sit high under the painted lip. Braided
cables run beneath them in rubber-lined metal clamps and terminate at bulkhead
fittings. A flange joins the switch plate to the left of the LCD housing.
The plate carries a labelled ignition toggle, pump knob and reset
button as visual details. The right-hand gear lever moves along its slotted
mount on accepted manual or automatic shifts and springs back to centre. Its
shaft and knob share the `GearLeverPivot` node.

The player's roll-hoop camera uses a 250 mm open-top Dallara-style wheel with
three spokes and two thumb buttons. The rim follows the simulated steering angle.
The wheel has its own Blender source and runtime GLB named
`cockpit_steering_wheel` alongside the cockpit assets. Rebuild them with Blender
`--background --python tools/build_cockpit_steering_wheel.py`.

The IR-05 dash fit is now authored in the interior model rather than applied with
runtime width/rearward metadata. Camera framing is designed around the default
seat/FOV; extreme settings may crop cockpit edges. The full LCD is verified at
0.76, 0.80 and 0.84 m with the default 65-degree FOV.

The builder creates 1024-pixel carbon twill maps with 1.5 mm tows, pebbled foam,
cable braid, satin metal and a finely grained black panel finish. The maps are
packed into the Blend, embedded in the GLB and extracted alongside it by Godot
on import. Keep the generated `cockpit_*.png` files and their
import settings with the model. Static meshes are joined by material. Paint
follows the player's body colour.

The LCD is drawn by `game/ui/cockpit_dashboard.gd` into a 960×440 viewport and
fitted to a rectangular aperture with 4 mm corner radii. It has segmented speed/gear digits,
a sweeping RPM bar, fuel in US gallons, current/last/best lap times and session name.
Readouts refresh at 20 Hz using the existing player state and lap-timing node.
With the Indianapolis or Texas travel suspension enabled, F ARB and R ARB show live front/rear
anti-roll settings as bars and percentages. Longer means stiffer;
100% fills half the 50-150% range. J/K soften/stiffen the front, U/I the rear,
in 5% steps. Adjustments are for the session until saved through pit setup.
Out-laps show dashes until timing is armed; race lap numbers stop at the scheduled
distance. Refuelling status and the remaining service time appear along the bottom.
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
Render layers: track 1, external car 2, interior 3, hidden cockpit driver parts 5.
Inspection sees the external driver; cockpit hides the external driver, wheel,
original lining and placeholder mirrors to prevent overlap with the new interior.

`tools/capture_cockpit.gd` captures actual rendered pit, track, service and seat-height
views under `builds/cockpit_*.png`. The on-track images use deterministic sample
telemetry in a frozen scene. It checks live readout mapping, lap states, accepted
gear shifts, LCD framing, the H toggle/menu return, camera switching and mirror
update states. Run with a graphical renderer, not `--headless`.

Bar adjustment sensitivity is halved around 100%: the displayed 50–150%
range maps to 75–125% physical stiffness, in 2.5% stiffness increments per click.
