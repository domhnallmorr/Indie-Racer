# Saved car setups

While parked in your practice, qualifying or private testing pit box, open the
pit monitor with **Enter**, then choose **Edit Car Setup → Saved Setups**.
The tab shows a comparison of key settings on the car and in the selected
snapshot. To save, apply your edits on the relevant tabs, enter a name such as
**Qualifying** or **Race**, then choose **Save Setup**. Saving an existing name
asks before replacing it. Loading a setup asks before discarding unapplied edits.

Each snapshot contains the body package, both wing angles, final drive, six gear
ratios, roll balance, damping scales,
anti-roll bars, four shock settings, four camber angles and selected fuel load.
Legacy suspension and wheel-travel flags remain readable for compatibility;
loading a player setup always enables the current suspension model.
Names belong to the current track and persist after closing the game. Loading a
snapshot in the pits applies the complete setup and updates the usual track
autosaves. Further setup edits do not change the named snapshot until saved again.

**Go to Race** opens a setup picker before loading the circuit. Choose a named
setup and press **Start Race** to apply it before formation begins. Fuel is
limited to the race tank capacity. **Current track setup** retains the existing
behavior: latest applied track settings and a full race tank. The pre-race choice
does not overwrite the track autosaves or allow setup changes during the race.

Snapshots are stored in `user://saved_car_setups.cfg`, keyed by track session
path. Malformed or incompatible snapshots are rejected before changing the car.
The existing aero, gearing and mechanical autosave files continue to work.

Validation: run `tools/validate_saved_setups.gd` with Godot's `--headless --script`
options and an isolated `APPDATA` directory. It exercises pit UI save/load,
overwrite handling, complete restoration, persistence, track separation, invalid
data, movement/race restrictions and the actual pre-race launch path.
