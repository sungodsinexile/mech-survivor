@tool
class_name TrackPoint
extends Marker3D
## One point the road passes through. Order in the scene tree is driving order.
## XZ sets the route, Y sets the height; the two are shaped separately in V2.
## The Track Lab dock edits all of this with plainer labels.

## How the road gets from this point to the next one (segment_mode).
const MAX_WIDTH := 1000.0
const SHAPE_SMOOTH := 0
const SHAPE_STRAIGHT := 1
const SHAPE_ARC := 2
const SHAPE_HANDLES := 3
const SHAPE_GAP := 4
const SHAPE_NAMES := ["Smooth (auto)", "Straight", "Exact arc", "Drag handles", "Gap (jump)"]

const CUE_NAMES := ["None", "Interloper enters", "Escape", "Ram"]
func cue_label() -> String:
	if race_cue != 0: return CUE_NAMES[race_cue].to_upper()
	return "MOMENT" if moment else ""

func cue_color() -> Color:
	return [Color("cda4ff"),Color("ffb64f"),Color("50ff99"),Color("ff637e")][race_cue]

@export_group("Race director")
@export_enum("None","Interloper enters","Escape","Ram") var race_cue := 0

## On an entry, overrides the default reveal. With no cue, plays once on crossing.
@export var moment: RaceMoment
## On a Ram cue only. Empty inherits the entry Moment's weapon pattern.
@export var assault: AssaultPattern

@export_group("Cross-section")
## Width of the road here, in metres. It blends smoothly to the next point's width.
@export_range(2.0, MAX_WIDTH, 1.0) var road_width := 44.0
## Sideways tilt in degrees. Positive lowers the right edge, which helps right turns.
@export_range(-85.0, 85.0, 0.5) var bank_deg := 0.0
## Height of the wall on the left when driving forward, in metres. 0 is an open edge.
@export_range(0.0, 40.0, 0.5, "or_greater") var left_wall := 2.0
## Height of the wall on the right when driving forward, in metres. 0 is an open edge.
@export_range(0.0, 40.0, 0.5, "or_greater") var right_wall := 2.0

@export_group("Surface")
## Look of the road from this point to the next. Empty uses the track's own Road surface.
## Looks only: grip, collision and ghosts don't change. See docs/ROAD_SURFACES.md.
@export var road_surface: ShaderMaterial
## Color of the road from this point to the next. Fully transparent uses the track's own color.
## Only roads with a surface can be colored.
@export var road_color := Color(0,0,0,0)

@export_group("V2 — outgoing horizontal segment")
## Shape of the road from this point to the next. Gap: no road at all. This point is the lip and
## the next is where the road starts again; the slope set here is the angle of the ramp.
@export_enum("Auto spline", "Straight", "Circular arc", "Bezier", "Gap") var segment_mode := 0
## Exact arc only: how far the road turns, in degrees. Positive turns left, negative right.
@export_range(-270.0, 270.0, 1.0) var arc_angle_deg := 90.0
## Drag handles only: pulls the road leaving this point. Offset in metres (world X, world Z).
@export var outgoing_handle := Vector2(0, -30)
## Drag handles only: pulls the road arriving at this point. Offset in metres (world X, world Z).
@export var incoming_handle := Vector2(0, 30)

## No road is built from here to the next point. Its shape and width stay as a guide for progress,
## gates and rivals, and machines drive on whatever you place there. Ignored on a Gap.
@export var open_ground := false

@export_group("V2 — elevation")
## Off: the slope here is worked out from the neighbouring heights. On: use grade_percent.
@export var custom_grade := false
## Slope at this point when custom_grade is on: metres climbed per 100 m. Negative goes down.
@export_range(-200.0, 200.0, 1.0, "or_less", "or_greater") var grade_percent := 0.0

func v2_properties() -> Array:
	var all := [segment_mode, arc_angle_deg, outgoing_handle, incoming_handle, custom_grade, grade_percent]
	# Only added when used, so every older track keeps its fingerprint and its ghosts.
	if is_open(): all.append("open_ground")
	if race_cue != 0: all.append(["cue",race_cue])
	return all

func is_open() -> bool:
	return open_ground and segment_mode != SHAPE_GAP
