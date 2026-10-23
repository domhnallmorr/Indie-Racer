# Tyre loads and roll balance

The player evaluates left/right tyre loads, contact velocities, forces and
individual wheel speeds. Steering remains independent of grip, wings and yaw.
The [rear differential](rear_differential.md) uses a simplified bounded clutch.
Suspension travel is available in the Indianapolis human-player prototype.
Earlier handling variants have been retired.

At Indianapolis, **Dynamic suspension** uses body reaction forces instead of the
transfer filters described below. With **Heave and wheel travel** enabled,
four road contacts supply the tyre loads directly through spring/damper forces.
Uncheck travel in **Edit Car Setup → Suspension / Roll Balance** to compare with the accepted
roll/pitch-only stage, or disable dynamic suspension for the original filters.
F5 adds body angles and corner travel. See [travel notes](indy_suspension_travel.txt)
and [earlier Indy test results](indy_suspension_test.txt).

## Driving and setup

Press **F5** for the live **Tyre Loads** panel. FL/FR/RL/RR mean front left/front
right/rear left/rear right. Loads are in newtons; grip usage is delivered combined
force divided by that tyre's current load-sensitive peak. **SLIDING** means the
tyre is beyond its force peak, even if the usage number has fallen below 100%.
**UNLOADED** identifies a wheel with less than 1 N of normal load. The display
does not pause or capture driving controls; F4 retains tyre condition.

While parked in a practice, qualifying or Private Testing pit stall, open the pit
monitor and select **Edit Car Setup → Suspension / Roll Balance**. Indy travel
mode has independent front/rear bars (0–200%), per-corner shock stiffness
(0–100), and static camber (-5 to +5 degrees; negative means inward tilt).
Defaults preserve the previous tune: 100/100 bars, FL/FR/RL/RR shocks
85/70/75/65 and zero camber. Global bump/rebound remains in an advanced foldout.
Other tracks and comparison modes retain the 35–65% front roll adjustment;
its default is 50% and the rear is the remainder.
In Indy travel mode, J/K adjust the front bar softer/stiffer and U/I adjust the
rear while driving, including races. Each press changes 5%; the cockpit LCD
shows both live settings as growing bars. Driving adjustments persist for the
session; pit Apply saves them for later runs without changing shock or camber.
Apply saves the settings per track in `user://mechanical_setups.cfg`. Moving-car
and race-session changes are rejected. This does not change static weight split,
wing settings, or steering sensitivity.

More front roll stiffness transfers more cornering load across the front axle,
usually increasing understeer; moving the share rearward encourages rotation.
Begin with the existing wing setup and reference suspension settings, then
change one control at a time. Compare at the same fuel load, speed and tyre
condition. Indy camber is a provisional grip adjustment, without camber thrust
or suspension geometry; see the travel notes for its equation and limits.

## Model boundaries

In the original filtered mode, front/rear loads include fuel, downforce, banking support and
longitudinal transfer. Lateral contact force creates a roll moment through the
configured CG height. A 0.12-second response filters this moment, which is split
between axles by roll stiffness and converted into load transfer using track
width. This avoids counting gravity on a bank as additional tyre force. Positive
leftward tyre force moves load to the right tyres. Axle totals are conserved and
wheel loads cannot become negative.

Each side evaluates half of the axle-reference tyre curve at twice its individual
load. This preserves axle stiffness calibration. Peak capacity now uses the
proposed ICR2 load-efficiency polynomial on the actual individual load, with
0.469078 native load units per newton and a 1.1 front-pair adjustment. Zero-load
friction is 1.749509, from the baseline compound factor 58200. This conversion
is provisional, matched to the static weight in the Indy recording. Smooth
arithmetic avoids the original integer steps near wheel lift. Cornering stiffness
retains its separate 0.85 exponent, and post-slide force retains its 85% floor.
Above native load 4000 (8.53 kN rear, 7.75 kN front), peak force now follows
a power law with exponent 17362/44890, matched to the polynomial's value and
first derivative at the join. This preserves the lower-load calibration while
keeping absolute force increasing with diminishing gains and effective friction
decreasing. It removes the old extrapolation's absolute-force collapse above
10.47 kN rear / 9.52 kN front and subsequent recovery at its efficiency floor.
This is a provisional continuation, not a measured high-load tyre fit. See
[Atlanta correction and validation](tyre_high_load_fix_2026_10_23.txt).
See [the proposed curves](plots/proposed_tyre_load_dropoff.png) and
[binary investigation](icr2_tyre_binary_review.txt) for the calibration basis.

Parameters are provisional. Each wheel has its own contact velocity and
rotational speed. The rear differential couples rear rotational states through
a bounded friction clutch. Outside the Indy travel model there is no suspension
travel, camber or separate physical surface sampling. No mode has roll-centre
geometry or unsprung mass. In the original filtered mode, wheel-lift clipping does not
model rollover or redistribute excess roll moment. The existing yaw-based bank
support approximation remains. Tyre condition is still one value for the car.

## Verification and baseline

- [Saved baseline](../tools/fixtures/texas_before_four_tyre_loads.json): old
  parameters, model hash, Texas replay peaks and the latest driven 6/3 summary.
- [Load tests](../tools/validate_tyre_loads.gd): conservation, signs, wheel lift,
  force limits, load sensitivity, roll balance, bank gravity and reset.
- [Setup/display tests](../tools/validate_roll_setup.gd): pit controls, per-track
  persistence, invalid data, restrictions, unchanged steering and F5 diagnostics.
- [Lift tests](../tools/validate_lift_off.gd) compare 60/120 Hz. In the historical
  polynomial trial, the Texas entry/exit/late steering replays exceeded their
  old slide bounds. Their peak sideslip is approximately 65/56/18 degrees;
  the previous grip curve gives about 3/8/3 degrees (the old exit case already
  exceeds its bound). Both frame rates agree. These are unchanged-input replays,
  not fresh driving laps; this trial needs track testing before further tuning.
  Tyre loads, oversteer recovery, gearbox, rear differential and player-adapter
  validations pass. The legacy slide bounds have not been relaxed.

Telemetry adds load, peak capacity, usage and normalized demand for each corner,
plus current front roll stiffness, filtered lateral contact acceleration and
front/rear transferred load. Demand 1 is the force peak; values above 1 are
post-peak. See [equations](player_physics_model.md) for details.
The sidecar configuration records `tyre_load_curve` model
`icr2_load_monotone_continuation_v2`, its transition, force exponent and
provisional normalization so recordings distinguish it from the polynomial trial.

Bar adjustment sensitivity is halved around 100%: the displayed 50–150%
range maps to 75–125% physical stiffness, in 2.5% stiffness increments per click.
