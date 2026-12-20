# Tempo (prototype 7, branch `tempo`)

A fast, flying melee mech. **Forward is the default, speed is damage, and tempo is your combo.**

**Prototype 7 is simpler:** one attack button.
- **✕ is the only attack, and the move comes from how you arrive.** Dive onto an enemy and you SLAM it; rise into it and it's an UPPERCUT; come in fast and level for a RAM; slow and close, you PUNCH (the mash). Out of a drift you SPIN, right after a perfect dodge you COUNTER, and at an enemy you launched you VANISH. The HUD shows which one you'll get.
- **Cut:** the four face buttons, hold-for-heavy, energy (EN) and tempo tiers. Tempo is still your combo and damage multiplier.
- **Kept:** the machine gun and Overdrive. The gun now wears down the ace's **FOCUS**, its nerve.
- **L2 dodge is a quick boost:** a sharp dash about 20 m the way you're pushing, like Armored Core's quick boost.

![Moves](docs/moves.jpg)

The prototype 3 arena is still reachable with **D-pad up** (F3). The earlier "Mech Survivor" demo is on `main`.

## The look (locked December 18)

**HAZE INK, selective, smooth.** The PS2 haze (vertex lighting, fog, bloom) with vivid palettes, smoothly filtered grain (no pixel or dither filter), and outlines only on what matters for gameplay: your mech in the palette's ink, enemies in their own colors. It's the default. The palette is Dusk desert, and all three palettes are meant for different levels or lighting. The other styles stay in the switcher for reference; neon night is kept for training or "inside the machine" levels.

![The look](docs/look.jpg)

## LOOK TEST: HARD-SURFACE MECH (December 20)

Testing whether the models can stop looking "dorky" without hand-modelling everything. The new player model is the canonical insectoid mech from the concept turnaround (black, gold, iridescent wings, twin rifles), built in code with hard-surface techniques instead of single primitives. **It's the default now; Esc → "Mech look" swaps live between CLASSIC and HARD-SURFACE** so you can compare in the same flight.

- **Two layers:** a dark inner frame (wasp waist, joints, pistons) with chamfered armour plates over it, and gaps where the frame shows.
- **Chamfers carry the wear:** every plate is bevelled, and the bevel faces are flagged in vertex color, so the shader shows bare metal on the edges.
- **One shader, no UVs or textures** (`shaders/hard_surface.gdshader`): panel seams, per-panel tint, edge wear, scratches, grime in the frame, roughness variation, rim light, hazard chevrons.
- **Detail clusters:** flank ribs, back vents, pistons, claws, against big quiet plates.
- **Scale cues:** stencilled markings (07, TMP-07).
- **Wings:** 4 blades per side with an iridescent thin-film shader and veins (`shaders/iridescent_wing.gdshader`).
- **Same rig as before** (`HardSurfaceModel extends FlightModel`), so every attack clip and flight pose plays on it. It skips the StyleDirector and draws its own selective ink in the palette colour.

Known trade-offs for this test: it keeps the concept's cyan glow instead of the palette glow, and it uses per-pixel PBR lighting rather than the haze's vertex lighting, which is part of what's being tested.

```
godot --path . --resolution 1280x720 res://scenes/duel_main.tscn -- --test=res://tests/look_shots.gd   # classic vs hard-surface shots
```

![Classic (left) vs hard-surface (right)](docs/look_test.jpg)

## NEW MOBS (December 20)

New challenges to learn, for later levels; one-hit fodder is already solved. Try them in **Esc → Mob lab** (the duel crater, empty), then **Esc → Spawn enemy ▸** adds any type ahead of you. The spawn list works in every level.

| Mob | Its rule | The answer it teaches |
|---|---|---|
| **GYRE** (user's idea) | A small drone in a flat spinning ring shield. The ring blocks anything coming level, the gun included. It tries to stay level with you, but its altitude lags. Its **ring pulse** is a flat shock ring that sweeps outward in its own plane. | Come at it **from above or below**: climb or dive fast to get the angle, then strike. Its glowing poles are the hint. Dodge the pulse by being off its plane. |
| **LANCER**, redesigned (user's idea) | Now a big white-and-red humanoid (1.5× the grunt frame) with a lance on its arm, and **twice the HP** (360). Same jousting AI: it couches the lance on wind-up and flies lance-first on the charge. | Dodge the charge, punish the recovery. |
| **GRAPPLER** (user's idea) | A stocky orange grunt with big claws. It hunts you down, spreads its arms (the warning sound) and **lunges**. If it connects, it **grabs** you: crush damage every half second, then a big throw. | Dodge the lunge (perfect dodge, it sails past spent; PUNISH). Grabbed? **Mash ✕** to BREAK FREE, which leaves it stunned and wide open. Hitting its wind-up interrupts it. |
| **BOMBARD** (user's idea) | The swarm drone's big sibling: a slow, heavy box with flank missile racks. **900 HP**; hits barely move it, so you stay on it. It locks on (racks open, warning sound), then fires a salvo of 4 homing missiles. | Gun it to BROKEN, then the heavy. Handle the missiles (below). |
| **SILO** (user's idea) | A missile turret, on a wall or the ground. Locks on from far away and lobs 3 homing missiles. **It can't fire inside 45 m.** | The opposite of the laser turret: **close the distance and get in its face.** |
| **SPOTTER** (Claude's own) | A skittish recon drone that hangs back and **paints** you with a green beam. While you're PAINTED, missiles turn much harder and launchers fire twice as often. Hold the paint long enough and it calls a **STRIKE**: a marker where you're headed, then an explosion. Dash at it and it **blinks away**. | **The gun.** Gunfire spoils its paint and wears it to BROKEN, and a broken spotter can't blink. Or break line of sight. Priority: kill the spotter and the missiles stop hunting. |

**Missiles** (shared by the Bombard and the Silo) have four answers, all things you already do:
1. **Outrun** them: they top out just under your boost speed and turn wide.
2. **Quick-boost** as one closes (inside 24 m): it loses you (MISSILE SHAKEN, a perfect dodge).
3. **Shoot them down:** the gun aims at an incoming missile in front of you by itself (MISSILE DOWN).
4. **Break line of sight:** they hit the rock.

The HUD marks incoming missiles (a red diamond, or an edge arrow, plus a MISSILE ×N count) and shows PAINTED. The grab shows a mash prompt and a struggle bar.

The lancer and grappler share **MobFrame** (`scripts/enemies/mob_frame.gd`), a boxy humanoid in the spirit of the first prototype's mech, with poses (fly, couch, charge, reach, clutch, throw, slump).

**New sound slots** (each falls back to an existing sound for now): `missile_launch`, `missile_boom`, `missile_down`, `grapple`, `break_free`, `ring_pulse`, `strike`, `blink`, `paint`.

```
godot --headless --fixed-fps 60 --path . res://scenes/duel_main.tscn -- --test=res://tests/mob_probe.gd   # 21 checks
```

![The new mobs: you, gyre, grappler, lancer, spotter, bombard, silo](docs/mobs.jpg)

## THE FOX × WASP ACE (December 20)

**The first designed ace** (the user's references: a black/silver fox, mud-dauber and tarantula hawk wasps, a big-rifle Gundam). It replaces the old ace everywhere, and it's 1.5× in the duel.

- **Fox:** a pointed snout with a silver muzzle, tall ears with silver tips, amber eye slits, a silver chest ruff and cheeks, three-claw hands, a long brush tail with a silver tip.
- **Wasp:** a thread-thin waist, long thin limbs with orange joint bands, two pairs of broad orange wings, a stinger on the end of the tail.
- **Gundam:** an oversized twin-barrel rifle along the left forearm, with gold radiator fins and a pink beam line. Its shots are pink now.
- **The tell:** winding up a lunge or burst, its **tail curls up over its back like a wasp lining up its sting**, its **ears flatten**, and its eyes flare.

`scripts/flight/fox_ace_model.gd` builds on the player's rig, so every attack clip plays on it.

**Warning sound:** plays flat from your own cockpit (not from where the enemy is), and only for wind-ups worth telegraphing: the ace's lunge and burst, lancer charges, shield bashes, brute orbs and turrets. It no longer plays for mob bullets. It's per enemy, `tell_sound`.

**Witch time** comes only from dodging a **powerful** attack: `witch_min_damage`, 80 by default. That covers the ace's lunge (120) and burst, lancer charges (150), shield bashes, brute orbs (90) and the Cutter's big attacks. Dodging ordinary bullets (30–55) still gives a PERFECT DODGE and its tempo, but no slow-mo. Cooldown is 4 s (was 1). Both are in the tuning panel.

![The fox × wasp ace](docs/fox_ace.jpg)

## THE DUEL: a 1v1 arena (December 19)

**Esc → Ace duel** (or Next level after the Cutter) drops you straight into a 1v1, with no canyon run first. The level is a crater about a kilometre across:
- a ring of cliffs
- a central spire
- five buttes, two towers, two domes and floating rock to fight round and over
- soft edges and a soft ceiling: you're turned back, never stopped

**The ace is 1.5× your size,** model and hit size together. **There are no other enemies** (the user: isolate the variables). Beat it for **ACE DOWN**; go down for **SHOT DOWN**. Either way, **Start** runs it again in seconds. It's the current ace for now; the silver-fox ace replaces it next.

**From the combat v2 playtest:** the clear winner was **hold ✕ for the heavy**. It knocks the target back and gives you the opening to come in again.
- **R1/L1 + ✕ (launcher/spike) are off.** They fought the climb and descend buttons. They're behind `bumper_moves` in the tuning panel's EXPERIMENTS; diving and rising still make spikes and launchers.
- **Camera follow** (the camera swinging behind your flight path) is a checkbox, `camera_follow`, and **off by default**.
- **Hook and grab stay for now,** pending more testing.

```
godot --headless --fixed-fps 60 --path . res://scenes/duel_main.tscn -- --test=res://tests/duel_probe.gd   # 6 checks
```

![The duel arena](docs/duel.jpg)

## COMBAT v2: you choose the move (December 19)

The user asked for more depth in melee ("one attack button with no control feels shallow"), inspired by fighting games: directional attacks, combos, specials. The last multi-button try (prototype 6) failed because nothing in the game asked you to choose. This time the enemies ask. Shields block a jab but not a hook, armor stops a jab but not a heavy, and the next ace will read your habits.

| Input | Move | What it's for |
|---|---|---|
| ✕ | **JAB** | Fast, keeps you on the target. Three in a row is the **RUSH** string (a flurry finisher). |
| stick sideways + ✕ | **HOOK** | Swings round to that flank and strikes from the side, so **shields can't block it**. Knocks the target across. **JAB JAB HOOK = TWIST** (it launches). |
| ~~R1 + ✕~~ (off: `bumper_moves`) | **LAUNCHER** | Knocks the target upward. ✕ again blinks after it, and right after a launcher that chase is a **CATCH**: it hangs there for you. |
| ~~L1 + ✕~~ (off: `bumper_moves`) | **SPIKE** | Drives the target down. A fast one is a **METEOR**. **LAUNCHER, CATCH, SPIKE = DRIVE** (a bigger spike with a shockwave). |
| hold ✕, release | **HEAVY** | Charges up to 0.9 s, then breaks **armor and shields**. Slow to recover, so it's punishable. |
| △ | **GRAB** | Spends 12 tempo. Dash in, catch it, swing it, **throw it where you push the stick** (or at the nearest other enemy). Shields don't stop it. On a weak point or turret it's a **RIP**; on the ace it's a big hit to its focus. |
| L2 dodge | — | **Cancels any attack's recovery.** |

How you arrive still counts: a perfect dodge gives a COUNTER, attacking out of a drift a SPIN, a fast level approach a RAM, a dive or a rise a spike or launcher. A tap attacks when you let go (so a hold can become a heavy). The HUD shows the move you'll get, the combo route so far, and the heavy's charge. **Overdrive is L3 only** now, since △ is the grab.

**New sound slots** (they fall back to existing sounds until you add files): `heavy_charge`, `grab`, `throw`. They're also rows in the sound sheet. The burst and blast now play your `flare_dump` and `flare_blast` files, as mapped in the sheet.

```
godot --headless --fixed-fps 60 --path . -- --test=res://tests/combat_probe.gd   # 10 checks: every move, string, cancel and the grab
```

## THE CUTTER: mostly complete for now (December 19)

From the user's last sessions: "so playable", won and lost a few times each, so the difficulty is about right. Final changes:
- **Starting speed:** boost speed is now **58 m/s (about 210 km/h)**, down from 80, matching where the user kept tuning it (200–220).
- **The last run is thinner:** a third of the wall turrets, half the mob markers, and at most 3 mobs awake at once (was 6).
- **The hitch at the second breakthrough:** the gauntlet woke about 15 enemies in one frame (50 ms headless). Now it wakes one per frame, and the worst frame is 19 ms. `tests/hitch_probe.gd` guards it.
- **The user's new sounds are hooked up and filed out of "New":**
  - Flight: boost kick (crossing into boost), drift (loop), drift boost, flyby (close calls).
  - Combat: spin, overdrive.
  - Player: player death.
  - Boss: flare dump (each valve vent) and flare blast (the BURST).

## Playtest fixes: targeting, the "it's open now" tell, collisions (December 19)

From the user's and partner's playtest:
- **Targeting:**
  - Soft lock never picks a shut weak point, and now **prefers an open weak point over the mobs around it**. The mobs were stealing the lock.
  - It **won't pick one hidden behind solid geometry**. A weak point's own mount doesn't count as hiding it.
  - A **hard lock lets go** of a weak point the moment it shuts, moving to an open one if you're looking at one.
  - A combo never carries on into a part that just shut.
- **Fewer mobs around the boss:** at most 6 gauntlet mobs at a time (was 12), and none wake within 320 m of the Cutter. Turrets are unchanged.
- **The vulnerable window is louder and longer:** the mouth stays open **8 s** (was 5). When it opens:
  - a beat of slow-mo, a flash and a shake;
  - the eye lights the canyon;
  - a pink **beacon** stands over the head, visible from anywhere;
  - a big HUD banner, "THE EYE IS EXPOSED — HIT IT", with the time left draining;
  - the eye is ringed on screen, or an arrow at the screen edge points to it.

  At the chomp warning, all of it turns red: "GET OUT — IT'S BITING". While the banner is up, the message feed shrinks to one line, and messages no longer sit on top of the boss bar.
- **Collisions:**
  - Touching the hull is now judged by your speed **relative to the boss**. It used to count your world speed (60+ m/s) as the impact, so a gentle touch counted as a crash and could fling you. Now you slide along it at its speed.
  - The arms no longer have solid collision. A box swung at 100 m/s was launching people; the slam still hits you through its own hit check.
  - The spinning teeth shove you off (18 m/s) instead of throwing you 40 m/s forward.
- **The snake glitch:** the sideways wiggle jumped from ±28 m to ±70 m at the basin edge, so the spine teleported sideways entering the second basin. It now eases across the edge (the probe checks the spine has no jumps).

![The open tell](docs/vuln.jpg)

## THE CUTTER, step 3 of 4: the encounters (December 19)

The drilling timers are gone. **While it drills, it's guarded, and it breaks through when its defenders are down** (it always drills at least 8 s). The boss bar shows how many defenders are left and which wave you're on.
- **Wall 1:** three turrets on the basin walls, and one wave (5 wasps and a lancer).
- **Wall 2:** four turrets, and two waves: 4 wasps and 2 shields, then 2 lancers, a brute and 3 wasps.
- Its own drones stop while it drills, since the waves are its guard.

**The last run is the gauntlet.** After the second wall, turrets line the trench walls and mobs (wasps, lancers, shields) sit on the line all the way to the storehouse. They wake as you come within about 650 m, never all at once and never more than 12 mobs at a time, so the stretch fills in ahead of you while you chase.

**A placeholder briefing card** shows for 9 s at the start: the situation, what to do while it drills, the weak points and mouth, and that the big attacks tell you first. The text is mine for now; the real briefing and any dialogue are yours.

**Bots, full level:**
- **The dodger beat it in 190 s:** 0 deaths, 12 hits taken, five mouth openings. It cleared the first wall's wave and the second wall's two waves, and finished it in the gauntlet.
- **The masher didn't:** five deaths, and it reached the storehouse with the eye at 15%.

That's the spread I'd want: a skilled run wins with a little margin, sloppy play loses close.

```
godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd   # 30 checks
```

## THE CUTTER, step 2 of 4, second half: the mouth and the big attacks (December 19)

**The real mouth.** The cutter disc is now six **jaws**, each a spoke with its slice of the face and rim. When the mouth opens they peel back like a squid's arms and the eye rides out of the hub on its stalk. **1.3 s before it shuts** the jaws shudder, the body floods red, rings pulse at the mouth and it says "IT'S CLOSING". Then it **SNAPS**: anyone still in its mouth is **CHOMPED** for 330 AP. Hit the eye, and get out on the warning.

**Three big attacks share one token,** so there's only ever one at a time. They start every 7.5–10 s, or more often on the shoulder cycle, never during the mouth or while it drills. Each opens with the same warning sound and its own long, readable tell, then does about a third of your AP:
- **SLAM** (as before): an arm rears up, tracks you and whips over its back. The shoulder is open afterwards. On the shoulder cycle the token favours slams, since you need them.
- **BURST** (new): the flare stacks build for 1.8 s, with growing flames and red rings climbing the columns where the fire will be. Then they **erupt**: columns of fire 17 m wide and 75 m tall above every live valve for 1.1 s. Get off its back, or dodge through it.
- **BLAST** (new, from the second phase on, while the siphon lives): the siphon swings round and **paints you with a red line**. The line **locks 0.45 s before** it fires a thick jet 280 m along it. Step off the line.

The deck flak goes quiet during a big attack, so the tell reads cleanly.

**The arms are about 50% heavier:** thicker girders, rams and wheel.

**Bot check:** with reactions to every tell, the dodger takes 0 slams but still eats some chomps and blasts. The masher gets the eye down to 15% over five mouth cycles and dies three times. Neither wins, but both get close. Your hands decide.

![The mouth and the big attacks](docs/attacks.jpg)

## The menu: Esc / Select (December 19)

There are no F-keys any more: Godot's editor owns them while the game runs inside it, and F8 stopped the game. **Esc** on the keyboard, or **Select** on the controller, opens a menu with every dev tool as a button: Resume, Flight tuning, Sound mixer, Enemies on/off, Restart, Next level, Next style, Next palette, Next ink, Quit. Esc closes whatever is open. The controller's D-pad shortcuts still work.

## Sound and the mixer (December 19)

**Every sound is a node on the sound board, `sounds/sound_board.tscn`.** The node's name is what the game asks for (`Sfx.play("punch")`), and the node holds its whole mix:
- **Volume Db**, the main thing you'll touch.
- **Bus**, which group fader it goes through: Flight, Combat, Player, Enemies, Boss or Music.
- **Max Polyphony**, how many copies can overlap.
- Pitch jitter, the anti-spam gap, positional (3D) or flat, range, loop, and notes on when it plays.

The stream is an AudioStreamRandomizer holding every variant (no repeats).

**Two ways to mix, one set of files:**
1. **In game: Esc → Sound mixer** (Select on the controller). It shows faders for every bus and every sound, with ▶ to preview. The game keeps running, so you hear the mix in context: changes to engines and loops are heard immediately. **Save mix** writes straight into `sounds/sound_board.tscn` and `default_bus_layout.tres`. Revert goes back to the last save.
2. **In the editor:** open `sounds/sound_board.tscn` and select a sound. Tick **Playing** in the Inspector to preview it, and drag **Volume Db**. The bottom **Audio** panel holds the bus faders (it's `default_bus_layout.tres`).

If you save from the game while the board is open in the editor, the editor will offer to reload it: say yes.

**Adding sounds (scalable):**
1. Drop files named `<key>_NN.wav` (ogg, mp3) into `sounds/`.
2. Let the editor import them.
3. Press **Sync audio files**, on the SoundBoard root in the Inspector or in the F8 mixer.

New variants join their sound. A new key appears as a node under **New**, ready for me to hook up when you tell me what it's for. Your volumes are never touched by a sync.

**New attacks, their own sounds:** `chomp`, `burst` and `blast` are on the board (Boss) with no files yet. Until you add `chomp_NN`, `flare_burst_NN` or `siphon_blast_NN` files, they play the slam impact (`Sfx.FALLBACK`). `tools/add_board_sounds.gd` adds board entries without touching your mix.

**Formats:** `tools/convert_audio.sh` fixes what Godot can't import: aiff, flac, m4a, wma and opus, plus wavs that aren't plain PCM or use ffmpeg's "extensible" header (that's why `cockpit_atmos_01.wav` was silent). Originals go to `sounds/_originals/`, which Godot ignores.

**The starting mix** was set from measured loudness: each file was pulled toward a target level for its role (engines and wind as quiet beds, impacts and warnings forward), and the Flight bus starts at −4 dB. The engines dropped about 20 dB from where they were. From here it's your ears.

```
godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/sfx_probe.gd   # 15 checks
godot --headless --path . -s res://tools/build_sound_board.gd -- --force   # rebuilds the board from scratch (overwrites your mix!)
```

![The mixer](docs/mixer.jpg)

## THE CUTTER, step 2 of 4: the boss rework, first half (December 19)

**Weak points only light up when you can hurt them.** A shut valve (venting, or anything while it drills) goes dark steel with a thin ink line, and its lock brackets turn grey. Soft lock skips shut weak points; hard lock still takes them, so you can read *why* it's shut. When one opens, it flashes. Rays through its own hull no longer hide its weak points, and a dash to one on the far side climbs over the hull instead of ploughing into it. (This was the "I can't hit the valves" bug: soft lock was picking shut parts.)

**It takes damage properly now.** No single hit takes more than a share of a weak point: a valve takes about 5 clean hits, a shoulder 3, the eye about 16. Each mouth opening lets you take at most 30% of the eye, and before the last run the eye **seals at 45%**. The fight always reaches the storehouse run, and how much eye you've taken by then is your margin.

**Weak-point sets.** Cycles alternate: **four valves**, then **the two shoulders**. A shoulder only opens after a slam (below), so on the shoulder cycle you have to bait it.

**THE SLAM** is the first big telegraphed attack. The arms now have an **elbow** (shoulder, upper arm, elbow, forearm, bucket wheel). One arm at a time:
- It **rears up and tracks you for 1.9 s.** The whole body floods red, the pattern races, and red rings close on where the wheel will land.
- It **commits 0.45 s before** and whips over the top across its back. It hits anything in the arm's path for **330 AP**, about a third of your bar. A dodge as it comes over is a PERFECT.
- Then it **lies there grinding for 4 s with its shoulder OPEN.**

**It speeds up** by 6 m/s every time it closes its mouth, resetting each phase. It also **snakes**, side to side (about ±28 m in the trench, ±70 m in the basins) and up and down (up to 36 m, 60 m in the basins). It runs straight through the tunnel, the bores and the storehouse approach. The segments follow the real 3D curve, and **bellows sleeves** close the gaps between them. Hull ends are capped, and the head's shield meets the next segment, which fixes the daylight through the model.

**Bots:** neither beats it now. The dodger, which reacts to the wheel coming at it, never gets slammed but struggles with the shoulders. The masher eats slams. Both reach the last run, so the old "dead before wall 2" is gone. Your hands are the real test of whether it's now too hard.

**Still to do in step 2:** the real mouth (the disc parting, a chomp), the other big attacks (flare burst, siphon blast, tentacle lunge) on the same one-at-a-time token, and thicker arms.

```
godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd   # 18 checks
godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/cutter_main.tscn -- --test=res://tests/slam_shots.gd
```

![Step 2](docs/slam.jpg)

## THE CUTTER, the full level: step 1 of 4, the trench (December 19)

This is the user's outline. **Briefing:** the anti-Steward forces have overridden a mining machine's safety measures and sent it at Storehouse 4. **If it reaches the storehouse, you lose.** The player starts on the pro-Steward side.

`scenes/cutter_main.tscn` now runs in **trench.tscn**, a 9.9 km level about 130 m wide with 200 m walls:
1. **A bored tunnel approach,** lit, about 460 m long.
2. **The first basin.** The Cutter is **drilling into a rock wall**, and its weak points are shut while it drills. (Step 1 uses a 22 s timer; step 3 replaces it with waves and turrets.) It **breaks through:** the plug in the wall goes, leaving a bore.
3. **A 4 km chase** to the second wall. It drills there too (30 s), then breaks through.
4. **The last run, 4.5 km** to the storehouse doors. Turret mounts and mob markers line this stretch for step 3. A **STOREHOUSE %** bar under the boss bar shows how close it is to winning.

**The cycle** (a first version of step 2): on the chase, destroy all four valves, and it **stops and opens its mouth** for 5 s. Get in front and hit the eye. Then it closes, fresh valves rise, and it runs on. The eye's damage carries across cycles.

**Under the hood:**
- The canyon's shape is now a **profile** in `CanyonPath` ("canyon" or "trench"), shared by the builder, the dresser, the Cutter and the missions.
- `tools/build_canyon.gd -- --profile=trench` bakes the trench. Rebuilding the demo canyon gives identical geometry.
- The dresser adds the tunnel ceiling, the drill walls (with the bore lining and the plug as its own node) and the storehouse facade. It builds long levels coarser: about 2.5 s to build.

```
godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd   # 11 checks
godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/cutter_main.tscn -- --test=res://tests/trench_shots.gd
```
**Bots:** the dodger stops it in 39 s (one mouth opening); the masher takes 96 s (three openings). Neither comes near the storehouse, so it's too easy for now. Threat and damage are steps 2 and 4.

![The trench](docs/trench.jpg)

## THE CUTTER: the first spectacle (December 19)

**D-pad up cycles:** canyon, then open field, then **THE CUTTER**, then the arena test.

A boss chase down the canyon. There are no arenas and no fodder; drones pour off the boss instead. It's Claude's design, from the user's references: tunnel-boring machines, the Bagger 293, refineries at night, and reef and giant squid.

- **The machine:** about 280 m long, running on the maglev guideway, bending through the canyon in five segments.
  - **Head:** a tunnel-boring cutter disc, throwing sparks and grit as it grinds.
  - **Hull:** a tunnel shield with a squid's skin. Its **chromatophores are its tells:**
    - calm green ripples running aft
    - red waves running toward whatever is about to act
    - white when the eye opens
  - **Tail:** a squid's fins and four umbilical **tentacles**. They trail and whip, and when you're close the club flares and they **lunge**.
- **The weak points** are the yellow outlined ones. Each opens on its own terms:
  1. **Valves** on four **flare stacks** (the refinery deck). They're open between vents; when a stack vents, fire goes 40 m up.
  2. **Shoulders** of the two **bucket-wheel arms.** The arms swing out and sweep in the basins, and the shoulders are only open then.
  3. **The siphon,** past the mesa. It jets you backward, and its intake is open **only from below.**
  4. **The eye.** In the last basin it stops and fights face to face. The disc spins, throwing debris, then slows, and the eye opens.

  Anything you didn't destroy stays in the last fight with you.
- **No safe perch:** deck flak shoots at anything hovering above its back. Below is the jet, the flanks have arms and tentacles, and the front has the teeth.
- **Fighting a moving boss:** your dash, closing speed and mashing all work relative to it, so you fight at its speed. Dying puts you back behind its tail. It slows down if you fall far behind. Before it starts, it clears its own path of low obstacles.

```
godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_probe.gd   # 11 checks
godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/cutter_bot.gd --bot=dodger
```
**Bots:** both the dodger and the masher strip it and kill it in about 75 s, taking 3–8 hits. It's probably easy for now; the numbers are in `cutter.gd`.

![The Cutter](docs/cutter.jpg)

## The ace's focus exploit, fixed (December 18)

Spamming dodge and attack in the ace's face beat it in 17 s; the skilled dodging bot took 41 s. The causes:
- **Mashed dodges were invulnerable about 55% of the time.** Every hit landing in that window counted as a perfect dodge, giving witch time, a counter and focus damage.
- **Its anti-mash REPEL counted any dodge inside the burst as perfect.**
- **Point-blank punches and Overdrive wore its focus down** faster than its defences pushed you off.

The fixes:
- **A dodge is a commitment.** It only earns PERFECT if it starts at least 0.9 s after your last dodge, and only once per dodge. Mashed dodges still move you, with 40% of the i-frames, and earn nothing.
- **Perfect dodges drain the ace's focus at most once every 1.5 s.**
- **SWEEP:** hug it for a second while its focus is above half, and it bursts you off. A red circle shows the danger zone for the whole 0.5 s wind-up. Inside it, a dodge doesn't save you; dashing out does, and that counts as the perfect dodge.
- **While it's composed** (circling or shooting), only arriving hits (ram, slam, meteor, uppercut) rattle its focus. A punch in its face glances off. Punishing it when it's spent still works fully.
- **A clash from a punch drops focus 8**, down from 30. Fast clashes are unchanged. Overdrive's focus damage drops to 0.6×.

Bots, straight to the ace:

| bot | time | hits | deaths | grade |
|---|---|---|---|---|
| skilled dodger | 47 s | 13 | 0 | S |
| in-its-face spammer | 54 s | 38 | 2 | C |
| masher | never beats it | | | |

`steered_exit` and `steady_chain` are now on by default. `banked_speed` stays off (it didn't earn its bar).

## Speed and flow test (December 18)

The question: is the "launched into a wall after a mob" feeling the level (tight canyon) or the mechanics? Two levels and three switchable experiments, so you can separate them.

**D-pad up now cycles levels:** canyon, then **OPEN FIELD**, then the arena test.
- **The open field** is 4.2 km of the moon's surface, built from the same kit as the canyon:
  - buttes, floating rock fields, habitat domes, comm towers
  - two elevated maglev lines to weave under or over
  - survey masts marking the edge, about 620 m out
  - stakes along the route, to read your speed by
- Mobs of 3 or 4 enemies sit along the way.
- **The three arenas are ring fences** (THE RELAY, THE DOMES, OPEN SKY) with the canyon's waves. The ace fight is in open sky.
- **Soft edges:** past the masts, or above 420 m, you're turned back without losing speed.

**Experiments** sit at the top of the tuning panel (Select / F1). All are off by default, which is today's behaviour:
- `banked_speed`: kills fill **SURGE** instead of speeding you up. **Hold L3** (Q) to burn it into speed, up to 60 m/s past your top speed. **Overdrive moves to △** (F) while this is on.
- `steered_exit`: after a kill or a ram you leave the way you're steering, not the way you dashed in. If it sees a wall ahead, it swerves to the nearest clear direction, or leaves slower.
- `steady_chain`: every dash in a chain uses your speed from when the chain began. Each hit no longer adds 10 m/s.

```
godot --headless --fixed-fps 60 --path . res://scenes/open_main.tscn -- --test=res://tests/open_probe.gd   # open field: 11 checks
EXP_STEADY=1 EXP_BANKED=1 EXP_STEERED=1 godot --headless --fixed-fps 60 --path . res://scenes/open_main.tscn -- --test=res://tests/level_probe.gd --bot=dodger
```
Bot runs now print crashes by cause (wall, ground, fence, ceiling; and dashing in, after a kill, after a hit, or free flight), plus arena speed (average, peak, and time spent very fast).

![Open field](docs/open_field.jpg)

## The level kit (new, December 18)

The canyon is no longer boxes. At load, `CanyonDresser` builds real shapes over the same collision boxes, so the gameplay, the racing line and every test are unchanged:

- **Cliffs:** continuous sandstone walls with hard and soft strata ledges, erosion alcoves, crags on the skyline, desert-varnish streaks and rubble at their feet.
- **Obstacles:** pillars are rock columns with a cap rock, overhangs are tapered ledges, boulders are faceted rocks, and the arena islands are **hovering ore tenders**: twin drives, strapped-down ore, maglev pads glowing underneath. The gold arches are truss gantries with crane carriages and light strips.
- **The trench's machinery (pass 2: future, and filthy):**
  - **Maglev ore guideway:** a raised beam with glowing guide lines down both shoulders, from a tunnel at the start, through the mesa, to a tunnel at the end. The lines also show you the way at speed.
  - **Ore pods** ride the guideway. Some have fallen off and lie in scrap. They're solid.
  - **Masts** with floating rings, joined by rigid conduits with glowing nodes, line the rims.
  - **Conduits** run in wall grooves, with lit collars and junction boxes.
  - **Radiator banks** are set into the walls.
  - **Kilometre plates** read "T-7 KM 1.5".
  - **Hangar bays:** chamfered doors with light frames ("BAY 2-E1").
  - **Lock gates** have rams and are stencilled "LOCK 3-A".
  - **Wrecks:** dead frames half sunk in the sand.
- **Grime:** the machinery has its own shader:
  - plate seams and stained plates
  - grime streaking down
  - dirt splashed up from the ground
  - sand settled on tops, and a film of dust over everything

  Paint is muted toward steel, and light strips take the palette's light colour.

The rule: nothing visible sits in front of a collision surface, and nothing solid is invisible. It takes about 1.7 s to build, at around 550k triangles. `--no-dress` skips it.

![The level kit](docs/kit.jpg)

## Style test (D-pad left / F4)

The build has a live style switcher, for choosing the visual direction. **D-pad left** (F4) cycles the whole game (level, mechs, enemies, sky, post-processing) through:

0. **Prototype:** what we had.
1. **Comic:** cel bands, halftone dots, ink outlines, sediment strata, a punchy palette.
2. **Realistic:** layered sandstone with normal maps, painted metal, AO and GI, a filmic grade.
3. **PS2 haze:** vertex lighting, crunchy nearest-filtered textures, bleached haze, heavy bloom, 15-bit dithered color.
4. **Neon night:** black basalt traced with glowing survey lines, stars, a chromatic fringe.
5. **Haze ink (the combination):** the PS2 haze (vertex light, grain, fog, dither) with comic ink lines: finer, heavier up close, tinted to the palette. Rock shifts color with height, and enemies are outlined in their own colors. **D-pad right** (F6) cycles three palettes: **Arzach** (coral rock, mint sky, plum ink), **Dusk desert** (mustard rock, violet sky, magenta haze) and **Acid** (plum rock, chartreuse sky, lichen sand).

![Haze ink](docs/haze_ink.jpg)

**Ink mode** (F7, or the button in the F1 panel): **full ink**, **selective** (no ink on the world; only you and the enemies are outlined), or **no ink** (vivid haze only). The ink pass draws first among transparent objects, so flashes, trails and barriers draw over it instead of being painted out. That avoids the usual Godot edge-detection-versus-transparency problem without a second viewport, as long as transparent effects themselves don't need ink.

![Ink modes](docs/ink_modes.jpg)

Every new style puts the gas giant the moon orbits in the sky. The style stays across restarts in a session. The code lives in `scripts/style/style_director.gd` and `shaders/style/`.

![Styles](docs/styles.jpg)

## Run it

Open the folder in Godot 4.7 and press F5. Restart any time with Start or F5. To practice movement alone, turn enemies off with **D-pad down**, **F2**, or the F1 panel's Enemies button: no enemies spawn and every gate stays open. The setting stays until you switch it back.

## The ace: VESPER

Arena 3 has a sixth wave: a rival in your own frame, in black and crimson, with a boss bar at the top of the screen. If you go down to it you get a **REMATCH** at the ace, not arena 3 from wave 1.

![Vesper](docs/ace.jpg)

- **Escorts:** 3 expendable drones (4 in phase 2) keep spawning while it lives: one-hit kills that give you speed and tempo mid-duel. They blow up when VESPER falls.
- **FOCUS** (the gold bar under its HP) is the pilot's nerve. In neutral it rolls with your hits: 20% damage, and it can't be launched. Focus wears down from:
  - **gunfire**: pelt it with R2 (no HP damage; about 13 focus per second of fire)
  - **every perfect dodge you pull off near it**, plus a bit more for dodging its own dash or repel
  - punishing it while it's spent
  - clashing with it
  - **big hits**: a COUNTER rattles it 4×, a RAM, SLAM or VANISH 2×, and a METEOR takes 25 at once

  Chip hits barely dent it, and focus comes back if you ease off.
- **STAGGERED** (focus broken): about 2.5 s where it can be launched and splatted, worth up to 17% of its HP. Then it recovers. Witch time can't stretch the stagger.
- **Rush:** it winds up (glowing, "!"), locks its aim 0.2 s before going, then dashes at 130 m/s, followed by one more dash (two in phase 2). Dodge each one. After the string it hangs **SPENT** just past you, and hits **PUNISH**.
- **Gun:** circles you firing telegraphed 5-shot bursts.
- **Clash:** hit it during a wind-up and you both bounce off in a big flash. You take no damage, and it loses 30 focus.
- **Evade:** it sidesteps a slow melee dash (under 70 m/s) with "EVADED — come in faster". Come in boosting.
- **Repel:** mash it in neutral and after 3 hits it braces (hits glance off) and bursts you away. Get out or dodge through it.
- **Phase 2** (half HP, "LIMIT BREAK"): faster, 3-dash strings, and a **vanish strike** that blinks in behind you.
- Witch time only slows it to 60% (other enemies drop to 25%). It has 6,000 HP, and no single hit takes more than 5%.

**Bot fights** (prototype 7; the bots only ever press ✕, and the moves come from how they arrive):
- **Dodger, ace only:** 31 s, 4 staggers. Moves used: punch 41, uppercut 15, vanish 13, ram 9, counter 6, slam 4.
- **Dodger, the whole level:** 2:25, no deaths, grade SS, 2 hits taken.
- **Masher (never dodges):** reached the ace and went down 11 times without breaking its focus once.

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
| **Tap + stick**: QUICK BOOST (dash ~20 m that way, i-frames) · **hold + stick**: drift · **hold, stick centered**: brake | L2 | LT | Shift |
| Machine gun | R2 | RT | Left mouse |
| **Attack** (the move depends on how you arrive) | ✕ | A | Right mouse or J |
| Overdrive (when its meter is full) | L3 | LS | F |
| Hard lock-on (attacks soft-lock without it) | R3 | RS | Tab or middle mouse |
| Tuning panel / enemies on-off / restart | Select / D-pad down / Start | View / D-pad down / Menu | F1 / F2 / F5 |
| Switch level ↔ arena test | D-pad up | D-pad up | F3 |
| Cycle visual style (test) / palette (haze ink) | D-pad left / right | D-pad left / right | F4 / F6 |

The ✕ in the bottom-right corner shows which move you'll get if you press it right now, and how you're getting it ("dive onto it", "out of a drift", ...).

## Movement

- **Cruise and boost:** cruise is 30 m/s and boost 80 m/s; tempo adds up to 60%, for a top speed of about 460 km/h. The faster you go, the slower you turn.
- **Drift / inertial flip:** hold L2 with the stick pushed. Your body swings toward the stick at 480°/s, but your momentum follows at only 45°/s, so you slide. When you release, you fire out along your new heading with extra speed (up to +28 m/s for a 1 s drift). Pull the stick back to flip around while sliding.
- **Quick boost:** tap L2 with the stick pushed: a sharp dash about 20 m that way, with i-frames. Your momentum from before comes back afterwards, so chained dodges never add speed. An attack that would have hit where you dodged from counts as a **perfect dodge**: witch time, and your next attack is a COUNTER.
- **Brake:** hold L2 with the stick centered. It stops you hard, and it's the only way to stop quickly, so stopping is a choice.
- **Crash:** hitting a wall straight on above 55 m/s is a crash. You keep 45% of your speed and lose a little tempo, with no damage. Glancing off a wall just slides you along it, and that counts as skimming.
- **Kill boost:** every kill adds speed in proportion to the enemy's HP (a wasp +5 m/s, a brute +31 m/s), on top of the speed you came into the fight with. If you're locked on, the lock jumps to the next enemy and your heading swings 40% toward it.

![Drift](docs/drift.jpg)

## Fighting

**One attack button (✕).** You dash at the target, at your own speed plus a little, and hit it. **Damage is impact speed** (times tempo): a hit from a standstill does about 28, one at 340 km/h about 140. **Which move you make depends on how you arrive**, checked in this order:

| You're... | Move | What it does |
|---|---|---|
| just after a perfect dodge | **COUNTER** | A two-blade X-cut: the biggest hit, launches. Closes at boost speed. |
| attacking an enemy you launched | **VANISH** | Blink to it and spike it back the way it came (or down, if it's high). The chase. |
| in a drift, or within 0.5 s of one | **SPIN** | A 360° slash: hits everything within 9 m, behind you too. |
| diving onto it (steeper than 30°) | **SLAM** | Spikes it into the ground; goes through armor. Faster than 60 m/s it's a **METEOR**: a shockwave that grows with your speed (up to 16 m) and **shatters shields**. |
| rising into it (steeper than 30°) | **UPPERCUT** | Launches it skyward, which sets up a VANISH. |
| level, closing at 60 m/s or more | **RAM** | A flying kick you blast through, keeping your speed. It launches the enemy along your path, into walls (**SPLAT**) or other enemies (**BOWLED**). |
| anything else (slow, level) | **PUNCH** | Never launches; keeps it in front of you. The mash: follow-ups keep the momentum you came in with. |

So the choice happens with the stick and L2, before you press. Every move gets its name on screen when it lands.

- **Ricochet:** a kill that leaves you slow (a turret on a wall, a kill from a standstill) throws you toward the nearest enemy you can see, or off the wall.
- **Machine gun (R2):** wears enemies down but **can't kill**. At 12% HP an enemy is **BROKEN**, and the next hit always launches it for 1.5× damage. Against the ace it wears **FOCUS** instead. Bullets also suppress enemy fire.
- **Overdrive (L3):** the meter fills from melee damage, kills and splats. When full, you blink through every enemy within 140 m, up to 10, hitting each for 3× damage, then finish with a shockwave. Save it to skip a fight, or to finish one.
- **Target tags** say what works: "BLOCKS FRONT (go around, or dive on it)", "ARMOR (come in fast, or dive)", "CROWD (drift in: SPIN)".

![Mash](docs/mash.jpg)

## The level

A generated 4 km canyon with walls 130 m tall. The route is linear but meanders, with branches that always re-merge:
- **Canyon sections** have overhangs jutting from the walls at every height, rock pillars, floating boulders, gold arches, swarm groups and wall turrets. A clear racing line runs the whole length.
- **Three arenas** (about 240 m wide, 300 m long) at 0.8, 2.35 and 3.35 km. Each has 14 spawn points and 6 turret mounts on its walls.
- **The branch:** between arenas 1 and 2, a mesa splits the canyon into two channels, which re-merge.

The top bar shows progress and time. Below it are the arena and wave status. `tools/build_canyon.gd` regenerates the canyon from a fixed seed, including all arena, barrier and mount markers. Re-running it overwrites `scenes/canyon.tscn`. Barriers and waves are built at run time by `scripts/main.gd`.

## Tuning

The baseline numbers are in `data/flight_tuning.tres`. The F1 / Select panel has live sliders grouped as flight, quick boost/drift/brake, crash, kill boost, melee, the attack (dive/rise angles, ram and meteor speeds, drift and counter windows), machine gun, Overdrive, tempo and camera. **Save** keeps your changes on top of the baseline (see "Your tuning" above). Tests always run on the baseline.

## Tests

```
godot --headless --fixed-fps 60 --path . -- --test=res://tests/ace_probe.gd               # ace: 20 checks
BOT_ACE=1 godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd --bot=dodger   # bot vs the ace
godot --headless --fixed-fps 60 --path . -- --test=res://tests/ace_dps.gd                 # damage per second by ace state
godot --headless --path . -- --test=res://tests/tuning_test.gd                            # tuning save/load round trip
godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/model_shots.gd  # mech + ace renders
godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/style_shots.gd [--styles=1,2] # same 3 shots per style
godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd              # level: 15 checks
godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd --bot=masher # bots play the whole level
godot --headless --fixed-fps 60 --path . -- --test=res://tests/level_probe.gd --bot=dodger
godot --headless --fixed-fps 60 --path . -- --probe                                         # movement/quick boost/every context move/canyon: 31 checks
godot --headless --fixed-fps 60 --path . -- --probe --no-enemies
godot --headless --fixed-fps 60 --path . res://scenes/arena_main.tscn -- --test=res://tests/arena_probe.gd   # arena test: 17 checks
godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/level_shots.gd  # level frames
godot --headless --fixed-fps 60 --path . -- --test=res://tests/kit_probe.gd                 # level kit: 6 checks
godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/kit_shots.gd [--palettes=1] [--only=arena,mesa]  # kit beauty shots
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
- **Combat:** standing vs boosted damage, mash momentum, every context move (punch, ram, slam, meteor, uppercut, vanish, spin, counter) and the HUD preview matching it, armor and shields, bowling, quick boost (distance, no speed farming), gun to BROKEN to BREAK, kill boosts and retargeting, Overdrive.
- **The full canyon,** flown by an autopilot along the racing line. Last run: 36 s, no crashes, top speed 461 km/h.

The chaos test flies the canyon with enemies on, mashing random attacks.

## Code map

```
scripts/flight/flight_mech.gd    movement (stick-speed boost, L2 dodge/drift/brake), gun, lock-on, tempo, kill boost
scripts/flight/flight_combat.gd  the one attack: reads how you arrive (read_context), each move, mash momentum, Overdrive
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
scripts/level/canyon_dresser.gd  the level kit: cliffs, columns, ledges, barges, gantries, rail, wagons, pylons, pipes, doors, gates
scripts/level/canyon_path.gd     the canyon's centreline maths at runtime (mirrors build_canyon.gd; kit_probe checks it)
scripts/level/kit_mesh.gd        flat-shaded mesh builder (prisms, boxes, beams, rocks)
scripts/style/style_director.gd  live restyling: styles, palettes (incl. kit steel/paint), ink, sky, post
tools/build_canyon.gd            generates the canyon + arena/barrier/turret markers
tools/build_arena.gd             generates the arena
```
