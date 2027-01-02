# HUD

The HUD is what the pilot sees. If the pilot does not need it to drive the next few seconds, it is not on screen. Ordinary racing keeps the centre of the screen clear.

Code: `scripts/ui/race_hud.gd`. Test: `tests/hud_probe.gd`.

## Interloper pursuit

When control returns after the reveal, the entry Moment supplies **Boss Name** and **Hits to Disable** under **Ramming**. Each counter removes one segment from the top-centre HP bar. Orange shows the portion just lost. The empty bar stays through the disable animation. Escape clears the display, and a retry starts full. Presentation-only pursuits omit the bar.

## Always on screen

- **Armor**, left of the machine, off-white. While it feeds boost, the off-white part is what is left and the orange above it is what this burn has cost. Turns red with about a second of burn left, or when it will not cover a full hit. Zero armor destroys the frame.
- **Boost energy**, right of the machine, cyan. The small mark is the price of one dodge. It disappears while the dodge cools down.
- **Speed** bottom centre in km/h, read a dozen times a second so the digits can be followed.
- **Position** top left and **lap** top right. Alone on the track, the running lap time replaces position.

The gauges are as tall as the machine and stay at fixed screen positions so the eye learns where to look. The machine stays near the centre, so they read as attached to it. In tight corners and at walls it can swing across a gauge. They are placed beside it because the road ahead must stay clear and the space behind is full of dust and flame.

You tell the two apart by side first and colour second.

## Resting and alert

A gauge rests see-through (65%) and turns solid when something happens to it, then fades back over half a second. Refilling does not wake it.

| Event | What you see |
|---|---|
| Boost, dodge, jets or attack | Boost turns solid |
| Hit or scrape | Armor turns solid. The part just lost shows orange, then drains |
| Held boost spending armor | Armor stays solid. Orange grows from the starting level as the off-white shrinks. Red with about a second left. A red edge closes in on the screen (**Esc → Visuals → Burning armor**). The machine shows it too: see [speed feel](SPEED_FEEL.md) |
| Boost below one dodge | Boost turns red and stays solid |
| Armor below one full hit | Armor turns red and stays solid |

Resting opacity is in **Esc → Visuals**, and Save there keeps it. At 70% the line between full and empty was clear on all six palettes. At 50% boost was hard to read, and at 35% both washed out. Contrast matters most between the full and empty parts, so no part of a gauge overlaps another.

## Only when it matters

When contextual melee is on, a gold bracket labelled BLADE or SHOVE marks the exact rival eligible to attack; a small edge arrow indicates an off-screen opportunity. It disappears when unavailable (including energy, cooldown or commitment), not a guarantee of hitting. No persistent target tags or melee stats on the race HUD. Countdown, wrong way, the gap to your best at a checkpoint, the time of the lap you just finished (green for a new best), and the finish result. Setup feedback such as "tuning saved" and course errors appear at the bottom of the screen.

## Left out on purpose

Course title, race clock, checkpoint squares, frame and mode names, style feed, slip and melee text and rival name tags. The controls list is at the bottom of **Esc → Session**. Attack hits, actionable windows, ready time and input presses are in **Esc → Experiments** while contextual melee is on. Speed lines are an effect, not part of the HUD: **Esc → Visuals → Speed lines**.

Before adding something, ask what the pilot would do differently after reading it.

## If the camera changes

The gauge position is fitted to `tuning/camera.cfg`. If you change camera distance, height, aim height or field of view a lot, adjust `GAUGE_OFFSET`, `GAUGE_TOP` and `GAUGE_HEIGHT` at the top of `race_hud.gd`. They are fractions of screen height. Scripted `--test=` runs use the default camera unless you add `--shared-tuning`, so add it when judging the layout.
