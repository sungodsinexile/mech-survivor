# Dry Dock • Interloper sound checklist

Give the pilot enough information to play the fight by ear. Imagine a construction machine whose brakes, hydraulics and turbines are being pushed well past their ratings. Keep the three action cues distinct even through laptop speakers.

## First recording session

Collect these in order. The durations are starting points for auditioning clips. Keep the transient at the very beginning of the file.

| Done | File stem | What the pilot hears | What to look for |
| --- | --- | --- | --- |
| [ ] | `interloper_dodge` | The lane is locked. Move now. | A single hard pneumatic bolt firing with a sharp pressure crack. 0.10–0.20 s. Dry Dock currently allows 1 s to dodge. The base preset allows 0.6 s. |
| [ ] | `interloper_track` | Guns fall silent. Pick a car and line up. | A hydraulic pump winding up under load, followed by a ratchet catching. 0.4–0.7 s. Leave space before the lock. |
| [ ] | `interloper_missiles` | A salvo has launched. Change lanes. | Two quick launcher doors snapping open and a short hot exhaust hiss. 0.25–0.4 s, once per salvo. |
| [ ] | `interloper_counter` | The boss hit a car and lost a segment. | A heavy steel beam buckling, then glass and light debris scattering behind. 0.6–1.0 s. Find 2–3 takes. |
| [ ] | `interloper_hit` | The boss hit you. | A close, dry armor slam through the cockpit with a short panel rattle. 0.2–0.4 s. Keep it distinct from the larger outdoor counter crash. |
| [ ] | `interloper_disabled` | Final counter. The threat is over. | A turbine winding down unevenly, metal scraping and cutting out. 1–2 s. This plays **over** the final counter, so leave the initial impact to that sound. |

## Second recording session

| Done | File stem | Moment | What to look for |
| --- | --- | --- | --- |
| [ ] | `interloper_arrival` | Horizon cut | Distant jet roar rapidly gaining mass with a strained compressor whine. 1–2 s. |
| [ ] | `interloper_brake` | Player stops for the reveal | Loaded metal skates grinding on concrete with a hydraulic release. 0.5–0.9 s. |
| [ ] | `interloper_run` | Control returns and the bar appears | Short ignition thump, intake opening and a rush of air. Under 0.5 s to leave room for dialogue. |
| [ ] | `interloper_gun` | Sustained fire | Seamless autocannon loop with a mechanical feed clatter around 9 rounds per second. Aim for 1–2 s with no windup or tail. |
| [ ] | `interloper_blast` | Each missile impact | Short concrete punch and gravel spray. Try three variations under 0.4 s. Listen to five hits about 70 ms apart before setting volume. |
| [ ] | `interloper_charge` | Lunge after lock | A thrust nozzle opening violently. 0.25–0.45 s. Keep the lock crack audible above it. |
| [ ] | `interloper_pass` | Charge ends without contact | Receding air wash and fading turbine. 0.3–0.6 s. The trigger is at the end of a miss, so use the tail of a flyby. |

## Drop-in workflow

1. Put individual WAV, OGG or MP3 files in `res://sounds/interloper/`. Use a stem above followed by a take number, for example `interloper_counter_01.wav` and `interloper_counter_02.wav`. Keep source and license notes with the original recordings outside the scanned folder.
2. Wait for Godot to import. Open `res://sounds/sound_board.tscn`, select the root, press **Sync audio files**, then save the scene. Restart the playtest. Keep the warning files outside `sounds/provisional/` so recordings take priority over the synth versions.
3. The first three warnings already live under **Combat** and feed **Cockpit**. Keep their onset and pitch consistent. Other new keys appear under **New** on first sync. All keys above already have gameplay triggers even if the board's generic note says otherwise.
4. Until clips are supplied, the arrival, brake, run, gun, blast, charge, counter and player-hit sounds reuse existing game audio. The pass and final turbine tail are silent additions until populated. The gun plays 5 dB below its board setting.
5. Run **Preview moment** twice. First listen for a clear difference between lining up and dodging. Then check whether a passenger can tell who took damage without looking at the screen.

## Collect later • would need new triggers

- [ ] A steady heavy lift-engine loop and a separate overworked booster burst for side changes and climbs.
- [ ] Bullet skips across the deck, close flybys, and small armor strikes. Limit the rate so they leave the warnings clear.
- [ ] A short, uneven engine cough after a damaging counter while the boss is still flying.
- [ ] A separate scrape for the warning rider and a distant engine fading away for an escape without a kill.
