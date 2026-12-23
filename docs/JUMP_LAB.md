# Jump lab

A second wing of the piloting laboratory, for testing airborne situations one at a time. It does not change how a mech drives.

## Use it

Esc, Session, Environment: Piloting laboratory. Then set **Lab wing** to Jumps and pick a **Lab scenario**. Tab moves to the next jump, Enter or Start resets.

**Jump entry speed** starts the run as designed, at 60%, or at the frame's top speed. You still control the throttle, and full throttle gains a lot on the way to the lip.

- The orange strip is the lip. The green area is the intended landing.
- Boards beside the lane show metres past the lip.
- After each landing the readout gives takeoff speed and angle, air time, distance, peak height, how hard you hit the road and the speed you lost.
- Export trial telemetry adds every flight to the JSON file, under `flights`.

## The lanes

| Type | Sizes | What it asks |
|---|---|---|
| Kicker | small, medium, large | A ramp that ends, onto flat ground |
| Tabletop | small, medium, large | A deck fills the gap, so a short jump is safe |
| Gap | small, medium, large | A short jump hits the far face |
| Drop to flat | 5, 15, 40 m | What a flat landing costs |
| Drop to downhill | 15, 40 m | The same heights with a sloped landing |
| Step up | 2, 5 m | Landing higher than you left |
| Big air | 30 m tower | The spectacle jump |
| Hip | 25 degree turn | Turning in the air to match the landing |
| Offset | 14 m to the right | Shunting sideways in the air |
| Comparisons | level tabletop, 2 crests, 2 roller sets | These should *not* throw you |

## Change or add a jump

Edit `JUMPS` at the top of `scripts/lab/jump_wing.gd`. A lane is drawn from the side, like a pen moving forward. `[60]` goes straight for 60 m. `[10, 120]` bends until the road climbs 10 degrees, on a 120 m radius. The comment above the list explains every setting. New lanes appear in the menu by themselves.

## Findings

- **Takeoff bug, fixed.** The collision capsule is round. For one physics tick it could hang on a ramp's lip and read the edge as flat ground, which removed some or all of the lift. It hit 4 of 100 identical runs. A takeoff now uses the slope under the mech's centre.
- **A tabletop level with its lip never throws you.** The 1.6 m floor snap holds the mech to the deck, even off a 10 degree ramp at 80 m/s. Leave the lip about 2 m proud of the deck. This applies to kit pieces too, so a ramp butted against a deck of the same height is not a jump.
- **Smooth crests and rollers do not throw you** either, for the same reason.

## Check

`godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --jump-test --shared-tuning`

It drives every lane with all three frames and prints a table. Add `--quick` for the designed speed only. The driver holds full throttle and does not steer, so Hip and Offset need a person.
