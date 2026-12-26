# Resource economy experiment

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

Historical A/B baseline. The subsequent [racing expansion](RACING_EXPANSION.md) selects Shared and sustained boost as prototype defaults; pulse mode reproduces the original experiment.

## Question
Does spending the same reserve on propulsion and armor make fast, smooth piloting more rewarding than independent reserves, without making recovery after errors feel hopeless?

## Comparators
Select Esc / Select → Resource: Legacy / Separate / Shared in either scene. Selection restarts the current race or lab trial. Legacy started by default at the time of this experiment. Active recovery is now default across all three, with forced spinout available only as a lab comparison. Air alignment, drift controls, pulse boost cost, cooldown, steering and chassis presets have not been retuned.

- **Legacy:** existing ground-refilling booster tank, no energy armor. Active recovery is the new common default.
- **Separate:** independent booster and armor pools, each with the frame's existing fuel capacity. Impacts drain armor; quick boost and jets drain boost fuel.
- **Shared:** same protection, thrust costs and recharge as Separate, but both spend the booster pool. No armor reservoir in use.

A/B is Separate vs Shared; Legacy is a historical reference, not a controlled A/B comparator. Independent pools intentionally offer more combined stored resource. The experiment tests whether that flexibility is preferable to the shared tradeoff.

## Rules and units
Resource uses the existing seconds-of-jet units. At baseline the light has 2.4 capacity (0.5 cost per pulse); heavy 1.15 (0.4 per pulse). A collision's normal approach speed relative to the chassis crash threshold determines cost and severity. A scrape at half threshold costs 11% capacity; a crash at threshold costs 22%. Costs beyond capacity are partially paid, and the cushion is proportional to the paid fraction. Default cushion halves the additional scrape loss or crash tangential loss when fully funded. Normal momentum is still lost; head-on crashes still rebound, even at full charge. Grinding costs charge and retains its usual speed penalty. Experimental crashes retain a fraction of actual tangential velocity, rather than the legacy formula based on total speed. Hard landings and sideways landing crashes remain the old physical response and do not spend the new armor.

Both experimental pools refill at 6% capacity/second (on ground or in air), after 0.75 seconds without a damaging wall contact. Refill is capped below the rate of jet expenditure; jet thrust is proportional to actual fuel paid on the last partial tick, not a free full tick. Default recharge is much too weak to hover indefinitely; extreme tuning can change flight viability and requires its own test. Empty charge does not kill, alter base throttle/brake/steering, or force a spinout. Quick boost still requires its full cost; holding does not auto-repeat. Race checkpoint reset does not refill experimental pools, avoiding a reset-to-refill exploit. New races and lab trials start full.

## Live tuning and observation
Frame tuning → Resource experiment:
- resource_recharge (fraction/second)
- resource_recharge_delay (seconds)
- impact_cost (fraction of capacity at crash threshold)
- armor_cushion (fraction of extra loss absorbed at full payment)
- grind_cost (fraction/second)

Save any desired frame tuning before switching/restarting races; saved tuning is reloaded consistently. Use the same settings in both test modes. Race HUD labels the capacitor vs booster, adds an independent armor bar only in Separate, and displays separate impact vs propulsion feedback. Lab shows mode, charge percentages and cumulative thrust/impact expenditure. CSV adds armor charge and cumulative thrust/impact expenditures and actual fuel/armor regenerated; JSON includes mode and all tuning. Best lap/ghost files are isolated by track, frame and resource mode; pre-active-recovery records are preserved on disk but no longer loaded.

## Playtest method
1. In the lab, use Wall approach without boost, then repeat after spending charge. Compare glancing and square contacts, recovery and the ability to boost away afterward.
2. Technical circuit: three clean laps in Separate, then three Shared, then reverse order. Use the same chassis/tuning; repeat with the other chassis. Try deliberate overboost on the straight vs conserving boost for exit.
3. Record typical lap time, charge at corner entry/exit, recovery after error, whether impact/boost spending was clear, and whether conserving charge makes racing interesting or makes you reluctant to use propulsion. Report subjective feel separately from lap time. A single hot lap is not sufficient.
4. No NPCs are present, so pack aggression, combat feedback, catch-up economics and whether the leader snowballs cannot yet be decided. Flight route implications are also deferred.

Next experiment, only after resource choice: sustained boost (continuous duration-based thrust) against the current discrete pulse, with one resource mode fixed. Do not change drift handling in the same comparison.

## Automated validation
Headless Godot 4.8: lab suite on light and heavy (62 checks each), original course regression (21 checks), technical circuit regression (6 checks). Checks include real wall collisions, equal A/B crash response at equal charge, reserve coupling, depleted control, recharge delay/rate, jet and pulse payment, checkpoint reset, distinct ghost paths, CSV metadata and existing UI/physics checks. These are behavioral and regression tests, not evidence of driving feel. See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md) (investigated subsequently). Rendered HUD, controller feel and actual competitive racing are not validated by headless tests.

## Dec 25 — boost commitment and opening charge comparison

Owner finding: competitive AI now creates more encounters, but boost is almost always available, reducing the value of choosing when to spend energy. Before ranged combat, compare three independent rules under **Esc → Experiments**:

- **Starting energy:** Full (baseline) / Empty. Empty starts full races and lab trials with zero energy and full armor; no charging during the countdown, charging begins at GO. Authored section charge remains the explicit section entry control. Death replacement and manual/checkpoint recovery retain their existing rules.
- **Armor-backed propulsion:** Unrestricted (baseline) / Active boost only. An uncommitted directional boost requires enough energy for the currently selected input mode's ignition-cost mark (hybrid ignition or existing side cost). A paid boost can continue into armor while the directional request remains held, including steering its vector. Neutral input ends that session; another start needs energy above the mark. Discrete repeated impulses need their own energy cost; prepaid kick/side tails finish as before. Denied held requests still recharge, and a held request can begin sustain at the threshold (a new hybrid kick still requires the usual fresh gesture). Jets and attacks remain energy-only. Combine Empty with Active boost only to prevent immediate armor-funded launches; Empty alone deliberately leaves the original reserve rule intact.
- **Recharge while boosting:** 0–100% of ordinary energy recharge, 100% baseline. Applies while a paid directional boost is held (including at its speed cap) or a prepaid directional impulse is delivering its tail. Outside that state ordinary recharge resumes. Armor recharge, impact delay and energy-only jump jets remain unchanged; the old armor-overboost recharge lockout remains. The slider is live; restart to ensure a clean race comparison. Lab automatically resets on changed settings. Save settings as default writes these choices via the existing experiment snapshot; existing saved defaults and frame tunes are untouched.

Both physical racers and predictive planner budgets/ground rollouts observe the new rule. Existing ghost filenames are retained at baseline; nonbaseline energy settings use separate suffixes; a live recharge change invalidates disk ghost saving for that run until restart. Lab CSV and race JSON include the experiment snapshot, actual directional propulsion time (including prepaid tails), empty energy time/state, commitment and readiness; lab readout includes duty cycle, empty time and armor spent on propulsion. Compare Full/Unrestricted/100% vs Empty/Active/100%, then repeat at 50% and 0%. Watch opening pack duration, boost duty cycle, ability to correct lines, expend armor for one decisive maneuver, time empty and frame-specific pace. Keep ranged attacks, automatic melee, frame balance and damage unchanged.

### Follow-up selection (Dec 25)
Four same-course Shipyard race exports showed AI boost time dropping from 19% to approximately 12% with the gate active, while the human's boost activity did not decrease. AI ignition frequency was several times the human's. Empty + Active + 50% became the working default, with the separate efficient-open-road AI policy enabled. A tunable extra energy buffer of 0.25 for a fresh AI boost (not a player requirement) encourages more deliberate use; set it to zero to compare. The planner and live controller share that rule. Confirm competitive behavior across frames and courses rather than assuming the buffer fixes pace.

Automatic side shoves are an energy-free, mass-dependent positioning reward, while manually fired forward pulses cost energy only. Set ranged fire Off to use the original contextual melee comparator. Ranged rivals are opt-in for controlled testing. See README for current test setup. No item pickups or position-dependent power changes.
