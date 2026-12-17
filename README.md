# Mech Survivor (demo)

A 3D action roguelike prototype in Godot 4.7. You pilot a scavenged mech through a desolate sector, pick up randomly generated weapons and parts, fight hostile drones, and reach the checkpoint beacon. Your loadout carries into the next sector.

**What this demo tests:** whether mech movement feels good, and whether the "scavenge random parts, adapt, survive" loop is fun.

![Jump boost](docs/jump_boost.jpg)

## Run it

Open the folder in Godot 4.7 and press F5. `scenes/main.tscn` is the main scene.

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | WASD | Left stick |
| Look | Mouse | Right stick |
| Jump (tap) / jump boost (hold) | Space | A |
| Ground boost (hold) | Shift | LB or L3 |
| Fire R-arm (rifle) | Left mouse | RT |
| Fire L-arm (blade lunge) | Right mouse | LT |
| Reload | R | RB |
| Equip salvage to R-arm / install part | E | X |
| Equip salvage to L-arm | Q | Y |
| Tuning panel | F1 | Back |
| Restart sector (keeps loadout, re-rolls loot) | F5 | |
| Restart with stock loadout | F6 | |
| Free the mouse | Esc | |

Input actions are registered in `scripts/game.gd` only if they don't already exist, so anything you bind in Project Settings > Input Map wins.

## Movement model

- **Walk** at 9 m/s. The body always turns to face the camera, Armored Core style. The legs turn toward the direction you're moving.
- **Ground boost** (hold Shift) kicks you forward, then holds 26 m/s. While boosting, your heading turns toward the stick at a limited rate (170°/s), so you carve and drift. A sharp reversal brakes instead of turning. Letting go skids you back down to walk speed. A switch in the tuning panel makes boost a toggle instead of a hold.
- **Jump**: a tap is a short hop (about 2 m). Keep holding and the thrusters fire after 0.16 s and climb to about 22 m. Each flight has 1.6 s of thrust, which refills when you land and let go. If you've already released jump in the air, pressing it again fires the thrusters immediately, so you can feather your height.
- **Air boost**: hold Shift in the air for horizontal thrust.
- **Energy (EN)** pays for boosting, thrusting and blade lunges. Run it dry and you overheat: boosting is locked until EN refills to 40%.
- **Hard landing**: falling faster than 30 m/s staggers you for 0.3 s.

## Tuning

Every movement and camera number lives in `data/mech_tuning.tres` (script `scripts/mech/mech_tuning.gd`). You can change them:
- in the Inspector, or
- **live in-game with F1**: sliders for everything. **Save to .tres** writes the file, which works when you run from the editor. **Copy** puts the values on the clipboard. **Defaults** resets to the script's defaults.

Parts multiply some of these values. The HUD shows speed in km/h, altitude, EN and a LIFT bar for the thruster time left.

## The loop: salvage

![Salvage panel](docs/salvage_panel.jpg)

- Each sector spawns **2 random items** at 2 of 7 salvage spots: one weapon and one part. Some spots are easy, some aren't (top of the 32 m tower, the bridge, the trench floor). Drones drop salvage 40% of the time.
- **Weapons**: rifle, machine gun, shotgun, grenade launcher, pulse blade. Each one rolls a quality tier (Scrap, Salvaged, Refit, Prototype), ±15% on its stats, and sometimes a quirk (Overcharged, Jury-Rigged, Hair Trigger and others). Any weapon fits either arm. E puts it on the right arm, Q on the left. Two guns, two blades, or a launcher on your left hand all work.
- **Parts**: Booster, Generator and Frame. Each roll is an archetype with an upside and a downside. A Sprint booster is faster but drains more EN. A Lift booster climbs higher but has a slower ground boost. Higher quality means bigger upsides and smaller downsides.
- **Weight**: weapons and parts weigh something. Going over the frame's load capacity cuts your speed.
- What you swap out is dropped on the ground, so you can change your mind.
- The panel compares the new item with what it would replace (green is better, red is worse).

All of the rolls live in `scripts/items/loot.gd` and are easy to extend.

## Combat

![Lock-on](docs/lock_on.jpg)

- **Soft lock**: an enemy within 5° of the crosshair gets a diamond, and your shots lead it.
- **Rifle**: hold to fire, 30 rounds, auto-reloads.
- **Pulse blade**: homes and lunges up to 16 m at a target in front of you, then slashes. The hit has a short hitstop. Each lunge costs 14 EN.
- **Practice drone**: hovers, circles at about 26 m, and **telegraphs** each burst (its eye flares). It shoots slow rounds that lead you only halfway, so boosting sideways dodges them. It respawns 7 seconds after dying. Its stats are exported on `scripts/combat/practice_drone.gd`, including an `aggressive` switch.

## The level

`scenes/level_01.tscn` is a CSG graybox with a 2 m grid (major lines every 10 m), so you can read distances and speed. North is -Z.

- **South**: the start area, a warehouse, and Building A with a long ramp up to its roof.
- **The trench** (10 m deep) runs across the whole map. You can cross it on a **high bridge** (roof to roof at 14 m), a **broken low bridge** with an 8 m gap (a boosted hop clears it), or a 3 m **girder**. Ramps lead out at both ends.
- **Middle**: Building B, hollow building C (tunnels and a hole in the roof), and Tower D (32 m) with ledges at 12 m and 22 m. A single thrust won't reach the top, so you climb it in stages.
- **North**: an elevated overpass at 10 m with a ramp at one end and a broken drop at the other, plus ruins and the mesa with the green beacon.

The level was generated by `tools/build_level.gd`, but it's a normal scene, so edit it in the editor. **Re-running the builder overwrites it.** Markers in the groups `player_spawn`, `enemy_spawn`, `loot_spawn` and `checkpoint` drive the spawning in `scripts/main.gd`. Add markers to add spots.

## Code map

```
scripts/game.gd              autoload: input, layers, messages, flash/shake/hitstop helpers
scripts/main.gd              sector: spawns, timer, checkpoint, restart
scripts/mech/player_mech.gd  movement, energy, weapons, damage, salvage
scripts/mech/mech_model.gd   box-built humanoid + procedural animation
scripts/mech/camera_rig.gd   over-the-shoulder camera: lag, boost FOV, shake
scripts/mech/mech_tuning.gd  all tuning values (resource)
scripts/items/               WeaponData, PartData, Loot (random generation)
scripts/combat/              Projectile, PracticeDrone
scripts/world/               Pickup, Checkpoint
scripts/ui/                  HUD (immediate-mode draw), F1 tuning panel
tests/probe.gd               headless bot that measures movement/combat
tests/shots.gd               renders reference screenshots
tools/build_level.gd         generates the graybox level
```

## Headless test

```
godot --headless --fixed-fps 60 --path . -- --probe
```

A bot walks, boosts, carves, jumps, thrusts, climbs the ramp, crosses the bridge, drops off the tower, shoots and slashes a drone, takes fire, equips salvage and reaches the checkpoint. Then it prints the measurements, for example "boost 26 m/s, 95% in 0.08 s; full jump boost apex 22.4 m". Use it to check that a tuning change does what you meant.

## Not in the demo yet

Quick boost (dodge dash), hard lock-on, ammo scarcity, multiple sectors with different layouts, audio, art.
