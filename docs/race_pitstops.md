# Race fuel stops

Race Weekend Setup includes a temporary **Max Fuel Capacity (US Gallons)** setting,
from 2 to 35 gallons (default 35). It applies to player and AI in races; practice
retains its normal tank and pit fuel selection. Standard consumption is 35/60 gallons
per nominal mile-oval lap; some AI lose one or two laps or gain two or three laps
per tank through consumption variation. See [race strategies and failures](race_events.md). Formation and pit
lane distance also consume fuel, and the existing fuel-weight pace effect remains.

At Indianapolis, a full 35-gallon tank covers 35 green laps (1 gallon per lap)
for both player and AI before strategy variation. AI efficiency profiles give
33, 34, 35, 37, or 38 laps. Smaller tanks retain the player's base consumption,
so 3 gallons covers 3 player laps; AI strategy offsets still apply.
The track's `full_tank_range_laps` setting also extends tyre life in proportion
to the longer stint; other tracks retain their existing calibration.

For a quick test, select **10 laps and 3 gallons**. This gives about five nominal
laps per tank and produces repeated stops in the race.

AI checks fuel at the pit approach. With roughly one lap remaining (including a
safety allowance to reach its assigned stall rather than starting another lap), it
follows the pit entry route to its assigned stall, takes service, then rejoins
using the existing pit exit/merge logic. Pit-lane speed limiting and race lap
counting remain active. Service includes a two-second setup plus fuel delivery;
an empty 35-gallon tank takes a seeded 10-13 seconds total. Smaller refills take
less time. Tyres run concurrently with a six-second minimum when selected.
These are gameplay timings rather than measured historical crew performance.
Punctures force tyre replacement. Existing pit collision ghosting is retained.

The default AI stop refills to capacity and replaces tyres before the final fuel window. Under caution,
lapped AI may select a fuel-only short-fill or stay out to try to earn a
wave-around; see [cautions](cautions.md). Actual pit-exit order determines success.

At Indianapolis, normal practice and race stops peel off through Turn 4 at
entry speed, using a long curved connector onto the paved approach. Braking is
planned to the painted 60 mph limiter line, about 190 m beyond the pit-path
origin, rather than slowing on the racing line for that origin. The limiter
boundary is refined between route samples, with a 2 m braking margin. The assigned
stall has its own braking envelope: hold lane speed until braking at 7 m/s² for
the actual stall connector, take that connector at up to 14 m/s (50 km/h), then
brake to rest. Failure returns retain their separate inside-lap route.

The October 24 Indy entry check reduced the final 100 m from about 10.0 to
6.4–6.5 seconds and the final 40 m from 5.8 to 3.6 seconds. From the same
350 km/h Turn 4 commitment to the first race stall, total transit fell from
19.7 to 14.4 seconds; limiter arrival rose from 66.2 to 80 km/h. These are
isolated AI measurements, rather than a calibration against a recorded player stop.

When a tank can cover the remaining race distance, the crew automatically sets
the target for player and AI using the leader's progress and each car's green-flag
fuel burn. It adds two laps of reserve where capacity allows. Fuel already in the
tank counts toward that target.

On the **F3 Fuel** panel, use **- 1 GAL / + 1 GAL** to set the next stop's target
before the final fuel window. The panel shows **Auto** during that window. Use
**Tyres: YES / NO** to select tyre service. These choices do not alter fuel
already in the car and cannot be changed during service. A target below the
current load never removes fuel. Earlier stops default to a full tank and fresh tyres.
The LCD shows the service countdown; control is released automatically when
service finishes. A finished session does not release cars from service.

[Cautions](cautions.md) add pit closure/opening, emergency fuel permission,
strategic AI stops, blend-line returns and wave-around lap recovery.

Regression checks:

- `--headless --path . --script res://tools/validate_fuel.gd`
- `--headless --path . --script res://tools/validate_race_pitstops.gd -- --traffic`
- Add `--full-field` to test the complete ICR2 roster.
- `--headless --path . --script res://tools/validate_indy_pit_entry_speed.gd`
  checks inside/racing/outside approaches at 100, 220, 350 and 380 km/h to early,
  middle and late stalls, including late commitment, paved-route clearance,
  limiter arrival speed (before the speed-zone clamp), stall-approach time and
  assigned stalls. Add `-- --race` to check race fuel commitment and service
  initiation; `-- --quick` runs three centre-lane cases. `--baseline` skips the
  minimum-pace assertions when measuring an older speed plan.

Known integration issue: the seeded 15-car traffic test completed the race and
all cars refuelled, but Taylor Reed fell below the track after the first rejoin.
The regression now reports below-track movement as a failure; full-field traffic
and track-contact behaviour still need investigation. Two-car traffic tests
complete repeated stops without this issue.
