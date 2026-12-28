# Speed feel

Making speed you already have feel as fast as speed you are buying. Looks, sound and vibration only. Physics, resources, AI and course geometry are untouched.

**Status:** first version, on by default, not yet judged by a human. The question to answer is whether presentation alone fixes "releasing boost feels slow". Expand it only if it does.

**Compare while driving: D-pad down or V** switches all of it off and on. Sliders are in **Esc → Visuals**, in the first three groups, and save to `tuning/visuals.cfg` as usual. Nothing in your saved tuning was changed. Recorded race data notes which version you drove.

## What was wrong

Every frame's `top_speed` is saved at 70 to 71 m/s, about 252 km/h. Most feedback is scaled to that number, but races are driven at 340 to 470. So nearly everything was already at its maximum.

Measured on Light with the saved tuning, holding each speed without boost. Medium and Heavy have the same cruising top speed within 4 km/h (the dust row is read from the code):

| Cue | Driven by | 300 | 400 | 500 | 600 km/h | Stops growing at |
|---|---|---:|---:|---:|---:|---|
| Camera FOV | speed | 87° | 98° | 108° | 109° | 510 |
| Speed lines | speed, plus boost | 100% | 100% | 100% | 100% | about 280 |
| Wind loudness | speed | 0 dB | 0 dB | 0 dB | 0 dB | about 300 |
| Wind, engine, skate pitch | speed, throttle | rising | same | same | same | about 350 |
| Camera distance, height | speed | same | same | same | same | about 250 |
| Dust | speed | nearly full | full | full | full | about 305 |

Between 350 and 510 km/h, FOV was the only thing that knew how fast you were going.

What letting go of boost did, at the same speed:

- The machine stood up about 25° (0.44 rad), at once.
- The boost roar dropped 4.6 dB and the flame vanished. That is right, because both mean thrust.
- Nothing else took over, because nothing else had any range left.
- Boost was also meant to add to the speed lines, but they were already full, so at racing speed it added nothing.

Overdraw had a red edge, screen sparks, an orange armor gauge and an "energy empty" sound. The red edge starts very thin. The machine, engine and controller did not change at all.

Left alone: the FOV ramp, spring camera, boost FOV kick, shake, bank, road vibration (saved at zero), boost shake (off) and all boost recordings.

## What was added

### Speed follows velocity

Wind, skates and speed lines keep growing from 280 to 600 km/h. They read real speed only, so releasing boost cannot change them. At any speed they are never less than before. The machine keeps 70% of its boost crouch above 400 km/h. Boost lighting now briefly stretches the speed lines instead of adding more.

| Slider | Default | |
|---|---:|---|
| Extra begins at / peaks at | 280 / 600 km/h | One range shared by wind, skates and lines |
| Wind and skates | 100% | Up to +4 dB and a higher pitch |
| Speed lines | 100% | |
| Stay tucked | 70% | |

### Track speed markers

Joints across the road, uneven repair patches, lane dashes, and edge posts. Built from each course's centre line at load, spread over the countdown.

- Works on Speedway, Ridgeline, Technical, Mountain, the proving ground and Track Lab courses. **Freeform worlds get none**, because they have a guide lane but no road.
- No collision. Nothing on the road surface stands up.
- Skips gaps, open ground, moguls, grind rails and anything covered by placed scenery. An open edge with drivable ground beside it gets no posts, so side routes stay open.
- Open edges get half as many posts, and short ones. Left and right are staggered so they don't read as gates. The outside of tight corners gets twice as many, which shows the bend early.
- The same course and settings always give identical markers.

| Slider | Default | At 400 km/h |
|---|---:|---|
| Road joints / spacing | 20% / 18 m | 6 a second |
| Repair patches | 25% | about 3 a second, irregular |
| Lane dashes / spacing | 60% / 24 m | 5 a second |
| Post size / spacing / offset | 100% / 36 m / 0.6 m | 3 a second on each side |
| Draw distance | 450 m | Joints and patches fade out by 150 m |

Zero removes a kind.

**Flicker.** The first try, joints at 45% every 12 m, went over the photosensitivity guideline (WCAG 2.3.1) that no more than 25% of a third-by-third block of the screen should swing in brightness together more than three times a second. The defaults were chosen by that measurement:

| One second at 400 km/h | Before | With markers |
|---|---:|---:|
| Speedway, Fire Season | 17% | 22% |
| Speedway, Bora | 36% | 38% |
| Shipyard at 300 m, Fire Season | 40% | 49% |

The game was already over the line in the last two, from shadows and bright walls. That deserves its own look.

### Armor burn on the machine

| State | Flame | Machine | Sound | Controller | Screen |
|---|---|---|---|---|---|
| Normal | Short | Tucked at speed | Engine, wind | Nothing new | Clear |
| Energy boost | Long, clean, ringed, own colour | Full crouch | Roar | Nothing new | Clear |
| Armor boost | Short, wide, ragged, orange, with sparks and smoke | Airbrakes cracked open, trembling | Heavy latch, then the roar drops and labours | One knock, then a slow throb | Red edge pushes in once, then creeps |

Rivals show the flame and vents too, so you can see who is burning armor. No new recordings: the latch is `blade_deploy` slowed down, and the strain bends the boost roar already playing, since stacked noises blur together. Vibration is scaled by **Impact vibration strength**, so zero there turns it off.

## Playtest

Medium, solo, saved tuning. Drive each one, press D-pad down, and drive it again. Note your first reaction before thinking about why.

1. **Mountain.** Boost to 500 or more on a slope, let go, stay off boost for 10 seconds. Does it still feel fast?
2. **Ridgeline.** Two laps as economically as you can. Is it exciting? Did you want to boost when you didn't need to?
3. **Speedway.** Cover the speed number and guess 300, 400 and 500. Better guesses with the new version means it carries real information.
4. **Shipyard.** Race a pack. Did a marker ever hide an obstacle, or look like one?
5. **Armor.** Hold boost until energy runs out without looking at the gauges, and say "now" when armor starts. Try it with sound off, then with the controller on a table.
6. **Laptop.** Shipyard with six racers and full effects, both versions.

For evidence beyond feel, race the same course three times each way and use **Save race data**. If this works, `boost_active_s` and `armor_boost_spent` should fall while lap times hold.

**If it is still too slow**, try the camera before raising sliders here. How fast the ground streams past is speed divided by camera height. The camera sits about 5.7 m up at speed, so one metre lower gives about 20% more. **Full-speed camera height** and **Speed-based pullback** in Camera & vibration control it.

**If it is too much**, lower Road joints first, then Speed lines.

## Checks

```sh
godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/speed_sense_probe.gd --shared-tuning
godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/speed_refs_probe.gd
```

The second runs on any course. It passed on Mountain, Speedway, Ridgeline, Shipyard, Dry Dock, volume test and the proving ground. The first also drives the same boost twice and confirms position, speed, energy and armor end up identical.

**Cost.** Shipyard with six racers: no processor cost that stands out from the difference between two identical runs (about 0.2 to 0.7 ms). About 10 to 25 extra draw calls on top of 700 to 1,100. Building takes 20 to 140 ms in total, in 3 ms slices. **Graphics card time was not measured**: these runs had no graphics card.

## Assumptions and limits

- Sound was checked by level and pitch, not by ear. Vibration was checked as numbers, not on a controller.
- Heavy's own flame is already red, so orange is a weak signal on it. Shape, sound and the red edge have to carry it.
- Only solid scenery can be detected, so a post may stand inside decoration that has no collision.
- Skid marks and the ghost ignore all of this.

## Next, only if the playtest says yes

1. **A sound for passing things:** a soft thump per joint and a whoosh per post, timed by the real markers.
2. **Overhead structures** every so often. Strong, but risky for open environments.
3. **Freeform worlds**, by reading the ground.

## Where it lives

| | |
|---|---|
| What counts as velocity | `scripts/fx/speed_sense.gd` |
| Track markers | `scripts/course/speed_refs.gd`, `shaders/fx/speed_marks.gdshader`, `speed_posts.gdshader` |
| Sliders and defaults | `scripts/fx/fx_settings.gd`, groups `sense`, `refs`, `burn` |
| Flame, vents, crouch | `scripts/racer/racer_model.gd` |
| Sound | `scripts/audio/sfx.gd`, `race_audio.gd` |
| Vibration, screen edge, lines | `scripts/racer/racer_camera.gd`, `scripts/fx/overboost_edge.gd`, `speed_lines.gd` |
