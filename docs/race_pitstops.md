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
follows the pit entry route to its assigned stall, stops for a randomly sampled
10-13 seconds, refills
to the selected capacity, then rejoins using the existing pit exit/merge logic.
Pit-lane speed limiting and race lap counting remain active. Service time is fixed
when the stop begins, regardless of fuel added, then counts down on the LCD. No tyres, repairs or pit crew animation
are included in this first version; existing pit collision ghosting is retained.

At Indianapolis, normal practice and race stops peel off through Turn 4 at
entry speed, using a long curved connector onto the paved approach. Braking is
planned to the painted 80 km/h limiter line, about 190 m beyond the pit-path
origin, rather than slowing on the racing line for that origin. The assigned
stall has its own braking envelope; early stalls need a slower arrival at the
limiter. Failure returns retain their separate inside-lap route.

The player also receives a randomly sampled 10-13 second refill when stopped and aligned in their
assigned race stall. The LCD shows the refill countdown; control is released
automatically when service finishes. A finished session does not release cars
from service.

[Cautions](cautions.md) add pit closure/opening, emergency fuel permission,
strategic early AI stops and controlled returns to the tail of the pace-car train.

Regression checks:

- `--headless --path . --script res://tools/validate_fuel.gd`
- `--headless --path . --script res://tools/validate_race_pitstops.gd -- --traffic`
- Add `--full-field` to test the complete ICR2 roster.
- `--headless --path . --script res://tools/validate_indy_pit_entry_speed.gd`
  checks inside/racing/outside approaches at 100, 350 and 380 km/h, including
  late commitment, paved-route clearance, limiter speed and assigned stalls.

Known integration issue: the seeded 15-car traffic test completed the race and
all cars refuelled, but Taylor Reed fell below the track after the first rejoin.
The regression now reports below-track movement as a failure; full-field traffic
and track-contact behaviour still need investigation. Two-car traffic tests
complete repeated stops without this issue.
