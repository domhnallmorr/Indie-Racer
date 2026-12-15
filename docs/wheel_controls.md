# Steering wheel controls

Connect the wheel and pedals before starting Godot. Press **F10** in practice to open the Controls screen, which contains keyboard/camera help and wheel setup. Detected device names appear at the bottom. This uses Godot's joystick input; the device must appear there before calibration can work.

The rear differential model is now the only player handling model. It resolves
all four wheel contact velocities and rotational speeds. Older handling choices
and saved `driving_options.cfg` selections are no longer used.

The in-session F10 screen provides **Rear Differential** settings: **Drive locking**,
**Coast locking** and **Preload**, starting at 30% / 10% / 20 Nm. Changes apply
immediately and survive pit resets; each new session restores these defaults.
See [differential controls](rear_differential.md). F11 telemetry identifies the
model as `wheel_contacts_rear_differential_v1`.

For the Logitech G29 (and other detected wheels):

1. Click **Calibrate steer**, turn the wheel to the desired full-left driving range, and click **Capture**. Centre the wheel and capture again; turn fully right and capture again. Use matching left/right rotation ranges.
2. Click **Calibrate throttle**, move the accelerator so it is detected, release it completely, and capture. Press it fully and capture again.
3. Repeat for the brake. Each pedal is assigned independently, with its own rest and full-travel positions, so inverted axes are supported.
4. Optionally bind shift up/down by clicking their buttons and pressing the desired paddles. Paddle shifts select manual mode; **M** restores automatic shifting.
5. Check the live values: steering reads +1 left, 0 centre, -1 right; pedals read 0 released and 1 pressed. Enable calibrated inputs and close with **F10**.

WASD remains available. Opening any race UI screen suspends player driving; the practice clock and AI continue. Disconnecting a device releases its assigned controls. Calibration is saved in `user://wheel_controls.cfg` and restored using device GUID and name, rather than the temporary device number. Two identical USB devices with identical names/GUIDs cannot currently be distinguished.

Under **Anti-roll bars** in **Options → Wheel & Pedals** or the in-session **F10** controls, select **Front Bar Softer**, **Front Bar Stiffer**, **Rear Bar Softer**, or **Rear Bar Stiffer**, then press the wheel button you want to assign. Each press adjusts that bar by 5 percentage points while driving, within 50–150%. Bindings save automatically. The keyboard shortcuts **J/K** (front) and **U/I** (rear) also work.

Under **Fuel Mix** in **Options → Wheel & Pedals** or **F10**, select **Up (leaner)** and press a wheel button. Repeat with **Down (richer)** and a different button. Enable wheel controls. Each press moves one step through **Normal → Lean → Extra Lean** or back. Comma moves richer and period moves leaner. Changes turn the [cockpit dial](cockpit.md) and show F4 Fuel when the HUD is visible. You can adjust the [fuel mix](race_pitstops.md#fuel-saving) in every session, even with the HUD hidden.

F10 **Speed steering help** controls steering range. At the default 100%, your calibrated full turn gives 28 degrees of road-wheel angle at rest, reducing smoothly to 4.5 degrees at 270 km/h and above. At 0%, the calibrated range maps to a fixed 28 degrees at every speed; this is much more sensitive at racing speeds. Master strength scales this option. Changes apply for the session.

Wings, tyre grip, banking and yaw do not change the steering mapping. A connected, calibrated steering axis now commands the road-wheel angle directly each tick, including countersteering. It bypasses the keyboard's steering rate limit. Keyboard override, disabled wheel controls and disconnected/missing steering bindings retain the digital rate limit; opening setup clears direct steering. Existing calibration is retained. Stability and traction control default to off; ABS remains on. Optional Windows [force feedback](force_feedback.md) is available below calibration in the Controls screen, initially targeting the G29. It starts disabled with a 20% strength default. Clutch input is not implemented.

If no devices appear, check that Windows detects the wheel, then restart the game. Hardware compatibility and actual driving feel still need verification with the connected wheel.
