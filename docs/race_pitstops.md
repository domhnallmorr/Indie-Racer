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
an empty 35-gallon tank takes 10.8 seconds before execution time. Smaller refills take
less time. Tyres run concurrently with a six-second minimum when selected.
These are gameplay timings rather than measured historical crew performance.
Punctures force tyre replacement. Existing pit collision ghosting is retained.

Player and AI each draw one independent delay per race stop, including splashes.
The delay applies after taking the longer of fuel and tyre service. On 90% of
stops it is silent. Of those stops, 15% add 0–0.25 s, 45% add 0.25–0.75 s,
30% add 0.75–1.25 s and 10% add 1.25–2 s. A clean full refill averages 11.51 s.

On the remaining 10%, a reported incident replaces that variation. Per stop,
6% add 2.01–4 s, 2.5% add 4.01–7 s, 1% add 7.01–12 s, 0.4% add 12.01–20 s
and 0.1% add 20.01–40 s. All cars use the same odds.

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

On the **F4 Fuel** panel, use **- 1 GAL / + 1 GAL** to set the next stop's target
before the final fuel window. The panel shows **Auto** during that window. Use
**Tyres: YES / NO** to select tyre service. These choices do not alter fuel
already in the car and cannot be changed during service. A target below the
current load never removes fuel. Earlier stops default to a full tank and fresh tyres.
The LCD shows the service countdown; control is released automatically when
service finishes. A finished session does not release cars from service.

[Cautions](cautions.md) add pit closure/opening, emergency fuel permission,
strategic AI stops, blend-line returns and wave-around lap recovery.

At pit entry on the final lap, AI cars check the remaining racing-line
distance to the timing gate. They can stay out below the normal pit trigger
if they have enough fuel for that distance plus 3% or 10 m, whichever
allowance is larger. A lapped car also checks whether the leader is ahead
on the road and projected to cross first. Punctures retain the usual pit
rules. Cars still return to their boxes after taking the flag.

## Fuel saving

In practice, private testing, qualifying or a race, use **F4 Fuel**,
press **comma** for richer or **period** for
leaner, or assign the two fuel mix buttons in wheel setup. The mix applies
on green laps. It pauses in pit lane and under yellow, when the usual
caution burn applies. Each session starts on Normal.

| Mix | Fuel per metre | Engine power | Range from 35 normal laps |
|---|---:|---:|---:|
| Normal | 100% | 100% | 35.0 laps |
| Lean | 97% | 98% | 36.1 laps |
| Extra Lean | 93% | 95.5% | 37.6 laps |

F4 shows green range at the selected mix, full-tank range and the estimated
surplus or shortfall to the flag on the fuel currently aboard. A negative
margin excludes future refills. For example, with 36 laps remaining on a
35-lap load, Lean leaves very little margin. Extra Lean buys another
1.5 laps at a higher cost in acceleration. Drafting still reduces drag.
Automatic final fills budget Normal burn so the driver can turn the power
back up. Earlier manual targets still apply outside that window.

Each AI driver has a **30% chance per race** of considering fuel saving.
The decision holds through pit stops and cautions. Drivers who opt in
check feasibility at the timing line, on rejoining and after cautions.
They consider finishing with zero, one or two further fills, allowing for
whole laps between pit entries and fuel to reach the stall. They use the
mildest mix that can avoid an extra stop with a small reserve, provided
the estimated pace loss is less than a green-flag stop. The estimate
assumes 60% of the lap is power limited and no guaranteed tow or yellow.
Drivers saving fuel skip optional early traffic stops. The race log records
changes as `fuel_mix` events.

## Early stops in lap traffic

Under green, an AI driver can bring a scheduled fuel stop forward by one
to four laps. A car being lapped must be within two seconds up the road
and must have limited the driver's planned speed by at least 0.8 m/s for
one continuous second. This can happen directly or through a queue of
cars each held up by the next. A nearby car in a clear lane has no effect.

At pit entry the driver checks fuel range and the leader's remaining race
distance. The AI stays out if it can already finish or if the early stop
would increase the estimated stop count. The comparison allows for the
normal pit-entry fuel reserve and assumes green running.

Each eligible driver gets **one 30% chance per fuel stint**. Declining
means waiting for the regular stop unless a caution, puncture or other
ordinary pit rule intervenes. The driver has no forecast of traffic at
pit exit. Usual service, cold tyres, fuel weight and merge checks apply.
The race event log records each `traffic_pit_decision` with the car causing
the delay, time held up, laps early and decision.

Regression checks:

- `--headless --path . --fixed-fps 120 --script res://tools/validate_traffic_pit_strategy.gd -- --live`
  checks the draw and drives a Homestead early stop through service and rejoin.
- `--headless --path . --script res://tools/validate_final_lap_pits.gd`
  checks Homestead. Add `-- --mile` for Mile Oval's offset finish line.

- `--headless --path . --script res://tools/validate_fuel_mix.gd`
  checks F4, mixture selection, green and yellow burn, straight-line pace,
  drafting and end-of-race stop decisions. Add `-- --live` to run a
  ten-lap race starting with 9.65 nominal laps of fuel.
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
