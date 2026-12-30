# Dry Dock | What to keep and what to test

30 December 2026 · First blockout · Course snapshot at `961a0b2`

## What earned another run

The five-night prototype made near misses matter. It also gave a leader with a comfortable gap a reason to coast. Both testers found little in the loop itself to bring them back. Keep the useful distinction between finishing a stage and winning it. The proposed cross-continental rally lets a battered last-place finisher continue and gives an experienced pilot a reason to come back for first. Progression rules remain open.

Some of the best races came with high energy capacity and regeneration, identical frames and momentum-preserving rivals. Mountain stayed contested until late. On Speedway an early lead came under threat again at the last corner. Even solo, the extra speed made familiar bends dangerous. Several variables changed together. Use that setup as a comparison run before attributing the result to one setting.

On a known line, both sticks forward and a drift often suffice. A rival taking the intended exit can give a lateral burn a purpose. Reflexive contact already felt like roller derby. Watch for the player changing plans because of another pilot, even when they never touch. Shipyard's rails gave familiar terrain another answer.

## Where the art can rest

- Keep the readable illustrated gameplay treatment (B). Use the boldest ink, simplified shapes and extreme contrast (C) for track selection, loading, UI and rare punctuation. Speed-dependent blending remains an idea.
- The multicolour flame cones, glossy lacquer and a skater bracing or flinching explain the fantasy at chase-camera distance. Use Medium as the reference for posture and Heavy for silhouette. Revisit Light if the exposed structure still reads as improvised in motion.
- The fences, posts, signs and concrete give speed a visible scale. Higher-resolution varied noise in seamless 3D world space improved the surfaces. A normal map on rusty ship steel still fit the look. Keep deep coloured shadows and preserve a clear line through the pack.
- Use existing lighting controls, material presets and editable scatter layers for blockout. The conforming fence and barrier profiles remain decorative. Road wall collision is separate. The glancing-contact fix passed controlled checks. Verify a wide drift on Dry Dock before calling the sticking issue resolved.
- Park road surface work, camera changes and outline experiments. Reopen them with a reproducible problem such as a landing hidden by framing, a boundary mistaken for a route, or distracting double lines in motion.

## The first draft in seconds

The designer reports under 90 seconds at normal pace. Godot's compiled guide for `courses/Dry Dock.tscn` spans 7,656 m, with start at 40 m and finish at 7,496 m. The table uses rounded guide distances and a constant 400 km/h for scale. These are neither recorded splits nor distances along every racing line.

| Interval | Guide distance | Time at 400 km/h |
| --- | ---: | ---: |
| Start to RoadPoint15 | 1,496 m | 13.5 s |
| RoadPoint15 to RoadPoint18, before the sharp drop | 388 m | 3.5 s |
| RoadPoint18 to RoadPoint20 | 138 m | 1.2 s |
| RoadPoint20 to RoadPoint25, main open stretch | 2,190 m | 19.7 s |
| RoadPoint25 to finish | 3,243 m | 29.2 s |

## Intended rhythm

| Place | What the pilot is doing | Feeling |
| --- | --- | --- |
| Sluice | Find a place in the pack through the opening bends | Pressure |
| Freeway | Pick a rival, build speed and work alongside | Anticipation |
| Overpass | Abandon a contested line to escape a shared threat | Alarm |
| Drop | Commit to the launch and look down at the choices | Vertigo |
| Ship | Read rail endings, switch lines and meet rivals again | Mastery |
| Tunnel | Settle the machine on a clear line | Relief |
| Water and boats | Take in the horizon, then nail the technical finish | Exhilaration, contested or alone |

These are shifts of emphasis within one continuous race. The crackdown, gunfire and invincible overboost are story and mechanic proposals. No encounter system is required for the next test.

## One experiment before a longer rebuild

Keep the original. Try an extra 15–20 seconds between the last sluice bend and the drop in a rough alternate blockout. At 400 km/h that takes about 1.7–2.2 km. A sweeping approach can spend that distance while keeping the ship reveal hidden.

1. Give a pilot time to catch the rival they saw exit the sluice. Let the outside carry speed into a second bend where it becomes the inside.
2. Give the passed racer a chance to answer. Then use a visible obstruction with two clear exits as a stand-in for the future interruption. It tests a line change only.
3. Leave the last approach clear so the player can choose a landing. Preserve the quiet tunnel and the water reveal.

Run both versions with the same field and settings. At the sluice exit, lip, deck exit and finish, note the nearest rival's gap, which pilot changed the player's line and whether either could answer a pass. Run solo once to see if the approach still builds anticipation. Record resets or rivals missing the route separately.

Keep the extension if it produces a second decision involving the same racer and leaves time to read the drop. If the player arrives alone, find the first place the field split. If the extra time is spent holding forward, shorten it or change the corner sequence. Decide on total stage duration after this comparison.
