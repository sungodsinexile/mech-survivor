# Racing expansion: propulsion and the first pack

**Historical experiment record:** the owner has selected Momentum with orientation drift, separate energy/armor with both recharges delayed by impact, held boost, centered HUD, and Predictive AI only. Enhanced contact is standard; blade + shove remains an active comparison. Old selector/setup commands below describe the historical build, not current behavior. Refer to the README for current controls.

## Playtest decisions (provisional)
Shared and sustained are the prototype defaults. Previous separate-resource, legacy-tank and pulse modes remain selectable in both the laboratory and the race. Existing saved drift grip, steering, camera and frame data are untouched; no changes to the baseline light/heavy presets. The resource recharge and wall-damage tuning also remains unchanged. The lack of strategic impact in solo play is a reason to test with a pack, not to add arbitrary punishment.

## Sustained boost
Hold Square/Q/E to apply extra forward acceleration along mech heading, including in the air. Release stops spending and thrust immediately. The cap is a limit on the forward velocity component, not a velocity snap. A partial final tick of energy yields a proportional impulse. A boost at the cap only pays for thrust that can fit below that cap; there is no pulse cooldown or automatic lateral sidestep. Existing passive recharge still applies, so an empty capacitor can provide a very weak trickle of thrust. Dedicated pulse boost still uses the original impulse, cooldown and grip behavior.

Frame tuning → Sustained boost (both frames start with the same new values):
- sustain_accel = 40 m/s²
- sustain_burn = 1 second-of-jet units per second
- sustain_speed_factor = 1.18 × base top speed

These are test values, not chassis balance. The lab readout and CSV/JSON now record the propulsion mode, held input and actual sustained thrust. Solo best laps/ghosts separate sustained and pulse; old pulse records remain accessible in pulse mode.

## Tracks
Esc/Select selects a circuit:
- Original proving ground (~6.1 km): existing aerial challenges and obstacles.
- Technical (2.09 km): existing 90-degree turn and hairpin.
- Speedway (3.43 km): two 900 m straights, two 260 m radius sweepers, 48 m road. High-speed, long-commitment comparator.
- Ridgeline (3.34 km): 38 m road, 750 m rolling straight, 160 m sweeper, 140/80 m turns, 110 m hairpin, rolling hills and a sharper return crest. Mixed speed, trajectory and vertical comparator; no mandatory jump or artificial shortcut.

The new tracks share the existing road, bank, wall, checkpoint and start-gate construction. They deliberately have prototype visuals and no additional hazards or invisible boundaries. The speedway is not intended as a finished level; it is an experiment designed to reveal sustained speed differences.

## Pack racing
Select **Race: 4 rivals / 3 laps** from the menu. The selected track is reloaded with a staggered grid, two light and two heavy named opponents. Start/Enter restarts; select Solo time trial to return to isolated ghost driving. Mode selection is session-local, and time trial remains the launch race mode.

Each NPC is a RacerMech, with the ordinary acceleration, steering, traction, boost, jets, resource deductions and world collision physics, using the same saved per-frame tuning if present. The runtime course driver comes from the existing smoke-test driver (tests now use a thin compatibility script); rival drivers add look-ahead corner speeds, lane preferences, simple nearby avoidance, individual grip-planning aggressiveness and charge reserves. They use sustainable thrust on open sections and save juice for aerial obstacles on the proving ground. They don't receive speed cheats, rubber-banding, automatic drift rewards or recovery teleports to the racing line. Stranded cars may use the same checkpoint reset as the player after 4 seconds below 5 m/s; falls reset to their own last checkpoint. Experimental reserves are not refilled by these resets.

The race has player-only camera/audio HUD, color/name labels, live position by checkpoints and progress, three validated laps, and a finish placement screen with cumulative contact and resource totals. Rivals that finish clear the track; the session ends when the player finishes, so there is not yet a full after-race classification of trailing opponents. Ghost saves are not loaded or written for packs.

Vehicle contact is physical and uses a modest symmetric normal impulse with mass influence, relative approach speed, a per-pair 12-physics-tick cooldown, and half the wall-impact cost curve for each vehicle. It does not force spinouts. It is not yet a polished contact/combat system; no attacks, weapons, AI aggression, damage eliminations, or catch-up mechanics. Contact cost remains provisional.

## Playtest protocol
- Save any chosen drift grip values per chassis before switching tracks. Compare the same resource and propulsion modes throughout. First run solo on Speedway and Ridgeline with both chassis: note speed, line selection, missed braking, and charge at exit. Do not use best times alone.
- Then run pack races starting on the technical circuit and Speedway. Observe whether contact or depleted charge changes in-race decisions, whether passing is readable, and whether opponents provide credible pressure without cheating.
- If boost drains instantly or feels unlimited, inspect sustain_burn/accel before modifying armor or recharge. Report the existing drift tune so it can become a shared baseline, rather than assuming the exact user-local value.
- The original proving ground is supported, but its obstacle-heavy route can make the basic AI fall far behind; it is a less reliable opponent benchmark and a good later aerial/pathfinding test.

## Validation (Godot 4.8 headless)
All eight suites passed: lab 71 checks per chassis; original legacy regression 21; technical regression 6; Speedway pack 17; Ridgeline pack 16; technical pack 14; original pack 14 (230 total). Pack probes drove the player through three laps and verified countdown, pause, finite finish, rank change, symmetric contact cost and separate ghost namespace. All four rivals completed at least one lap on all four courses; many completed three before the test player finished. Natural contacts were observed in multiple runs. Automated runs don't prove human driving feel, controller/HUD readability, final AI strength or rendered performance. See the [known headless audio shutdown issue](HEADLESS_SHUTDOWN.md) (investigated subsequently).

Run pack regression:
```
godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/pack_probe.gd
```
Replace speedway with ridgeline, technical or original.
