# Archived prototype reference — before AI refinement

**Archive:** historical prototype setup; current rules, menu and tuning workflow live in the README.

# Racer (working title): P1, the skating mech

Forked from Tempo on December 20. Tempo was two games at once: blistering speed on the
edge of control, and borrowed mech-combat systems that made you stop to fight. This branch
starts from an empty project and **ports only what it needs**. Design doc:
`claude/racer-design-doc.md` in the project. Tempo lives on, untouched, on the `tempo` branch.

**Current prototype:** four courses, two frames, solo ghost time trials and a five-mech race pack. No weapons or deliberate attacks yet. The question it answers: *does a grounded mech with limited jets
feel fast and white-knuckle, and can the course steer you without invisible walls?*

## Controls (PlayStation layout; keyboard in brackets)

| | |
|---|---|
| **R2** [W] | throttle (analog) |
| **Left stick** [A/D] | steer |
| **L2** [S / Shift] | brake. Braking into a turn stays a brake (trail-braking). |
| **steer hard, then press L2** | **DRIFT**: the body swings faster than you travel. Release restores normal grip; no speed or velocity-direction reward. |
| **✕** [Space] | tap: hop. Hold in the air: **JUMP JETS**, from the booster tank. |
| **□** [Q/E] | **HOLD BOOST**: sustained forward thrust from the shared capacitor. The original pulse / sidestep is selectable in the menu. |
| **△ hold** [R] | back to the track at the last checkpoint |
| **D-pad ◀ ▶** [1/2] | switch frame (restarts) |
| **Start** [Enter] | restart |
| **Select** [Esc] | menu: course, race mode, boost/resource comparators, frame and camera tuning, sound mixer |

## The skating mech

Armored Core's ground boost, made into a racer.
- **Grip:** your velocity can only turn so fast (grip ÷ speed). Steer harder than that and you **slide**, which scrubs speed. Holding a line at speed is the skill.
- **The shared capacitor** feeds jets, sustained boost and impact protection. It refills slowly after clean driving, including in the air. Legacy tank and separate armor modes are available for comparison.
- **Walls:** brush one and you **SCRAPE** (a hit of lost speed, then a grind while you stay on it). Hit one square and you **CRASH**: lose momentum, but retain steering control. Charged armor absorbs part of the additional tangential loss.
- **Landings:** land hard and it costs speed (LIGHT: HARD LANDING; HEAVY: STOMP, barely slows). Cushion a big drop with the jets. Landing badly sideways costs momentum; forced spinout is only a laboratory comparator.

## The two frames (the user's archetypes)

| | LIGHT | HEAVY |
|---|---|---|
| look | slim, white and teal, antenna fins | broad, gunmetal and orange |
| to 250 km/h | **2.9 s** | 5.1 s |
| top speed | 338 km/h | 331 km/h |
| handling | turns in sharp but slides (low grip): twitchy | planted (slip under 1° at full lock) but slow to turn in, runs wide |
| tank | 2.4 s of jets: floats (75 m on a full tank) | 1.15 s: barely leaves the ground (11 m) |
| walls | a crash keeps 25% of your speed | shrugs off scrapes, keeps 40% |

Every number is live in **Esc → Frame tuning**, saved per frame. Use "Copy changes" to share your tuning report.

## The proving ground (test course, about 6 km)

A figure-eight trench, built in code from one spline (`scripts/course/course.gd`):
1. **Start straight** (low): flat out from a standing start.
2. **The sweeper:** a long, banked left.
3. **The slalom:** rock columns just off-centre, alternating. There's no straight line through. A tight 1 m weave holds at full speed (risky); a wide weave needs a lift.
4. **The climb** to **the tube:** the bridge is an enclosed tube over the start straight. On the start straight you pass under it.
5. **The chasm:** a kicker, then a 95 m gap. The LIGHT frame floats over flat out; the HEAVY needs its jets. Fall in and you're back at the last checkpoint, standing still.
6. **The hairpin:** brake or drift.
7. **The split:** a mesa in a wide section. Hit the narrow ramp, then jet (or hop off the lip) up onto the mesa for the clean, straight high line; miss and you hit its face. Or take either rocky channel round it. Dropping off the far end is a hard landing unless you cushion it.
8. A right-hand loop back to the line.

**Time trial:** 3-2-1 standing start, then endless laps. Every 250 m a checkpoint shows your split against your best lap (green ahead, red behind). Your best lap per frame is saved with its **ghost**, which races you from then on.

## What came over from Tempo

The `Game` helpers (slimmed), the sound system (board, mixer, `Sfx`, every sound file), the HAZE INK style director and its palettes, the mesh kit, the tuning store and panel, the Esc menu. Not ported: all combat, the enemies, arenas and lock-on.

**Sound slots added** (each borrows an existing sound until it has its own): `scrape`, `land`, `land_hard`, `jump`, `quick_boost`, `countdown`, `go`, `lap`, `best_lap`, `fall`.

## Tests

```
godot --headless --fixed-fps 60 --path . -- --test=res://tests/racer_probe.gd   # 21 checks
godot --headless --fixed-fps 60 --path . -- --test=res://tests/bot_laps.gd      # two bot laps per frame
godot --path . --resolution 1280x720 -- --test=res://tests/race_shots.gd        # screenshots
```

![The proving ground](proving_ground.jpg)

The probe drives each rule (acceleration, grip, trail-brake against drift, jets and the tank, quick boost, scrape against crash, the chasm per frame, the mesa with and without jets) and has an autopilot lap each frame. Historical pre-removal bot laps: light 1:15.9, heavy 1:20.9. Re-baseline after the drift change.


## Piloting laboratory (Phase 1)

Esc / Select → Piloting laboratory. Five fixed starting scenarios; in-game A/B controls for crash recovery, aerial alignment and camera framing. Menu pauses the lab vehicle, and changing a test option or frame tuning restarts the trial. Export before resetting. See [playtest follow-up](PHASE1_PLAYTEST_FOLLOWUP.md) for controls and testing instructions. New race records use separate files so original ghosts remain intact.


### Playtest follow-up

Esc / Select → **Technical circuit** loads a short 2.09 km cornering course (40 m radius 90° turn, 55 m radius 180° hairpin). **Original proving ground** restores the previous course, with separate personal bests and ghosts. **Camera tuning** offers live sliders, framing modes, save/reset/copy. Menus are fixed at the top left, scroll, and pause race and laboratory physics. See [playtest follow-up](PHASE1_PLAYTEST_FOLLOWUP.md) for testing details.

### Resource experiment
See [Resource economy experiment](RESOURCE_EXPERIMENT.md) for the three resource modes, tuning variables, telemetry, and playtest protocol.


### Racing expansion
Shared capacitor and sustained boost are the provisional defaults. **Esc / Select → Race: 4 rivals / 3 laps** starts a pack race on the selected course. **Race: Solo time trial** returns to ghost timing. Select **Speedway** (3.43 km, fast sweepers) or **Ridgeline** (3.34 km, mixed geometry and elevation) for new comparators. See [racing expansion report](RACING_EXPANSION.md).
