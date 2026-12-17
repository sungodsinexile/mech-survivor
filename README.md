# Tempo (prototype 2, branch `tempo`)

A fast, flying melee mech tearing down a canyon. **Forward is the default, speed is damage, and tempo is your combo.** You fly in at full speed, mash the face buttons to beat enemies up, take the speed boost from each kill into the next fight, and finish the run.

The earlier "Mech Survivor" demo is on `main`.

![Canyon](docs/canyon.jpg)

## Run it

Open the folder in Godot 4.7 and press F5. A run is one pass down a 4 km canyon. Restart any time with Start or F5. To practice movement alone, turn enemies off with **D-pad down**, **F2**, or the F1 panel's Enemies button. The setting stays until you switch it back.

## Controls (built for a controller)

| Action | PlayStation | Xbox | Keyboard / mouse |
|---|---|---|---|
| Fly. Push a little to cruise, past halfway to **boost** (no boost button). Let go to coast down. | L-stick | L-stick | WASD (always boost) |
| Camera (swings behind your flight path if you leave it alone) | R-stick | R-stick | Mouse |
| Climb / descend | R1 / L1 | RB / LB | Space / Ctrl or C |
| **Tap**: dodge-roll (i-frames) · **hold + stick**: drift · **hold, stick centered**: brake | L2 | LT | Shift |
| Machine gun | R2 | RT | Left mouse |
| Strike (punch, the mash button) | ✕ | A | Right mouse or J |
| Slash | □ | X | Q or U |
| Slam | △ | Y | R or I |
| Kick | ○ | B | E or K |
| Overdrive (when its meter is full) | L3 | LS | F |
| Lock-on | R3 | RS | Tab or middle mouse |
| Tuning panel / enemies on-off / restart | Select / D-pad down / Start | View / D-pad down / Menu | F1 / F2 / F5 |

The HUD draws the face-button glyphs with the name of what each one does right now.

## Movement

- **Cruise and boost:** cruise is 30 m/s and boost 80 m/s; tempo adds up to 60%, for a top speed of about 460 km/h. The faster you go, the slower you turn.
- **Drift / inertial flip:** hold L2 with the stick pushed. Your body swings toward the stick at 480°/s, but your momentum follows at only 45°/s, so you slide. When you release, you fire out along your new heading with extra speed (up to +28 m/s for a 1 s drift). Pull the stick back to flip around while sliding.
- **Brake:** hold L2 with the stick centered. It stops you hard, and it's the only way to stop quickly, so stopping is a choice.
- **Crash:** hitting a wall straight on above 55 m/s is a crash. You keep 45% of your speed and lose a little tempo, with no damage. Glancing off a wall just slides you along it, and that counts as skimming.
- **Kill boost:** every kill adds speed in proportion to the enemy's HP (a wasp +5 m/s, a brute +31 m/s), on top of the speed you came into the fight with. If you're locked on, the lock jumps to the next enemy and your heading swings 40% toward it.

![Drift](docs/drift.jpg)

## Fighting

Press any attack and you dash at the target, at your own speed plus a little, and hit it. **Damage is impact speed:** a hit from a standstill does about 28, and one at 340 km/h does about 140. Mashing keeps you on the enemy, and every follow-up hit uses the momentum you brought in (decaying 12% per hit), so a fast entry makes the whole combo hit hard.

Your **tempo rank upgrades every button**: tier 1 at D and C, tier 2 at B and A, tier 3 at S.

| | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| ✕ | Punch: keeps them in front of you | Heavy punch, or **Vanish** if something is launched: blink ahead of it and spike it | Triple rush: 3 hits, the last launches |
| □ | Slash: cleaves an arc in front | Spin slash: 360°, 9 m | Air slash: also hits everything in a cone 60 m ahead |
| △ | Slam: spikes them downward | Meteor: plus a 10 m shockwave | Crater: plus a 16 m shockwave |
| ○ | Kick: launches them along your flight path (wall splats) | Flip kick: launches them straight up | Tornado: 3 hits, then a launch |

- **Machine gun (R2):** wears enemies down but **can't kill**. At 12% HP the enemy is **BROKEN** (sparking, ringed on the HUD), and the next melee hit always launches it for 1.5× damage. Bullets also suppress enemy fire. Use it to soften targets on the way in, not to camp.
- **Overdrive (L3):** the meter fills from melee damage, kills and splats. When it's full, you blink through every enemy within 140 m, up to 10, hitting each for 3× damage, then finish with a shockwave.
- **Brutes** have 55 armor, so hits weaker than that clang off. Come in fast, or gun them to BROKEN first.

![Mash](docs/mash.jpg)

## The canyon

A generated 4 km canyon with walls 130 m tall that you can't fly over. The route is linear but meanders, with branches that always re-merge:
- **Canyon sections** have overhangs jutting from the walls at every height, rock pillars, floating boulders and gold arches. A clear racing line runs the whole length, so it can always be flown at full speed if you find it.
- **Two open nodes** (about 240 m wide) hold enemy clusters: 8 wasps and 2 brutes each. This is where the first ace duel should go.
- **The branch:** a mesa splits the canyon into two channels, which re-merge.
- Small groups of wasps sit along the canyon to hit on the way through.

The top bar shows your progress, the timer and your best time. You respawn at your furthest progress point. `tools/build_canyon.gd` regenerates the canyon from a fixed seed; re-running it overwrites `scenes/canyon.tscn`.

## Tuning

Every number is in `data/flight_tuning.tres`. The F1 / Select panel has live sliders grouped as flight, dodge/drift/brake, crash, kill boost, melee, tiers, machine gun, Overdrive, tempo and camera. **Save to .tres** keeps your changes.

## Tests

```
godot --headless --fixed-fps 60 --path . -- --probe                 # 26 checks
godot --headless --fixed-fps 60 --path . -- --probe --no-enemies    # enemies-off switch
godot --headless --fixed-fps 60 --path . -- --test=res://tests/chaos.gd
godot --path . --fixed-fps 60 --resolution 1280x720 -- --shots     # reference frames
```

The probe drives the controls like a player:
- **Movement:** cruise from a light stick, boost from a full stick, coasting, braking, dodge, drift, climbing, crashes.
- **Combat:** standing vs boosted damage, mash momentum, every tier 1 to 3 move, gun to BROKEN to BREAK, kill boosts and retargeting, Overdrive.
- **The full canyon,** flown by an autopilot along the racing line. Last run: 36 s, no crashes, top speed 461 km/h.

The chaos test flies the canyon with enemies on, mashing random attacks.

## Code map

```
scripts/flight/flight_mech.gd    movement (stick-speed boost, L2 dodge/drift/brake), gun, lock-on, tempo, kill boost
scripts/flight/flight_combat.gd  face-button moves, tiers, mash momentum, vanish, Overdrive
scripts/flight/flight_model.gd   box mech: lean, barrel roll, punches, slashes, kicks, flips, spins
scripts/flight/flight_camera.gd  free / locked / auto-follow camera, speed FOV, shake
scripts/flight/flight_tuning.gd  every number
scripts/enemies/                 Enemy base (hits, launches, splats, gun chip, BROKEN, leash), Wasp, Brute
scripts/ui/flight_hud.gd         PS glyph move panel, tempo + style feed, Overdrive, progress, speed lines
scripts/main.gd                  run: spawns, progress, finish, respawn, enemies toggle
tools/build_canyon.gd            generates the canyon
```
