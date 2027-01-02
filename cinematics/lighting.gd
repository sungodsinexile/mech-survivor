@tool
extends RefCounted
## One immutable starting look per shot. Scrubbing backwards and jumping to
## the last key must give the same result as playing every frame.
const ENV := {
	"ambient_color":"ambient_light_color", "ambient_energy":"ambient_light_energy",
	"mist_density":"volumetric_fog_density", "mist_color":"volumetric_fog_albedo",
	"exposure":"tonemap_exposure", "contrast":"adjustment_contrast"
}
const SKY := {"sky_top":"back_color_top","sky_horizon":"back_color_bottom"}
var light: DirectionalLight3D
var environment: Environment
var material: ShaderMaterial
var initial := {}

static func local_environment(source: Environment) -> Environment:
	# Keep noise textures shared. Only the writable resources need copies.
	var copy := source.duplicate() as Environment
	if source.sky:
		copy.sky = source.sky.duplicate()
		if source.sky.sky_material is ShaderMaterial:
			copy.sky.sky_material = source.sky.sky_material.duplicate()
	return copy

func capture(root: Node) -> void:
	for sun in root.find_children("*","DirectionalLight3D",true,false):
		if not sun.visible: continue
		light = sun
		initial.sun_color = light.light_color
		initial.sun_energy = light.light_energy
		initial.basis = light.basis.orthonormalized()
		break
	for world in root.find_children("*","WorldEnvironment",true,false):
		if not world.environment: continue
		environment = local_environment(world.environment)
		world.environment = environment
		for key in ENV: initial[key] = environment.get(ENV[key])
		if environment.sky: material = environment.sky.sky_material as ShaderMaterial
		if material and material.shader:
			for key in SKY:
				var color = material.get_shader_parameter(SKY[key])
				if color is Color: initial[key] = color
		break

# Only sample lighting properties. A skip must never fire an animation event,
# move an actor or run the rest of the reveal.
func sample(stage: Node, clip: Animation, time: float) -> void:
	var weight: float = clampf(_value(stage,clip,time,"lighting_mix"),0,1)
	if light:
		var start: Basis = initial.basis
		var yaw := atan2(start.z.x,start.z.z) + deg_to_rad(_value(stage,clip,time,"sun_turn"))
		var pitch := -deg_to_rad(_value(stage,clip,time,"sun_elevation"))
		var target := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)
		var pose := start.slerp(target,weight)
		if not light.basis.is_equal_approx(pose): light.basis = pose
		var tint: Color = initial.sun_color.lerp(_value(stage,clip,time,"sun_color"),weight)
		if light.light_color != tint: light.light_color = tint
		var energy := lerpf(initial.sun_energy,_value(stage,clip,time,"sun_energy"),weight)
		if not is_equal_approx(light.light_energy,energy): light.light_energy = energy
	if environment:
		for key in ENV:
			var next: Variant = lerp(initial[key],_value(stage,clip,time,key),weight)
			var current: Variant = environment.get(ENV[key])
			if next is float and is_equal_approx(current,next): continue
			if current!=next: environment.set(ENV[key],next)
		for key in SKY:
			if initial.has(key):
				var sky_color: Color = initial[key].lerp(_value(stage,clip,time,key),weight)
				if material.get_shader_parameter(SKY[key]) != sky_color:
					material.set_shader_parameter(SKY[key],sky_color)

static func _value(stage: Node, clip: Animation, time: float, key: String) -> Variant:
	if clip:
		var index := clip.find_track(NodePath(".:"+key),Animation.TYPE_VALUE)
		if index>=0 and clip.track_is_enabled(index) and clip.track_get_key_count(index)>0:
			return clip.value_track_interpolate(index,time)
	return stage.get(key)

static func restore(root: Node, data: TrackGeometry, station: float, include_current: bool) -> void:
	# Section entry only. Reconstruct successive looks without playing any cues.
	var moments: Array = [data.opening_moment]
	var cues := data.cutaways.duplicate()
	cues.merge(data.pursuit_moments)
	var ordered := cues.keys()
	ordered.sort_custom(func(a,b): return data.distance_from_start(a)<data.distance_from_start(b))
	for at in ordered:
		if is_equal_approx(at,station):
			if include_current: moments.append(cues[at])
		elif data.distance_from_start(at)<data.distance_from_start(station):
			moments.append(cues[at])
	for moment: RaceMoment in moments:
		if not moment or not moment.animate_lighting or not moment.cinematic: continue
		var stage := moment.cinematic.instantiate()
		var player := stage.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if player and player.has_animation("play") and "lighting_mix" in stage:
			var look = new()
			look.capture(root)
			var clip := player.get_animation("play")
			look.sample(stage,clip,clip.length)
		stage.free()
