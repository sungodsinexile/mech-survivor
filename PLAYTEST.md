# FRAMECROSS · Dry Dock

## Current question · Can saving boost buy a pass?

- [x] Check shared tuning at 0c3ae0f. From cruise, 20 seconds of continuous forward boost left Medium with 4.56/6 energy at 504 km/h, Light 3.99 at 504 and Heavy 4.13 at 511. None touched armor. Isolated flat ground calculation in Godot at 60 Hz, no steering, contacts or AI. Hybrid sustain bills only applied thrust, so holding the ceiling costs little. Predictive AI also budgets a 40% armor reserve and a 0.25 start buffer. Equal speed leaves no closing advantage from extra fuel.
- [ ] On the same Speedway straight, follow one same-frame rival. Compare holding boost with saving it until corner exit. Record entry gap, exit speeds, energy and gap before braking. Stop after a matched pair. Did saving energy create a passing opportunity? Keep tuning fixed.

<details>
<summary>Earlier Dry Dock checks · parked</summary>

**Rival comparison** — Does a rival make you change your line during the chase or on the way home?

Run the same grid twice with Momentum preview (D). Under **Esc → AI & Racecraft → Rival simulation**, choose **Reduce hidden rigs** and then **Directed pack**. Restart each run. Keep the cars, tuning and boss unchanged.

| Check | First run | Directed |
| --- | --- | --- |
| Rival beside you at the reveal? | | |
| Had to change a dodge because of a rival? | | |
| Contested the last corner? | | |

If nobody is close enough to matter, fix staging and rerun. If the pack makes dodges unreadable, thin it on the highway and regroup at the ship. Defer splitting race and boss levels until this comparison works.

## In progress

- [ ] **Sunset** — Scrub [RoadPoint69](docs/TRACK_DESIGNER.md#key-a-lighting-change), then check ram lane visibility at dusk and glare on the jump. Tune Sun Turn and Mist Density in the cinematic root.

- [ ] **Editor** — Check the flyby timeline, Output and Debugger on the laptop with Track Lab open and hidden. [Tool locations](docs/TRACK_DESIGNER.md#find-a-tool).
- [ ] **Course** — Try simpler collision on SmallRockPile and BigSharpRock at 950 m, then PillarRock6 at 1.9 km. Keep the visible detail. Check the bridge ramp at 7.9 km and the Boat near 14.75 km.
- [ ] **Performance** — Compare the two runs on the laptop. Record the largest comfortable field. See [measurements and known limits](docs/DRY_DOCK_VALIDATION.md).
- [ ] **Direction** — Test victory and escape, including a retry. Check for surprise reappearances and empty finishes.
- [ ] **First-time player** — Keep the new attack sounds. After the first clean dodge without a counter, try a rival calling “He can't turn once he commits. Put a car in his way!” See if they deliberately bait the next charge.

## Ready to try

- [x] Independent 280 s test completed. Mixed 3/5, Light 2/5. Repeat after collision edits.

- [x] Three guide handle pairs corrected. Track Lab warns about reversed handles.
- [x] Hybrid checkpoints on Dry Dock. Open ground scans for safe spots. Select a road point → **Add checkpoint here** for exceptions.
- [x] Hidden rig sleep, attack wake-up, and an optional director catch-up test.

**Parked** — Wall kick until a line benefits from it, companion drone until a short callout has been tested, extra bosses and scripting tools. Keep the rhythmic car clusters and weightier attack sounds.

</details>
