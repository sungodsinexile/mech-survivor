# FRAMECROSS — Playtest SFX inventory

Living asset and implementation tracker for the piloting lab. Update as sounds are sourced, generated, hooked up, mixed, and tested. The aim is to make physical movement and racecraft legible through sound: experimental jet aircraft, industrial machinery, and mechanical skating, not conventional car engines or generic sci-fi effects.

See the [Interloper recording checklist](INTERLOPER_AUDIO.md) for Dry Dock attack cues, file stems and mixing notes.

## How to use

- **High:** experienced in essentially every race, or essential to piloting feedback.
- **Medium:** situation-dependent, but useful feedback or immersion.
- **Low:** infrequent, optional polish, or a deferred feature.
- **Assets:** Stand-in (borrowed) = another sound's recording in disguise / Stand-in (synth) = made by code / Missing / Candidate (existing but not evaluated for this use) / Present (dedicated files exist) / N/A (mix/processing).
- **Wiring:** Missing / Shared or fallback / Partial / Wired / Deferred.
- **Playtest:** blank = not yet verified; record test results, mix changes, or remaining work.
- Initial statuses are a source-code/file inventory, **not** an audition or runtime verification. Keys are proposed unless marked as existing; a key can differ from the board node name.

Supported files: `<key>_01.wav`, `<key>_02.wav`, etc. (WAV, OGG, MP3). Open `sounds/sound_board.tscn` and run **Sync audio files** to populate variants; existing mixer settings are retained. New keys appear under New and need a gameplay trigger and appropriate mixer/positional/loop settings before use. One-shots should have variation and sensible repeat limits; continuous sounds should loop seamlessly. Avoid creating a new sound for every frame or every small state change.

## Stand-ins

Nearly every row below makes a sound now, but most are provisional. There are two kinds, both marked **stand-in** in the mixer:

- **Borrowed:** the board node plays another key's recordings, shaped by its Pitch Scale, Bus and the *Stand-in* group in the Inspector (Borrow, Cut, Release, Start Between, Also). Effects live on the buses: Skate, Grind, Midband, Rumble, Blast, Rivals, Impact, Cockpit.
- **Synth:** tones and noise from the recipes in `scripts/audio/sound_synth.gd`, saved in `sounds/provisional/`. Change a recipe, then press **Rebuild synth sounds** on the board.

**To replace one:** add `<key>_01.wav` and press **Sync audio files**. The recording wins, and a borrowed node drops its pitch, trimming and effect bus. Set its volume again, since that was matched to the stand-in.

Triggers are in `scripts/audio/race_audio.gd`, which watches the race and never changes it. Light, Medium and Heavy share recordings, pitched at 1.12, 1.0 and 0.84 (`VOICE`). Starting levels were matched by measurement, not by ear. Check with `tests/audio_probe.gd`.

Still silent: aero surfaces, near misses, attack confirmation, separate concrete and steel scrapes, industrial ambience and steam vents. The last two need placing in levels.

## Propulsion and movement

| SFX | Priority | File key (proposed unless existing) | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Engine cruise | High | engine_cruise | Continuous turbine whine with mechanical undertone; pitch and level respond to throttle and speed. | Present | Wired | |
| Engine acceleration | High | engine_accel | Rising turbine spool and increasing exhaust pressure. | Stand-in (borrowed) | Wired | engine_cruise at a higher pitch, only while speed is actually rising. |
| Engine deceleration | Medium | engine_decel | Turbine winds down, soft pressure release. | Stand-in (synth) | Wired | |
| Ground skating | High | skate_cruise | Continuous metallic glide, fine surface friction and chassis vibration; only on ground. | Stand-in (synth) | Wired | Cuts out in the air. Brightens with speed. |
| Wind rush | High | wind_rush | Broad aerodynamic rush growing strongly with speed. | Present | Wired | Board node: wind. |
| Forward boost ignition | High | quick_boost | Aggressive combustion cough and short jet blast, distinct from ordinary throttle. | Stand-in (borrowed) | Wired | small_explosion over the boost_start blast. Separate from lateral thrust now. |
| Forward boost sustained | High | engine_boost | Turbulent afterburner roar; deeper than cruise. | Present | Wired | Jets have their own loop now. |
| Forward boost cutoff | Medium | boost_end | Rapid combustion decay and descending pressure hiss. | Stand-in (synth) | Wired | Only after a burn of more than a third of a second. |
| Lateral thrust | High | lateral_thrust | Very short percussive directional gas blast, panned toward firing nozzle. | Stand-in (borrowed) | Wired | boost_start, short and high. Pans to the nozzle that fired. |
| Drift | High | drift | Metallic scraping and resonant grinding driven by slip and speed. | Present | Wired | The file fades to silence over its 2.4 s, so a long drift pulses. Needs a seamless take. |
| Grip loss | High | grip_loss | Increasing unstable contact chatter as grip limit is exceeded. | Stand-in (borrowed) | Wired | machine_gun_loop, slowed and filtered into chatter. |
| Grip recovery | Medium | grip_recover | Scrubbing recedes into a brief mechanical settling sound. | Stand-in (synth) | Wired | No free-speed reward cue. |
| Braking | High | brake | Strained actuators, rough skate friction and mechanical whine proportional to braking force. | Stand-in (borrowed) | Wired | cutter_grinding through a band-pass. |
| Hop | Medium | jump | Rapid suspension compression/release, pneumatic extension. | Stand-in (synth) | Wired | |
| Vertical jet ignition | Medium | jet_start | Distinct blast from downward-facing nozzles. | Stand-in (borrowed) | Wired | boost_start, pitched down. |
| Sustained vertical jets | Medium | jets | Broad jet roar with low-end rumble. | Stand-in (borrowed) | Wired | engine_boost, pitched down through a low-pass. |
| Leaving ground | Medium | — | Ground friction falls away, leaving engine and wind. | N/A | Wired | All skate loops stop in the air. |
| Clean landing | Medium | land | Metallic skate touchdown plus damped suspension. | Stand-in (borrowed) | Wired | punch, pitched down. |
| Hard landing | Medium | land_hard | Heavy chassis impact, plate rattle and forceful hydraulic compression. | Stand-in (borrowed) | Wired | hard_punch, pitched down, plus a loose plate. |
| Aero surfaces moving | Low | aero_servo | Small electric servos and locking mechanisms. | Missing | Missing | Only when visible movement warrants it. |
| Idle machinery | Medium | engine_idle | Quiet turbine rumble, fans and occasional vibration. | Stand-in (borrowed) | Wired | engine_cruise at less than half speed, low-passed. |

## Collisions and physical contact

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Light racer contact | High | racer_contact_light | Short metallic clack or dull armored knock. | Stand-in (borrowed) | Wired | Louder with closing speed. |
| Heavy racer contact | High | racer_contact_heavy | Deep collision, chassis resonance and loose plate rattle. | Stand-in (borrowed) | Wired | Closing faster than 9 m/s. One event per bump. |
| Lateral body check | High | body_check | Forceful armored impact combined with shunt burst. | Stand-in (borrowed) | Wired | huge_impact, trimmed. |
| Initial wall contact | High | wall_contact | Sharp metallic knock at first barrier contact. | Stand-in (borrowed) | Wired | clang_02, pitched down. Louder the squarer you hit. |
| Sustained wall scrape | High | wall_grind | Continuous harsh metal grinding driven by speed and pressure. | Stand-in (borrowed) | Wired | cutter_grinding through a high-pass and overdrive. |
| Scrape transient | High | scrape | Short abrasive contact burst, separate from ongoing grind. | Stand-in (borrowed) | Wired | A random slice of cutter_grinding. |
| Hard crash | High | crash | Low-end impact, metal crunch and short debris tail. | Present | Wired | |
| Obstacle collision | Medium | obstacle_hit | Material-dependent impact: steel, concrete, other geometry. | Candidate | Shared | Current crash sound can cover it initially. |
| Chassis damage | Medium | chassis_damage | Buckling armor, brackets snapping on sufficiently severe hits. | Stand-in (borrowed) | Wired | wall_fall, trimmed. One hit costing over 22% of armor. |
| Damaged machinery rattle | Low | damaged_rattle | Intermittent loose-metal vibration at low armor. | Stand-in (borrowed) | Wired | Below 45% armor, more often as it drops. |
| Falling off course | Low | fall | Descending mechanical whine or brief warning, engine cuts. | Stand-in (borrowed) | Wired | player_death, trimmed from 7 s to under 2. |
| Machine destroyed | High | frame_lost | Armor gone: a full-bodied breakup, yours or a rival's. | Stand-in (borrowed) | Wired | explosion_flames, trimmed. Not in the original list; destruction was silent. |
| Respawn | Low | respawn | Short system reinitialization or propulsion startup. | Stand-in (synth) | Wired | After destruction only. A fall keeps its own cue. |

## Resources and pilot feedback

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Low energy | High | energy_low | Subtle descending tone announcing limited advanced maneuvering options. | Stand-in (synth) | Wired | Same threshold as the HUD bar turning red. |
| Energy exhausted | High | energy_empty | Electrical sputter or failed ignition, distinct from normal boost cutoff. | Stand-in (synth) | Wired | |
| Insufficient energy for action | High | action_denied | Dry actuator click or brief failed turbine ignition. | Stand-in (synth) | Wired | Thrust, jets or an attack you can't pay for. |
| Energy recharge resumes | Medium | energy_recharge | Quiet ascending electrical hum or power restoration chirp. | Stand-in (synth) | Wired | Only after a pause, and only below 60%. |
| Energy fully restored | Low | energy_full | Restrained confirmation tone. | Stand-in (synth) | Wired | Only after dropping below half. |
| Lateral thrust cooldown complete | Medium | shunt_ready | Subtle valve reset or pressure restoration click. | Stand-in (synth) | Wired | Very quiet, but it fires after every burst. Judge by ear. |
| Low armor | Medium | armor_low | Distinct warning pulse, different from energy. | Stand-in (synth) | Wired | Same threshold as the HUD bar turning red. |
| Armor depleted | Medium | armor_empty | Lower-pitched warning and mechanical strain. | N/A | N/A | Zero armor now destroys the machine: see frame_lost. |
| Armor restoration | Low | armor_recharge | Quiet electromechanical recharge. | Stand-in (synth) | Wired | |
| Cockpit ambience | Medium | cockpit_atmos | Quiet electrical hum, cooling fans and subtle interference. | Present | Wired | Board node: cockpit. |

## Other racers and spatial awareness

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Nearby rival engine | High | engine_cruise | Spatial turbine noise growing as a rival approaches. | Stand-in (borrowed) | Wired | Board node: rival_engine. The nearest three, with Doppler. |
| Rival forward boost | High | quick_boost / engine_boost | Positional ignition and exhaust roar. | Stand-in (borrowed) | Wired | Board node: rival_boost. |
| Rival lateral thrust | High | lateral_thrust | Positional gas burst announcing a nearby line change. | Stand-in (borrowed) | Wired | Board node: rival_thrust. |
| Rival overtaking | High | flyby | Doppler-shifted engine/air displacement during a fast pass. | Stand-in (borrowed) | Wired | Board node: rival_pass. Within 16 m and 7 m/s faster or slower. |
| Rival drifting | Medium | drift | Spatial skating/grinding showing grip loss nearby. | Stand-in (borrowed) | Wired | Board node: rival_drift (cutter_grinding, since drift doesn't loop). |
| Rival crash | Medium | crash | Spatial impact audible from farther away than ordinary contact. | Stand-in (borrowed) | Wired | Board node: rival_crash. |
| Near miss with obstacle | Medium | flyby | Brief sharp aerodynamic rush during a genuinely close high-speed pass. | Candidate | Missing | |
| Distant racing pack | Low | pack_atmos | Faint collective turbine roar further down the course. | Stand-in (borrowed) | Wired | One low loop for everyone 110 to 450 m away. |

## Combat experiments

Combat is provisional. Use enough sound to judge impact and readability without investing in unvalidated mechanics.

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Attack available | Medium | confirm_target | Short cockpit chirp synchronized with target marker. | Stand-in (borrowed) | Wired | Board node: attack_ready. |
| Attack unavailable | Medium | attack_denied | Muted negative confirmation when attempted attack cannot start. | Stand-in (synth) | Wired | |
| Shove execution | Medium | shove_start | Rapid actuator movement, servo whine and heavy swinging arm. | Stand-in (borrowed) | Wired | |
| Shove impact | Medium | shove_hit | Dull armored thump emphasizing momentum transfer. | Stand-in (borrowed) | Wired | The hard_punch / heavy name mismatch is gone. |
| Blade deployment | Medium | blade_deploy | Sharp mechanical extension, latch and brief electric edge. | Stand-in (synth) | Wired | Plays with blade_swing. |
| Blade swing | Medium | blade_swing | Fast metallic/energized whoosh. | Stand-in (borrowed) | Wired | spin, sped up. |
| Blade impact | Medium | blade_hit | Sharp strike, brief grinding/sparking tail distinct from shove. | Stand-in (borrowed) | Wired | clang_02 plus a scrape. |
| Successful attack confirmation | Low | attack_confirm | Subtle cockpit confirmation if physical sound is insufficient. | Missing | Missing | |
| Attack miss | Low | blade_swing / shove_start | Natural swing/retraction without impact. | N/A | Wired | The swing with no impact after it. |
| Showcase attack | Low | — | Distinct layered machinery and thrust signature, unique to action. | Missing | Deferred | No showcase mechanic committed. |

## Race events and interface

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Countdown | High | countdown | Short authoritative retro-industrial electronic pulses. | Stand-in (synth) | Wired | Now sounds on 3 as well as 2 and 1. |
| Race start | High | go | High-energy start signal clear over engines. | Stand-in (synth) | Wired | |
| Checkpoint crossed | Medium | checkpoint | Very brief timing-system chirp. | Stand-in (synth) | Wired | Time trial only. In a pack it fired every second or two. |
| Lap completed | High | lap | Short timing confirmation distinct from checkpoint. | Stand-in (synth) | Wired | |
| Personal best lap | Medium | best_lap | Satisfying ascending electronic sequence. | Stand-in (synth) | Wired | |
| Final lap | Medium | final_lap | Distinct two-tone announcement. | Stand-in (synth) | Wired | 0.9 s after the lap chime. Pack races. |
| Race finished | High | race_finish | Clear completion signal distinct from normal lap. | Stand-in (synth) | Wired | Replaces the lap chime on the last lap. |
| Wrong way | Medium | wrong_way | Intermittent warning after sustained wrong-way travel. | Stand-in (synth) | Wired | After 0.8 s, then every 1.4 s. |
| Menu navigation | Low | ui_move | Soft electromechanical ticks. | Stand-in (synth) | Wired | |
| Menu selection | Low | ui_select | Firmer switch or electronic confirmation. | Stand-in (synth) | Wired | |
| Manual reset / restart | Low | race_reset | Brief system reset sound. | Stand-in (synth) | Wired | Restart. Holding reset uses the fall cue. |

## Environment

| SFX | Priority | File key | Sound direction | Assets | Wiring | Playtest / notes |
|---|---|---|---|---|---|---|
| Skating on concrete | Medium | skate_concrete | Rough granular friction and gritty vibration. | Stand-in (synth) | Wired | Full over concrete kit pieces, quieter on plain road. |
| Skating on steel | Medium | skate_steel | Bright metallic resonance, occasional spark-like crackle. | Stand-in (synth) | Wired | Steel kit pieces. |
| Scraping concrete | Medium | scrape_concrete | Coarse abrasion and stone debris. | Missing | Missing | |
| Scraping steel | Medium | scrape_steel | High-pitched resonant metallic grinding. | Missing | Missing | |
| Debris/gravel | Low | gravel | Small particles striking underside of chassis. | Stand-in (synth) | Wired | Plain road, more when sliding. |
| Passing structural supports | Low | structure_pass | Brief air displacement passing large structures. | Stand-in (borrowed) | Wired | Passing under something at speed. No current track has a roof on the racing line. |
| Tunnel acoustics | Medium | — | Enclosed reflections of turbines, thrusters and impacts. | N/A | Wired | Reverb on Flight and Combat when there is a roof and walls. Same caveat. |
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

- [x] Separate sustained boost ignition from lateral thrust (both currently request quick_boost).
- [x] Fix melee impact event mismatch: racer code requests hard_punch, while board node is heavy.
- [x] Fill direct race/movement event keys currently relying on fallbacks, including scrape (fallback hit also absent).
- [x] Add feedback for physical racer contact, with deduplicated contact events and severity/mass scaling.
- [x] Distinguish skating friction from drift and braking, and support material differences where useful.
- [x] Add nearby positional rival sounds; cap concurrent voices and profile with large packs. Existing loop implementation is player-driven and keyed by sound name, so multiple rival loops need explicit per-emitter or pooled handling. Do not spawn unlimited loops for 16 racers.
- [ ] Audit legacy combat sound board notes and candidates; preserve reusable assets rather than deleting them blindly.
- [ ] Audition all proposed reused recordings; verify variants, loop seams, relative levels, and repeat gating.
- [ ] Re-export `drift` as a seamless loop, and trim boost_start_02 to _05 (the next blast begins at the very end; the board cuts it off for now).
- [ ] Mix with music and a full racing pack; preserve directional cues, comfortable sustained levels, and clear resource failure feedback.
- [ ] Save the tested sound board and mixer settings in version-controlled project files.

## Source reference

Initial inventory based on the `feature/piloting-lab` README, `sounds/sound_board.tscn`, `scripts/audio/sfx.gd`, `scripts/audio/sound_board.gd`, `scripts/audio/sound_files.gd`, `scripts/racer/racer_mech.gd`, `scripts/race/race.gd` and `docs/MACHINE_FX.md`. Update statuses after actual sound audition and in-race testing.
