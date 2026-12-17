# Tempo (prototype 1, branch `tempo`)

A fast, flying melee mech in a vertical city. **Speed is damage, and tempo is your combo.** This prototype tests one thing: is flying fast and hitting things fun on its own? Rival ace duels and taking their limbs come next, once this feels right.

The earlier "Mech Survivor" demo is on `main`.

![Street boost](docs/street_boost.jpg)

## Run it

Open the folder in Godot 4.7 and press F5. Enemies keep respawning, so it's an endless sandbox.

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Fly (relative to the camera, or to your target when locked) | WASD | Left stick |
| Up / down | Space / Ctrl or C | A / LT |
| Boost (hold) | Shift | LB |
| Dodge-roll (i-frames) | F or Alt | B |
| Strike (homing dash + punch) | Left mouse | X or RT |
| Vanish (blink to a launched enemy and spike it) | Right mouse | Y |
| Lock-on (toggle) | Tab or middle mouse | R3 |
| Look | Mouse | Right stick |
| Tuning panel / restart / free mouse | F1 / F5 / Esc | Back |

## How it works

**Flight.** Cruise is 20 m/s and boost is 48 m/s; tempo raises both by up to 50%. You carry momentum: the faster you go, the slower you turn, a hard reversal brakes, and extra speed bleeds off slowly. Hitting a wall head-on above 42 m/s is a **CRASH**: you lose speed, tempo and a little armor. Glancing along a wall is fine, and it's **SKIMMING**.

**Speed is damage.** A strike dashes at your current speed plus a little extra. Damage comes from your closing speed: `8 + 2.2 × (closing − 15)`, times your tempo multiplier. A strike from a standstill does about 15; a boosted one does about 100; at rank S with full speed, about 350.
- **Rush:** strikes within 0.7 s chain, and the third launches the enemy. Any strike faster than 42 m/s launches it on its own.
- **Splats:** a launched enemy that hits a wall or the ground takes impact damage and gives you a **WALL SPLAT** or **GROUND SPLAT**.
- **Vanish** (rank B or higher, costs 25 tempo): blink ahead of a launched enemy and spike it back the way it came, or into the ground if it's high up. Its own speed becomes the damage.
- **Brutes** have 55 armor. Any hit weaker than that is a **CLANG** and bounces you off, so you have to come in fast.

**Tempo (D, C, B, A, S).** Tempo builds from:
- going fast
- hits, kills and splats
- **close calls** (a shot passing within 4 m)
- **perfect dodges** (rolling through a shot)
- **skimming** surfaces at speed
- **threading the needle** (a surface on both sides at once)

Getting hit, crashing or slowing down drains it. Higher tempo means more damage (up to ×2.5) and more speed (up to +50%), and vanish unlocks at rank B.

![Strike](docs/strike.jpg)

**The city.** An 8×8 grid of blocks with 14 m streets and 7 m alleys between towers (18 to 130 m tall). A plaza in the middle holds a 170 m spire with a tunnel through it at 40 to 50 m. Gold marks skybridges and arch gates, which are things to fly under and through. `tools/build_city.gd` generates the city from a fixed seed; re-running it overwrites `scenes/city.tscn`.

**Enemies.**
- **Wasps** circle at range and flare before firing slow 3-shot bursts, which give you close calls. One fast hit kills them.
- **Brutes** are armored, fire a slow plasma orb after a long telegraph, and only break at speed.

The arena keeps 10 wasps and 2 brutes alive.

## Tuning

Every number is in `data/flight_tuning.tres`, and F1 opens live sliders for all of them: flight, dodge, crash, melee, vanish, tempo gains and costs, and camera. **Save to .tres** keeps your changes.

## Headless test

```
godot --headless --fixed-fps 60 --path . -- --probe
```

A bot checks 17 things: cruise and boost speed, carving at speed, dodge i-frames, speed-scaled damage (standing 15 vs boosting 103), wasp kills, the 3-hit launch, vanish, wall splat, brute clang vs break, close call, perfect dodge, skimming, tempo decay, crash, lock-on, and the locked camera.

`-- --shots` renders reference frames to `user://shots`.

## Code map

```
scripts/flight/flight_mech.gd    flight, dodge, crash, lock-on, melee, vanish, tempo
scripts/flight/flight_model.gd   box mech: superhero lean, barrel roll, punches, trail
scripts/flight/flight_camera.gd  free + locked camera, speed FOV, shake
scripts/flight/flight_tuning.gd  every number
scripts/enemies/                 Enemy base (hits, launches, splats), Wasp, Brute
scripts/combat/projectile.gd     shots, close-call detection
scripts/ui/flight_hud.gd         tempo rank + style feed, speed lines, lock-on, numbers
scripts/main.gd                  spawns and keeps the swarm topped up
tools/build_city.gd              generates the city
```
