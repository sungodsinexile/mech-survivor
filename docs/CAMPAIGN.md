# Five nights in FRAMECROSS

Run `godot --path . -- --demo` from the project root. A normal editor launch keeps the development race and Esc menu. A packaged build without arguments starts the demo. Pass `-- --dev` to open development in an export. Track Lab launches, explicit course arguments and race probes keep their existing paths. Include the campaign resource, courses, font, models and shared tuning files in the export.

Use the D-pad and A/Cross to select, B/Circle to go back, or arrows, Enter and Esc. Mouse clicks work too. Pause with Start, Select or Esc. The pause menu includes retirement. Pressing Start during a run cannot restart it. Camera, vibration, HUD opacity, volume and fullscreen choices last for this session.

## What the player risks

The player keeps one frame. Each night offers a fixed order of events with increasing prizes. The later risk comes from accumulated wear and the prize at stake. Opponents receive no speed advantage. Crashes, destructions and armor burned for thrust stack. The default wear is 4 per crash, 22 per destruction and 6 per armor unit, rounding only the combined armor charge for the event. A reset or scrape adds no separate charge.

At the finish, zero integrity forfeits this event and ends the night. Earlier prizes stand. A patch costs 75 from tonight's unspent winnings and restores up to 20 before immediately entering the next race. Going home costs 3 per missing point, restores full integrity and advances one day even in debt. The last race goes straight to the itemized night receipt. Five receipts complete the demo.

## Paint and stickers

Open **Paint & stickers** in the garage or between events. Select Shell, Trim, Stripe or Pilot suit and cycle with left/right, confirm or a click. Each channel has factory paint plus eleven colors. Changes save immediately on the current campaign machine. Rivals and shared lab presets keep their own colors.

The camera faces the pilot for suit colors and returns to the rear for stickers. Cycle Sticker to preview a design on the lower back number plate. Buy & apply commits the purchase. Choose None and Remove to reveal the original number. You can freely swap owned designs. Existing two-mount saves keep every purchase and use the left sticker if equipped, otherwise the right.

The initial price is 25 credits per design. Set Sticker Price in `campaign/default.tres` before starting a new campaign. Garage purchases debit the campaign balance. Purchases between races use unspent night prizes, reducing the amount available for a patch. A preview costs nothing. Stickers cannot put the player in debt. Night receipts show purchases paid from that night, while the final summary includes all purchases. The report records paint, ownership, placements, transaction history and spending in `livery`.

### Add your own designs

1. Drop a PNG, WebP or SVG in `campaign/stickers/`. A transparent 512 × 256 image fits the rear plate. Other aspect ratios are centered without stretching. Bold shapes and a thick border are easiest to read.
2. Use a short stable filename such as `Pit Crew.png`. The filename is the ownership ID and its stem is the menu label. Replacing the artwork under the same name preserves ownership.
3. Let Godot import it, then restart the demo. Commit the artwork and its import sidecar. Include the entire folder in exports. The catalog scans this folder directly and needs no per-sticker resource file.

The starter designs are 07, Hazard and Redline. Plate offsets in `campaign/livery.gd` are relative to the pelvis on each rig. Check the factory numbers 13, 07 and 44 with no sticker applied. The flow probe samples sight lines against the posed mesh.

## Capture a splash image

Open `tests/splash_shove.tscn` in Godot and press F6 (Run Current Scene). It stages a Heavy shoving a Light in Shipyard, freezes their rigs at extension and adds a second burst of impact and skate sparks for the photograph. The scene hides the HUD and writes three timestamped PNGs to `user://` before quitting. The Output panel prints the paths. Use Project → Open User Data Folder to find them. The scene requests a 2560 × 1440 viewport. A headless run checks the pose and hit without writing images. This standalone scene leaves the campaign title and normal gameplay untouched.

## Configure a new series

Open `campaign/default.tres` in the Inspector. Under Courses, enable Pack and/or Trial for stock tracks or saved Track Lab layouts. Reopen the resource after adding tracks. Save and commit the resource. The stored pool maps stable catalog IDs to flags (1 pack, 2 trial, 3 both). For an authored course the ID is `TrackCatalog.id_for(scene_path)`. A trial also requires a Targets entry under that ID, with three increasing times in seconds. Disable Trial if no target is available. The default pool excludes Dry Dock entirely.

| Course | Length | Gold | Silver | Bronze |
|---|---|---:|---:|---:|
| Shipyard (1st level) | 3 laps | 138.150 | 152.000 | 166.000 |
| Ridgeline | 3 laps | 101.000 | 111.100 | 121.200 |
| Mountain Descent | Point to point | 104.767 | 115.250 | 125.750 |

Gold uses the Medium pack benchmarks. Silver and bronze allow roughly 10% and 20% more time. These are provisional, inclusive thresholds. A slower finish earns participation. Each Medals row pays gold, silver, bronze and participation. Each Prizes row pays by position. Add columns for larger grids or unlisted positions pay zero. Extra event slots reuse the last prize row until you add rows. Defaults are declared in `campaign/config.gd`. The initial integrity value also sets the full repair cap.

Use positive pack and trial weights. Eligibility, course variety and the nightly pack preference constrain those weights. A zero fixed seed draws a seed at start. Use a nonzero seed to repeat a schedule with the same pool. The default field has six racers including the player. Use a policy ID from Game.AI_POLICIES and the existing roster syntax, e.g. `auto` or `light,heavy,medium,auto,heavy`. The controller checks Track Lab session errors and rejects section-only roads. Actual grid capacity is available at race construction. A mismatch cancels entry, restores any pending patch and reports the issue. Check grid sizes in development before distribution.

## Integration and evidence

1. The campaign autoload handles launch and routes menus. It stays inactive in normal development. The race owns grid placement, controls, opponents, lap validation, timing and final order. A nonempty trial target list enables a finite solo run, bypassing practice ghost reads and writes. The HUD uses total elapsed time and the next attainable medal.
2. The calendar builds the full schedule once. The run object accepts plain result dictionaries, charges wear once in the racing phase, records decisions and produces receipts and totals. Add future event scoring here and keep simulation inputs independent of finances.
3. The controller reads the same live player counters as telemetry, then exports the raw race before unloading it. Reports contain the raw filename, configuration, seed, schedule, frame, results, decisions, night receipts and final totals. Decision timing counts focused garage and decision screens. Time in help, settings, calendar, title and pause is excluded. Wins and podiums count pack finishes. Trial medals have separate totals.
4. The versioned local slot is `user://campaign_v1.json`. Writes use a temporary file and rename. Starting another series replaces the slot on frame selection. In-progress series keep their saved schedule and economy. A normal window close during a race settles a retirement with current wear. An abrupt interruption uses the last five-second snapshot on next demo launch. There is no mid-race resume or retry. A forced termination can lose up to five seconds of wear and the raw recording.

Use **Export playtest report** on the summary or **Session → Export campaign report** in development. The JSON goes under `user://` and raw race files under `user://race_telemetry/`. On Windows the root is normally `%APPDATA%/Godot/app_userdata/FRAMECROSS/`. Copy the associated raw files separately for detailed analysis. Everything stays local.

## Automated checks

After importing assets in Godot, run from the project root.

```sh
godot --headless --fixed-fps 60 -- --test=res://tests/campaign_probe.gd
godot --headless --fixed-fps 60 res://tests/campaign_flow.tscn -- --demo
godot --headless --fixed-fps 60 -- --test=res://tests/menu_probe.gd
godot --headless --fixed-fps 60 -- --pack --course=technical --test=res://tests/hud_probe.gd
godot --headless --fixed-fps 60 res://scenes/piloting_lab.tscn -- --lab-test
godot --headless --fixed-fps 60 -- --course=custom_autocross_lab --test=res://tests/track_designer_probe.gd
godot --headless --fixed-fps 60 -- --course=descent --pack --racers=5 --shared-tuning --test=res://tests/race_telemetry_probe.gd
```

The economy probe includes the 465 gross, 267 repair, 198 net human run. The flow probe uses a separate slot, simulated buttons and direct finish callbacks on all six course/format combinations. It produces short raw captures. It checks menu bounds, focus, scene changes, entry counts, save boundaries and the summary. Full-speed gate crossings, visual quality and hardware feel still need a human pass.

## Manual handoff checklist

- [ ] Start an export with no arguments on a laptop. Check title, help and all three frame previews at 1280×720 and 16:10. Try keyboard, mouse and a physical controller separately.
- [ ] Hand the controller to a new player. Observe whether they can explain the risk, read tonight's targets and start a race without coaching.
- [ ] Preview suit paint and the number plate on each frame. Buy a design, remove it, reapply it and check the patch budget. Continue a save and compare the rear view during acceleration, drifting and flight.
- [ ] Change volume, camera motion and HUD opacity. Pause, disconnect and reconnect a controller. Check focus, resume, frame lock and absence of restart or tuning shortcuts.
- [ ] Drive a full circuit trial and a descent trial. Check cumulative time, medal transitions, three laps versus one finish, and unchanged practice ghosts. Finish a six-racer pack and compare payout to position.
- [ ] Reopen the demo at a decision. Compare calendar, condition, earnings and patch availability. Patch once, retire, then check the bill. Quit mid-event and check that Continue cannot replay it.
- [ ] Try leaving early, failing after a win and entering in debt. Ask what the player thought they could lose before each choice. Record where they hesitate.
- [ ] Complete day five. Check totals and both export paths against receipts. Start again and verify a clean ledger.
- [ ] Run F5 normally, launch the Piloting Lab and drive a Track Lab scene. Verify development controls and tuning remain available.
