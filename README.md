# Tempo (prototype 6, branch `tempo`)

A fast, flying melee mech. **Forward is the default, speed is damage, and tempo is your combo.**

**Prototype 6** is about *why* you pick each attack, and when to back off:
- **One job per button.** ✕ single target, □ crowds, △ breaker, ○ spacing. Tempo tiers make each job bigger instead of swapping moves.
- **Tap = free, HOLD = heavy, which costs EN.** EN refills slowly near enemies and fast once you're clear of them. Spending it all means peeling off, venting while you build speed, and coming back in with a fast hit.
- **Real attack animations:** wind-up, snap, hold, recover. Blade trails on slashes, and holding a button plays the heavy's wind-up with a charge glow.
- **VESPER brings escort drones** to bounce off for speed, EN and tempo.
- **Killing a turret ricochets you** toward the nearest enemy (or off the wall) instead of leaving you stuck.

![Attacks](docs/attacks.jpg)

The prototype 3 arena is still reachable with **D-pad up** (F3). The earlier "Mech Survivor" demo is on `main`.

## Run it

Open the folder in Godot 4.7 and press F5. Restart any time with Start or F5. To practice movement alone, turn enemies off with **D-pad down**, **F2**, or the F1 panel's Enemies button: no enemies spawn and every gate stays open. The setting stays until you switch it back.

## The ace: VESPER

Arena 3 has a sixth wave: a rival in your own frame, in black and crimson, with a boss bar at the top of the screen. If you go down to it you get a **REMATCH** at the ace, not arena 3 from wave 1.

![Vesper](docs/ace.jpg)

- **Escorts:** 3 expendable drones (4 in phase 2) keep spawning while it lives: one-hit kills that give you speed, EN and tempo mid-duel. They blow up when VESPER falls.
- **Guard.** In neutral it rolls with your hits: 20% damage, and it can't be launched. **Guard** (the gold bar under its HP) breaks from:
  - perfect-dodging its attacks
  - punishing it while it's spent
  - clashing with it
  - **△**: a slam cracks guard 3× harder, METEOR takes 35 at once

  Chip hits barely dent it, and guard refills if you back off.
- **STAGGERED** (guard broken): about 2.5 s where it can be launched and splatted, worth up to 17% of its HP. Then it recovers. Witch time can't stretch the stagger.
- **Rush:** it winds up (glowing, "!"), locks its aim 0.2 s before going, then dashes at 130 m/s, followed by one more dash (two in phase 2). Dodge each one. After the string it hangs **SPENT** just past you, and hits **PUNISH**.
- **Gun:** circles you firing telegraphed 5-shot bursts.
- **Clash:** hit it during a wind-up and you both bounce off in a big flash. You take no damage, and it loses 30 guard.
- **Evade:** it sidesteps a slow melee dash (under 70 m/s) with "EVADED — come in faster". Come in boosting.
- **Repel:** mash it in neutral and after 3 hits it braces (hits glance off) and bursts you away. Get out or dodge through it.
- **Phase 2** (half HP, "LIMIT BREAK"): faster, 3-dash strings, and a **vanish strike** that blinks in behind you.
- Witch time only slows it to 60% (other enemies drop to 25%). It has 6,000 HP, and no single hit takes more than 5%.

**Bot fights** (prototype 6; the dodger now uses heavies: METEOR on guards, BLADE WAVE on crowds, VANISH from range):
- **Ace only:** 36–45 s, 5–6 staggers, about 10 hits taken.
- **The whole level:** 141 s, no deaths, grade S, 87 kills, 13 ricochets.

The masher (taps only, never dodges) cleared arenas 1–2, then went down 11 times in arena 3.

## Your tuning: save, and send it back

- **F1 / Select** opens the panel. Any value you've changed from the repo's baseline is marked `*` and counted.
- **Save** writes only your changes to `tuning_changes.cfg` in Godot's user folder. The status line shows the full path, and **Open folder** opens that folder. The file loads automatically every time the game starts, and a "Your saved tuning: N changes loaded" message confirms it. Because it lives outside the project folder, git pulls and the Godot editor can't overwrite it.
- **Copy changes** puts a short report on your clipboard (also saved as `tuning_report.txt`), like:
  ```
  TEMPO TUNING — 2 changes vs baseline
  cruise_speed: 30 -> 32
  drift_turn_rate: 480 -> 517.5
  ```
  Paste it to Claude, who folds it into `data/flight_tuning.tres` (the baseline everyone starts from).
- **Undo unsaved** goes back to your last save. **Baseline** shows the repo values; press Save afterwards to make that stick.

The old **Save to .tres** wrote into `data/flight_tuning.tres` inside the project. A running Godot editor, or a git pull, could overwrite that file. And if the write failed, it fell back to a file the game never loaded again.

![Mech hover](docs/mech.jpg)

## Prototype 4: the level

- **One level: canyon → arena → canyon → arena → canyon → arena → finish.** Each arena locks when you're 30 m inside it. A glowing orange barrier closes the canyon behind and ahead of you, and they only open (**GATE OPEN**, +15 tempo) once every wave is clear.

  | Arena | Waves |
  |---|---|
  | 1 | 5 swarm · 4 swarm + 1 lancer · 3 swarm + 2 turrets |
  | 2 | 4 swarm + 1 shield · 2 lancers + 2 turrets · 4 swarm + 2 shields · 3 swarm + 2 lancers + 1 shield |
  | 3 | 5 swarm + 2 turrets · 3 lancers · 3 swarm + 2 shields + 3 turrets · 4 swarm + 2 lancers + 2 shields · 6 swarm + 3 lancers + 2 shields + 2 turrets |

- **Going down in an arena** puts you back at its entrance, and that arena starts over from wave 1. Going down in the canyon respawns you at your furthest progress. The finish grade (D–SSS) scores time (par 4 min), damage and average tempo, with a penalty if you went down at all.
- **Turret (magenta):** bolted to a canyon wall, with 200 HP. Its laser tracks you, holds still for 0.2 s, then fires a 4-shot burst at 150 m/s, 170 m range. It **can't aim more than 35° below level or more than 80° off its wall's facing**. So stay low under it, or hug the wall it's on, and come up into it. Hits don't knock it loose. Several also sit along the canyon itself, so the flight between arenas has teeth.
- **Soft lock only picks enemies on screen.** It never swings you 180° onto something behind you anymore. Something behind you shows as an edge arrow: turn to face it, or use the R3 hard lock.
- **Teleports respect walls.** Vanish and Overdrive no longer blink you through walls or arena barriers. Overdrive skips targets you can't see. If you ever end up outside a locked arena, you're put back inside.

| Enemy | Color | What it does | How to beat it |
|---|---|---|---|
| **Swarm** | yellow | Circles you and fires slow 3-shot bursts after its eye flares | Fodder for tempo; dodge the bursts for witch time |
| **Lancer** | red | Winds up (glows, draws a red charge line), locks aim 0.25 s before charging, then charges straight through at 105 m/s | Dodge as it comes; afterwards it drifts, spent, and hits do 1.5× (**PUNISH**) |
| **Shield** | cyan | A frontal shield tracking you at 70°/s that blocks hits and bullets. Bashes when you're close in front, pulses if you hug it | Drift around it and hit it from the side or behind |
| **Turret** | magenta | Wall-mounted. Laser-tracks you, then fires a burst | Get under it or along its wall, out of its cone, and come up into it |

![Turret blind spot](docs/turret.jpg)

**Bot difficulty gauge** over the full level (`--bot=masher` / `--bot=dodger`, several runs each):
- **Masher** (chases and mashes, never dodges): finishes on most runs, grade **C–D**, going down 2–5 times (mostly in arena 3). On one run it was still stuck in arena 3 after 10 minutes, 12 deaths in.
- **Dodger** (same, but dodges any wind-up): **SS** on most runs, sometimes S. 0 deaths, 0–8 hits, 10–21 perfect dodges, about 2 minutes.

So the level asks for dodging from arena 2 on, and arena 3 is the wall for anyone who just mashes.

## Controls (built for a controller)

| Action | PlayStation | Xbox | Keyboard / mouse |
|---|---|---|---|
| Fly. Push a little to cruise, past halfway to **boost** (no boost button). Let go to coast down. | L-stick | L-stick | WASD (always boost) |
| Camera (swings behind your flight path if you leave it alone) | R-stick | R-stick | Mouse |
| Climb / descend | R1 / L1 | RB / LB | Space / Ctrl or C |
| **Tap**: dodge-roll (i-frames) · **hold + stick**: drift · **hold, stick centered**: brake | L2 | LT | Shift |
| Machine gun | R2 | RT | Left mouse |
| Strike: single target (tap punch · hold VANISH) | ✕ | A | Right mouse or J |
| Slash: crowds (tap slash · hold BLADE WAVE) | □ | X | Q or U |
| Slam: breaker (tap slam · hold METEOR) | △ | Y | R or I |
| Kick: spacing (tap kick + kick off · hold TORNADO) | ○ | B | E or K |
| Overdrive (when its meter is full) | L3 | LS | F |
| Hard lock-on (attacks soft-lock without it) | R3 | RS | Tab or middle mouse |
| Tuning panel / enemies on-off / restart | Select / D-pad down / Start | View / D-pad down / Menu | F1 / F2 / F5 |
| Switch level ↔ arena test | D-pad up | D-pad up | F3 |

The HUD draws the face-button glyphs with each button's tap and hold move. A hold you can't afford is dimmed.

## Movement

- **Cruise and boost:** cruise is 30 m/s and boost 80 m/s; tempo adds up to 60%, for a top speed of about 460 km/h. The faster you go, the slower you turn.
- **Drift / inertial flip:** hold L2 with the stick pushed. Your body swings toward the stick at 480°/s, but your momentum follows at only 45°/s, so you slide. When you release, you fire out along your new heading with extra speed (up to +28 m/s for a 1 s drift). Pull the stick back to flip around while sliding.
- **Brake:** hold L2 with the stick centered. It stops you hard, and it's the only way to stop quickly, so stopping is a choice.
- **Crash:** hitting a wall straight on above 55 m/s is a crash. You keep 45% of your speed and lose a little tempo, with no damage. Glancing off a wall just slides you along it, and that counts as skimming.
- **Kill boost:** every kill adds speed in proportion to the enemy's HP (a wasp +5 m/s, a brute +31 m/s), on top of the speed you came into the fight with. If you're locked on, the lock jumps to the next enemy and your heading swings 40% toward it.

![Drift](docs/drift.jpg)

## Fighting

Press any attack and you dash at the target, at your own speed plus a little, and hit it. **Damage is impact speed:** a hit from a standstill does about 28, and one at 340 km/h does about 140. Mashing keeps you on the enemy, and every follow-up hit uses the momentum you brought in (decaying 12% per hit), so a fast entry makes the whole combo hit hard.

**Each button has one job. Tap it for the free version; hold it (0.22 s) for the heavy, which costs EN.**

| | Job | Tap (free) | Hold (EN) |
|---|---|---|---|
| ✕ | single target | **Punch**: never launches, keeps them in front of you; the mash button. Tier 3: 3-hit flurry. | **VANISH** (35): blink onto your target from up to 90 m (or onto a launched enemy) and spike it. How you get back in after peeling off. |
| □ | crowds | **Slash**: an arc that hits everything in front. Tier 2: 360° spin, tier 3: wider. | **BLADE WAVE** (35): a crescent that cuts everything in a 70 m cone. |
| △ | breaker | **Slam**: spikes them down, **goes through armor**, cracks an ace's guard 3× harder than other hits. Tier 2+: shockwave. | **METEOR** (40): a big crash with a 14 m shockwave. **Shatters shields** from the front and takes a big bite out of an ace's guard. |
| ○ | spacing | **Kick**: boots them along your flight path (into walls: **SPLAT**; into other enemies: **BOWLED**), and you **KICK OFF** back and up at speed. Your way out. | **TORNADO** (35): three spinning kicks, a big upward launch, then kick off. |

**EN (energy)**, the bar above AP. The ticks mark one heavy's cost.
- It refills 5/s with an enemy within 40 m, and **30/s once you're clear** ("VENTING"), plus up to 10/s more the faster you fly.
- Kills give back 12, perfect dodges 20.
- A hold you can't afford does the free tap instead, and the bar flashes ("back off to vent").
- So the loop is: dive in fast, spend your heavies, kick off or peel away, vent while you build speed, then come back in with a fast hit (or VANISH).

Your **tempo rank** (tier 1 at D and C, tier 2 at B and A, tier 3 at S) makes every job bigger: more damage, bigger arcs and shockwaves, harder launches.

- **The HUD tells you whose job a target is:** "BLOCKS FRONT (hold △)", "ARMOR (△)", "CROWD (□)", "△ cracks guard".
- **Killing something that leaves you slow** (a turret on a wall, a kill from a standstill) **ricochets** you toward the nearest enemy you can see, or off the wall.
- **Machine gun (R2):** wears enemies down but **can't kill**. At 12% HP the enemy is **BROKEN** (sparking, ringed on the HUD), and the next melee hit always launches it for 1.5× damage. Bullets also suppress enemy fire.
- **Overdrive (L3):** the meter fills from melee damage, kills and splats. When it's full, you blink through every enemy within 140 m, up to 10, hitting each for 3× damage, then finish with a shockwave.
- **Brutes** (not in this level) have 55 armor: fast hits or △ go through, slow ✕ hits CLANG.

![Mash](docs/mash.jpg)

## The level

A generated 4 km canyon with walls 130 m tall. The route is linear but meanders, with branches that always re-merge:
- **Canyon sections** have overhangs jutting from the walls at every height, rock pillars, floating boulders, gold arches, swarm groups and wall turrets. A clear racing line runs the whole length.
- **Three arenas** (about 240 m wide, 300 m long) at 0.8, 2.35 and 3.35 km. Each has 14 spawn points and 6 turret mounts on its walls.
- **The branch:** between arenas 1 and 2, a mesa splits the canyon into two channels, which re-merge.

The top bar shows progress and time. Below it are the arena and wave status. `tools/build_canyon.gd` regenerates the canyon from a fixed seed, including all arena, barrier and mount markers. Re-running it overwrites `scenes/canyon.tscn`. Barriers and waves are built at run time by `scripts/main.gd`.

## Tuning

The baseline numbers are in `data/flight_tuning.tres`. The F1 / Select panel has live sliders grouped as flight, dodge/drift/brake, crash, kill boost, melee, tiers, machine gun, Overdrive, tempo and camera. **Save** keeps your changes on top of the baseline (see "Your tuning" above). Tests always run on the baseline.

## Tests

```
godot --headless --fixed-fps 60 --path . -- --test=res://tests/ace_probe.gd               # ace: 18 checks
BOT_ACE=1 godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd --bot=dodger   # bot vs the ace
godot --headless --fixed-fps 60 --path . -- --test=res://tests/ace_dps.gd                 # damage per second by ace state
godot --headless --path . -- --test=res://tests/tuning_test.gd                            # tuning save/load round trip
godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/model_shots.gd  # mech + ace renders
godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd              # level: 15 checks
godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd --bot=masher # bots play the whole level
godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd --bot=dodger
godot --headless --fixed-fps 60 --path . -- --probe                                         # movement/combat (every tap + hold)/canyon: 31 checks
godot --headless --fixed-fps 60 --path . -- --probe --no-enemies
godot --headless --fixed-fps 60 --path . res://scenes/arena_main.tscn -- --test=res://tests/arena_probe.gd   # arena test: 17 checks
godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/level_shots.gd  # level frames
```

The level probe checks:
- soft lock ignoring an enemy behind you (attacking doesn't spin you around), and taking one on screen
- the turret: covering open air, being blind beneath itself and along its wall, shooting you in the open, not hurting you when you're tucked under it, not being knocked loose
- an arena locking as you enter, wave 1 spawning, the exit barrier holding you in, clearing every wave opening the gate, and going down restarting the arena from its entrance


The arena probe checks:
- soft lock: on the camera target, swinging behind you when you pull the stick back, and following stick left/right
- getting hit: losing speed, and the invulnerability window afterwards
- perfect dodge into witch time, and witch time slowing enemy shots
- lancer: its charge landing on you, dodging it, and punishing it
- shield: blocking from the front, landing from behind, and its bash/pulse
- the straight-line drift giving no speed
- waves spawning and the final grade

The probe drives the controls like a player:
- **Movement:** cruise from a light stick, boost from a full stick, coasting, braking, dodge, drift, climbing, crashes.
- **Combat:** standing vs boosted damage, mash momentum, every tier 1 to 3 move, gun to BROKEN to BREAK, kill boosts and retargeting, Overdrive.
- **The full canyon,** flown by an autopilot along the racing line. Last run: 36 s, no crashes, top speed 461 km/h.

The chaos test flies the canyon with enemies on, mashing random attacks.

## Code map

```
scripts/flight/flight_mech.gd    movement (stick-speed boost, L2 dodge/drift/brake), gun, lock-on, tempo, kill boost
scripts/flight/flight_combat.gd  one job per button: taps (free) + holds (EN), tiers, mash momentum, kick off, Overdrive
scripts/flight/flight_model.gd   faceted jet-mech (lofted hulls, palette for the ace), keyframed attack clips, charge pose
scripts/flight/contrail.gd       wingtip ribbons
scripts/flight/tuning_store.gd   your saved tuning changes (user://), the report, and the baseline
scripts/flight/flight_camera.gd  free / locked / auto-follow camera, speed FOV, shake
scripts/flight/flight_tuning.gd  every number
scripts/enemies/                 Enemy base (hits, launches, splats, gun chip, BROKEN, leash, witch-time slowdown,
                                 threat), Wasp (swarm), Lancer, ShieldBearer, Turret, Ace (VESPER), Brute
scripts/arena.gd                 standalone arena test: waves, results, grading
scripts/ui/flight_hud.gd         PS glyph move panel, tempo + style feed, Overdrive, progress, speed lines
scripts/main.gd                  the level: arenas (lock, barriers, waves, gate), spawns, progress, respawn, finish + grade
tools/build_canyon.gd            generates the canyon + arena/barrier/turret markers
tools/build_arena.gd             generates the arena
```
