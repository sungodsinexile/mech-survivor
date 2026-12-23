# FRAMECROSS — Playtest SFX inventory

Living asset and implementation tracker for the piloting lab. Update as sounds are sourced, generated, hooked up, mixed, and tested. The aim is to make physical movement and racecraft legible through sound: experimental jet aircraft, industrial machinery, and mechanical skating, not conventional car engines or generic sci-fi effects.

## How to use

- **High:** experienced in essentially every race, or essential to piloting feedback.
- **Medium:** situation-dependent, but useful feedback or immersion.
- **Low:** infrequent, optional polish, or a deferred feature.
- **Assets:** Missing / Candidate (existing but not evaluated for this use) / Present (dedicated files exist) / N/A (mix/processing).
- **Wiring:** Missing / Shared or fallback / Partial / Wired / Deferred.
- **Playtest:** blank = not yet verified; record test results, mix changes, or remaining work.
- Initial statuses are a source-code/file inventory, **not** an audition or runtime verification. Keys are proposed unless marked as existing; a key can differ from the board node name.

Supported files: `<key>_01.wav`, `<key>_02.wav`, etc. (WAV, OGG, MP3). Open `sounds/sound_board.tscn` and run **Sync audio files** to populate variants; existing mixer settings are retained. New keys appear under New and need a gameplay trigger and appropriate mixer/positional/loop settings before use. One-shots should have variation and sensible repeat limits; continuous sounds should loop seamlessly. Avoid creating a new sound for every frame or every small state change.

## Propulsion and movement

| SFX | Priority | File key (proposed unless existing) | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Engine cruise | High | engine_cruise | Continuous turbine whine with mechanical undertone; pitch and level respond to throttle and speed. | Present | Wired | |
| Engine acceleration | High | engine_accel | Rising turbine spool and increasing exhaust pressure. | Candidate | Partial | Can build on existing engine loops. |
| Engine deceleration | Medium | engine_decel | Turbine winds down, soft pressure release. | Missing | Missing | |
| Ground skating | High | skate_cruise | Continuous metallic glide, fine surface friction and chassis vibration; only on ground. | Missing | Missing | |
| Wind rush | High | wind_rush | Broad aerodynamic rush growing strongly with speed. | Present | Wired | Board node: wind. |
| Forward boost ignition | High | quick_boost | Aggressive combustion cough and short jet blast, distinct from ordinary throttle. | Candidate | Fallback | Currently shares dodge/boost_start with lateral thrust. |
| Forward boost sustained | High | engine_boost | Turbulent afterburner roar; deeper than cruise. | Present | Wired | Also responds to normal throttle and jets. |
| Forward boost cutoff | Medium | boost_end | Rapid combustion decay and descending pressure hiss. | Missing | Missing | |
| Lateral thrust | High | lateral_thrust | Very short percussive directional gas blast, panned toward firing nozzle. | Candidate | Fallback | Currently requests quick_boost. |
| Drift | High | drift | Metallic scraping and resonant grinding driven by slip and speed. | Present | Wired | |
| Grip loss | High | grip_loss | Increasing unstable contact chatter as grip limit is exceeded. | Candidate | Partial | Existing drift layer also reacts to slip. |
| Grip recovery | Medium | grip_recover | Scrubbing recedes into a brief mechanical settling sound. | Missing | Missing | No free-speed reward cue. |
| Braking | High | brake | Strained actuators, rough skate friction and mechanical whine proportional to braking force. | Missing | Missing | |
| Hop | Medium | jump | Rapid suspension compression/release, pneumatic extension. | Missing | Fallback | |
| Vertical jet ignition | Medium | jet_start | Distinct blast from downward-facing nozzles. | Candidate | Partial | |
| Sustained vertical jets | Medium | jets | Broad jet roar with low-end rumble. | Candidate | Shared | Engine boost layer currently used. |
| Leaving ground | Medium | — | Ground friction falls away, leaving engine and wind. | N/A | Missing | Mix transition, not necessarily a sample. |
| Clean landing | Medium | land | Metallic skate touchdown plus damped suspension. | Missing | Fallback | |
| Hard landing | Medium | land_hard | Heavy chassis impact, plate rattle and forceful hydraulic compression. | Missing | Fallback | Scale by landing severity/mass. |
| Aero surfaces moving | Low | aero_servo | Small electric servos and locking mechanisms. | Missing | Missing | Only when visible movement warrants it. |
| Idle machinery | Medium | engine_idle | Quiet turbine rumble, fans and occasional vibration. | Candidate | Partial | Cruise/cockpit already cover part of this. |

## Collisions and physical contact

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Light racer contact | High | racer_contact_light | Short metallic clack or dull armored knock. | Candidate | Missing | Reuse punch/clang candidates if suitable. |
| Heavy racer contact | High | racer_contact_heavy | Deep collision, chassis resonance and loose plate rattle. | Candidate | Missing | Scale by closing speed and mass; one event per contact. |
| Lateral body check | High | body_check | Forceful armored impact combined with shunt burst. | Candidate | Missing | Can layer existing thrust and contact. |
| Initial wall contact | High | wall_contact | Sharp metallic knock at first barrier contact. | Candidate | Missing | |
| Sustained wall scrape | High | wall_grind | Continuous harsh metal grinding driven by speed and pressure. | Missing | Missing | Current scrape one-shot request has no dedicated stream. |
| Scrape transient | High | scrape | Short abrasive contact burst, separate from ongoing grind. | Missing | Fallback | Fallback hit is also absent from board. |
| Hard crash | High | crash | Low-end impact, metal crunch and short debris tail. | Present | Wired | |
| Obstacle collision | Medium | obstacle_hit | Material-dependent impact: steel, concrete, other geometry. | Candidate | Shared | Current crash sound can cover it initially. |
| Chassis damage | Medium | chassis_damage | Buckling armor, brackets snapping on sufficiently severe hits. | Candidate | Missing | Layer only on strong impacts. |
| Damaged machinery rattle | Low | damaged_rattle | Intermittent loose-metal vibration at low armor. | Missing | Missing | |
| Falling off course | Low | fall | Descending mechanical whine or brief warning, engine cuts. | Candidate | Fallback | Current fall event uses player_death. |
| Respawn | Low | respawn | Short system reinitialization or propulsion startup. | Missing | Missing | Avoid duplicating fall cue. |

## Resources and pilot feedback

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Low energy | High | energy_low | Subtle descending tone announcing limited advanced maneuvering options. | Missing | Missing | Threshold crossing, not continuous beeping. |
| Energy exhausted | High | energy_empty | Electrical sputter or failed ignition, distinct from normal boost cutoff. | Missing | Missing | |
| Insufficient energy for action | High | action_denied | Dry actuator click or brief failed turbine ignition. | Missing | Missing | Trigger only on intentional failed input. |
| Energy recharge resumes | Medium | energy_recharge | Quiet ascending electrical hum or power restoration chirp. | Missing | Missing | |
| Energy fully restored | Low | energy_full | Restrained confirmation tone. | Missing | Missing | |
| Lateral thrust cooldown complete | Medium | shunt_ready | Subtle valve reset or pressure restoration click. | Missing | Missing | Assess whether useful or distracting. |
| Low armor | Medium | armor_low | Distinct warning pulse, different from energy. | Missing | Missing | |
| Armor depleted | Medium | armor_empty | Lower-pitched warning and mechanical strain. | Missing | Missing | |
| Armor restoration | Low | armor_recharge | Quiet electromechanical recharge. | Missing | Missing | |
| Cockpit ambience | Medium | cockpit_atmos | Quiet electrical hum, cooling fans and subtle interference. | Present | Wired | Board node: cockpit. |

## Other racers and spatial awareness

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Nearby rival engine | High | engine_cruise | Spatial turbine noise growing as a rival approaches. | Present | Missing | Reuse engine assets; limited nearby voices. |
| Rival forward boost | High | quick_boost / engine_boost | Positional ignition and exhaust roar. | Candidate | Missing | |
| Rival lateral thrust | High | lateral_thrust | Positional gas burst announcing a nearby line change. | Missing | Missing | Reuse player asset. |
| Rival overtaking | High | flyby | Doppler-shifted engine/air displacement during a fast pass. | Candidate | Missing | Existing flyby files; avoid playing on every position change. |
| Rival drifting | Medium | drift | Spatial skating/grinding showing grip loss nearby. | Present | Missing | Reuse player asset, limit voices. |
| Rival crash | Medium | crash | Spatial impact audible from farther away than ordinary contact. | Present | Missing | |
| Near miss with obstacle | Medium | flyby | Brief sharp aerodynamic rush during a genuinely close high-speed pass. | Candidate | Missing | |
| Distant racing pack | Low | pack_atmos | Faint collective turbine roar further down the course. | Missing | Missing | Prefer pooled/aggregate mix if needed. |

## Combat experiments

Combat is provisional. Use enough sound to judge impact and readability without investing in unvalidated mechanics.

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Attack available | Medium | confirm_target | Short cockpit chirp synchronized with target marker. | Candidate | Missing | Existing weak_open asset; use edge/cooldown gating. |
| Attack unavailable | Medium | attack_denied | Muted negative confirmation when attempted attack cannot start. | Missing | Missing | |
| Shove execution | Medium | shove_start | Rapid actuator movement, servo whine and heavy swinging arm. | Missing | Missing | |
| Shove impact | Medium | shove_hit | Dull armored thump emphasizing momentum transfer. | Candidate | Partial | Current hard_punch request does not match board node heavy. |
| Blade deployment | Medium | blade_deploy | Sharp mechanical extension, latch and brief electric edge. | Missing | Missing | |
| Blade swing | Medium | blade_swing | Fast metallic/energized whoosh. | Missing | Missing | |
| Blade impact | Medium | blade_hit | Sharp strike, brief grinding/sparking tail distinct from shove. | Missing | Partial | Same hard_punch mismatch as shove. |
| Successful attack confirmation | Low | attack_confirm | Subtle cockpit confirmation if physical sound is insufficient. | Missing | Missing | |
| Attack miss | Low | blade_swing / shove_start | Natural swing/retraction without impact. | Missing | Missing | Reuse execution sounds. |
| Showcase attack | Low | — | Distinct layered machinery and thrust signature, unique to action. | Missing | Deferred | No showcase mechanic committed. |

## Race events and interface

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Countdown | High | countdown | Short authoritative retro-industrial electronic pulses. | Missing | Fallback | |
| Race start | High | go | High-energy start signal clear over engines. | Missing | Fallback | |
| Checkpoint crossed | Medium | checkpoint | Very brief timing-system chirp. | Missing | Missing | |
| Lap completed | High | lap | Short timing confirmation distinct from checkpoint. | Missing | Fallback | |
| Personal best lap | Medium | best_lap | Satisfying ascending electronic sequence. | Missing | Fallback | |
| Final lap | Medium | final_lap | Distinct two-tone announcement. | Missing | Missing | |
| Race finished | High | race_finish | Clear completion signal distinct from normal lap. | Missing | Missing | |
| Wrong way | Medium | wrong_way | Intermittent warning after sustained wrong-way travel. | Missing | Missing | |
| Menu navigation | Low | ui_move | Soft electromechanical ticks. | Missing | Missing | |
| Menu selection | Low | ui_select | Firmer switch or electronic confirmation. | Missing | Missing | |
| Manual reset / restart | Low | race_reset | Brief system reset sound. | Missing | Missing | |

## Environment

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Skating on concrete | Medium | skate_concrete | Rough granular friction and gritty vibration. | Missing | Missing | |
| Skating on steel | Medium | skate_steel | Bright metallic resonance, occasional spark-like crackle. | Missing | Missing | |
| Scraping concrete | Medium | scrape_concrete | Coarse abrasion and stone debris. | Missing | Missing | |
| Scraping steel | Medium | scrape_steel | High-pitched resonant metallic grinding. | Missing | Missing | |
| Debris/gravel | Low | gravel | Small particles striking underside of chassis. | Missing | Missing | |
| Passing structural supports | Low | structure_pass | Brief air displacement passing large structures. | Missing | Missing | |
| Tunnel acoustics | Medium | — | Enclosed reflections of turbines, thrusters and impacts. | N/A | Missing | Favor bus/zone processing. |
| Industrial ambience | Low | industrial_atmos | Distant machinery, ventilation and transformers. | Missing | Missing | |
| Steam vents | Low | steam_vent | Pressurized vapor escaping infrastructure. | Candidate | Missing | Existing vent/flame assets may be suitable. |

## First sourcing / generation batch

Prioritize skating, lateral thrust, contact, and spatial rival audio; reuse sounds already in the project if they work. Quantities below are targets, not requirements.

| Key | Format | Suggested variants | Sourced / generated | Notes |
|---|---|---:|---|---|
| skate_cruise | Seamless loop | 2 | [ ] | |
| brake | Seamless loop | 2 | [ ] | |
| quick_boost | One-shot | 3 | [ ] | |
| lateral_thrust | One-shot | 4 | [ ] | |
| boost_end | One-shot | 2 | [ ] | |
| racer_contact_light | One-shot | 4–6 | [ ] | Review punch/clang first. |
| racer_contact_heavy | One-shot | 4–6 | [ ] | Review hard_punch/huge_impact first. |
| scrape | One-shot | 3–4 | [ ] | |
| wall_grind | Seamless loop | 2 | [ ] | |
| jump | One-shot | 2–3 | [ ] | |
| land | One-shot | 3–4 | [ ] | |
| land_hard | One-shot | 3–4 | [ ] | |
| jet_start | One-shot | 2 | [ ] | |
| energy_low | Electronic cue | 1 | [ ] | |
| energy_empty | Electronic cue | 1 | [ ] | |
| action_denied | Mechanical cue | 2 | [ ] | |
| countdown | Electronic cue | 1 | [ ] | |
| go | Electronic cue | 1 | [ ] | |
| lap | Electronic cue | 1 | [ ] | |
| best_lap | Electronic cue | 1 | [ ] | |
| race_finish | Electronic cue | 1 | [ ] | |

## Frame identity

- **Light (13):** high-revving tightly wound turbine; crisp thrust, lightweight metallic contact, quick servos.
- **Medium (07):** balanced twin-engine resonance, smooth thrust transitions and moderate mechanical undertone.
- **Heavy (44):** deeper irregular combustion, violent pressure releases, strong chassis resonance and suspension impact.

Start with differences in pitch, filtering and mixing of shared assets. Only expand into fully distinct recordings when the shared implementation cannot express the desired personality.

## Implementation follow-up

- [ ] Separate sustained boost ignition from lateral thrust (both currently request quick_boost).
- [ ] Fix melee impact event mismatch: racer code requests hard_punch, while board node is heavy.
- [ ] Fill direct race/movement event keys currently relying on fallbacks, including scrape (fallback hit also absent).
- [ ] Add feedback for physical racer contact, with deduplicated contact events and severity/mass scaling.
- [ ] Distinguish skating friction from drift and braking, and support material differences where useful.
- [ ] Add nearby positional rival sounds; cap concurrent voices and profile with large packs. Existing loop implementation is player-driven and keyed by sound name, so multiple rival loops need explicit per-emitter or pooled handling. Do not spawn unlimited loops for 16 racers.
- [ ] Audit legacy combat sound board notes and candidates; preserve reusable assets rather than deleting them blindly.
- [ ] Audition all proposed reused recordings; verify variants, loop seams, relative levels, and repeat gating.
- [ ] Mix with music and a full racing pack; preserve directional cues, comfortable sustained levels, and clear resource failure feedback.
- [ ] Save the tested sound board and mixer settings in version-controlled project files.

## Source reference

Initial inventory based on the `feature/piloting-lab` README, `sounds/sound_board.tscn`, `scripts/audio/sfx.gd`, `scripts/audio/sound_board.gd`, `scripts/audio/sound_files.gd`, `scripts/racer/racer_mech.gd`, `scripts/race/race.gd` and `docs/MACHINE_FX.md`. Update statuses after actual sound audition and in-race testing.
