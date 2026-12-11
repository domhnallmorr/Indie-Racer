# Indie Racer Lessons Learned

Keep a record of gameplay bugs that could recur in a future version or an
engine port. For each new entry, capture the symptom, the rule to preserve,
and a reproducible regression check.

## Pit lane lap scoring

**6 December 2026, Homestead.** The player lost a scored lap during a pit stop.
The car crossed start/finish on the pit road just outside the active timing
gate. The next crossing on the main track scored, leaving the player one lap
short. An audit found similar gaps on 11 other tracks. At Atlanta, the AI's
offset pit route scored while the player's route missed the gate.

**Rule to preserve.** During a race, count one lap when a car crosses
start/finish forward after passing the required checkpoints in order, even if
the crossing is in pit lane. Author timing coverage per track across the
racing surface and any legal pit pavement that crosses a timing plane,
including approaches. Use separate ranges where the surfaces are separated
by infield. Apply the same scoring rules to player and AI. Keep pit-lane
crossings from starting a qualifying lap.

**Regression check.** Replay a full lap through pit entry, a stop, and pit
exit using both the player and AI routes. Verify that start/finish scores
once in pit lane and again on the next lap after rejoining. Include off-centre
lines, a crossing through the infield gap where there is one, and a repeated
start/finish crossing without the checkpoints. Run through the normal timing
updates at the supported sampling rates. [Godot pit-lap replay](../tools/validate_pit_lap_scoring.gd)

## Caution restart after an electronics failure

**6 December 2026, Homestead.** Just after green, Brandon Erwin suffered an
electronics failure and began limping back to the pits. Robby McGehee and
Robbie Buhl were still waiting for him to accelerate before leaving
formation, so they stayed near 100 km/h under green. In the reproduction,
Sam Hornish caught the group and braked to 107 km/h behind Buhl.

**Rule to preserve.** Keep restart eligibility current until the release
sequence is complete, including after green. Remove withdrawing, retired,
and pit-lane cars from the sequence so followers can react to the next
eligible car ahead. If that car is released but cannot accelerate under
green, use a bounded wait before starting the follower's normal reaction
delay. Once released, the follower uses normal traffic avoidance. The
failed car can continue limping to the pits under green.

**Regression check.** Trigger the electronics failure after green but before
the following cars have left formation. Verify that the failed car continues
its return, the remaining cars leave formation in order, and the restart
sequence completes. Repeat with an eligible car held at pace speed to verify
the timeout and reaction delay. Include a normal full-field restart to check
release order. [Godot restart withdrawal replay](../tools/validate_restart_withdrawal.gd)
