# Frame performance and resource economy

2026-12-24 — following two unchanged-revision Shipyard pack exports. Across the
previous three runs there were 52 rival resets; across the two latest runs there
was one. The Light player could win using active thrust but Light rivals used 92–105
ignitions versus the player's 23 over the active-propulsion capture. Their
ignition share of propulsion charge was roughly half; the player's was about 18%.
This is evidence of an inefficient policy, not proof that every kick was wasted.
The mountain course was independently playtested (third, then first). Heavy
dominance on Speedway was reported even with different player chassis.

## Design intent

Starter mechs are reference engineering solutions, not finely balanced final
builds. Validate several viable piloting philosophies before customization.
Light: responsive recovery and opportunistic vectoring. Medium: deliberate
timing and strong impulses. Heavy: anticipatory momentum and sustained thrust.
Not fixed classes or mandatory AI personalities. No rubberbanding, hidden
resource discounts, or altered physics for rivals. Do not equalize all track
times; test tradeoffs across straights, hairpins, obstacle lines, jumps, contact
and point-to-point sight reading. Skill ceiling and recovery are separate from
maximum speed. One dominant solution across every course would be a problem.

## Live model

Esc → Tuning → Frame physics → Performance comparison. Calculates all three
current drafts (including unsaved edits) without changing any values. The armor
reserve is the current AI policy, not a hard player limit. Hybrid mode only.
No new physics work per tick for the calculator.

- Kick delta-v = peak acceleration × falloff / 2; efficiency = delta-v / ignition cost.
- Held thrust efficiency = sustained acceleration / charge burn per second.
- Energy-backed full-power duration = (energy capacity − ignition cost) /
  (burn − energy recharge), then armor-backed duration = expendable armor / burn.
  Ignition overflow is paid from armor, and neither pool recharges while
  armor-backed propulsion is latched. Full-power duration is an idealized
  calculation, not the duration of holding the stick at the cap.
- Flat straight boosted ceiling = base speed × multiplier. Holding it offsets
  overspeed drag; charge/s = burn × drag / sustained acceleration, capped by
  available thrust. If recharge exceeds this cost, a nonempty energy pool can
  sustain the boosted ceiling indefinitely in the ideal case. If sustained
  acceleration is weaker than drag, that ceiling is not maintainable.
- Grip-only turning radius is v²/grip, shown at 80 m/s for comparison (not
  steering/yaw limits, drift, road load, or lateral thrust).
- Recharge times assume released inputs, no impact lockout and empty pools.

Current shared tuning after the latest changes:

| Frame | Speed ceiling km/h | Held delta-v / charge | Ceiling charge/s | Energy recharge/s | Net charge/s |
|---|---:|---:|---:|---:|---:|
| Light | 353 | 32.0 | 0.281 | 0.200 | +0.081 |
| Medium | 426 | 38.1 | 0.236 | 0.200 | +0.036 |
| Heavy | 467 | 53.2 | 0.132 | 0.150 | -0.018 |

Negative net means energy recovers while maintaining the ideal ceiling. This
explains why shortening Heavy energy capacity alone may not fix long-straight
dominance. Its high ceiling, efficient sustain, lower overspeed drag and recharge
combine to create an effective continuous boost regime. Actual corners, impacts,
and resource expenditure interrupt this regime. Do not automatically rebalance.

## Optional Phase 6 propulsion comparator

AI & Racecraft → Efficient open-road propulsion (default OFF). On a complete
clear corridor with the actual boosted ceiling available now and ahead, continue
a held thrust through the ceiling rather than releasing with a 1 m/s gap.
Require a larger charge buffer for a new ignition than for continuation.
Uses identical decisions in live controls and the existing rollout, with no
extra rays, paths, or acceleration. Escape, landing and corner policies unchanged.
Telemetry settings history captures the switch; compare same course, roster and
tuning with only that switch different.

The isolated 20-second flat-road probe steps actual hybrid debit and recharge
with straight-line overspeed drag (not a full race). In current shared tuning:

| Frame | Ignitions old/new | Mean speed m/s old/new | Propulsion spent old/new |
|---|---:|---:|---:|
| Light | 1 / 1 | 97.14 / 97.94 | 5.83 / 5.85 |
| Medium | 1 / 1 | 117.64 / 118.44 | 5.01 / 5.03 |
| Heavy | 25 / 1 | 129.28 / 129.80 | 7.85 / 2.87 |

The new policy mainly helps the already dominant Heavy; therefore keep original
policy by default and use the switch for controlled comparisons. Poor Light
resource usage likely also involves corner transitions, lane changes and repeated
(re)engagements. Profile those separately before promising a competitive Light.

## Next experiments

1. Compare the left-thumb and active-thrust benchmark on Speedway, technical,
   Shipyard, and mountain with no track changes between A/B races.
2. Add a configurable roster and solo frame-policy comparison, then measure
   sector times, sustained charge, ignition charge, armor spend, and recoveries.
3. Test ceiling maintenance economics by varying one of overspeed drag,
   recharge, or burn at a time. Test steering and grip separately.
4. Develop corner-entry/exit and lateral correction benchmarks before a more
   ambitious resource-aware planner. No universal aggregate power rating.

Headless: `godot --headless --fixed-fps 60 --path . -- --course=speedway --shared-tuning --test=res://tests/frame_performance_probe.gd`
