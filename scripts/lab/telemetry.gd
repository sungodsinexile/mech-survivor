extends Node
## Read-only physics samples taken after RacerMech's physics tick.
const LIMIT := 36000
const HEADER := "time_s,speed_kmh,vx,vy,vz,heading_x,heading_y,heading_z,yaw_error_deg,divergence_deg,fuel_s,grounded,throttle,steer,brake,jump,drifting,jetting,spin_s,crashes,scrapes,hard_landings,x,y,z,armor_charge_s,boost_spent_s,impact_spent_s,fuel_regained_s,armor_regained_s,boost_held,boosting,yaw_requested_rad_s,yaw_applied_rad_s,grip_yaw_limit_rad_s,lateral_accel_m_s2,slide_speed_lost_m_s,side_input,side_active,side_cooldown_s,side_count,side_spent_s,contacts,shunt_contacts,last_contact_closing_m_s,last_contact_dv_x,last_contact_dv_y,last_contact_dv_z,peer_x,peer_y,peer_z,peer_vx,peer_vy,peer_vz,peer_energy,peer_armor,impact_recovery_s,melee_attempts,melee_hits,melee_spent,peer_impact_recovery_s,melee_presses,blade_attempts,blade_hits,blade_opportunities,blade_ready,melee_event,attack_ready_move,attack_ready_windows,attack_ready_seconds,vector_x,vector_y,hybrid_kick_remaining,hybrid_sustain_spent,road_load,road_gap_m,armor_overboost,armor_boost_spent,deaths,propulsion_active,propulsion_committed,propulsion_ready,energy_empty,reflex_hits,ranged_presses,ranged_shots,ranged_hits,ranged_spent,ranged_ready_windows,ranged_ready_seconds,ranged_lock_acquisitions,ranged_lateral_delta_v,slope_speed_gained_mps,slope_speed_lost_mps,landing_speed_retained_mps,floor_normal_y,grinding,grind_mounts,grind_station_m,grind_distance_m,grind_entry_speed_mps,grind_exit_speed_mps,grind_exit"
var player: RacerMech
var peer: RacerMech
var rows: Array[PackedStringArray] = []
var elapsed := 0.0
var propulsion_seconds := 0.0
var empty_seconds := 0.0
var peak := 0.0
var scenario := ""
var recording := false
var snapshot := {}
var previous_velocity := Vector3.ZERO
var sector_times: Array[float] = []
var missed_gates := 0
var flights: Array[Dictionary] = []   # measured by the jump wing


func _ready() -> void:
	process_physics_priority = 10


func _settings() -> Dictionary:
	var values := {}
	for prop in TuningStore.props(player.tuning):
		values[prop] = player.tuning.get(prop)
	var peer_values := {}
	if is_instance_valid(peer):
		for prop in TuningStore.props(peer.tuning):
			peer_values[prop] = peer.tuning.get(prop)
	return {"experiments": Game.experiment_snapshot(), "road_mode": Game.road_mode, "boost_input_mode": Game.boost_input_mode, "contact_mode": Game.contact_mode, "peer_tuning": peer_values, "frame": player.tuning.frame_id, "handling_mode": Game.handling_mode, "tuning": values, "active_recovery": player.active_recovery, "resource_mode": player.resource_mode, "boost_mode": player.boost_mode,
		"air_alignment_rate": player.air_alignment_rate, "camera_mode": player.rig.framing_mode, "camera_settings": Game.camera_settings.snapshot(),
		"physics_hz": Engine.physics_ticks_per_second, "charge_hud": Game.charge_hud, "contact_peer": peer.tuning.frame_id if is_instance_valid(peer) else ""}


func begin(label: String) -> void:
	rows.clear()
	sector_times.clear()
	missed_gates = 0
	previous_velocity = player.velocity
	elapsed = 0.0
	propulsion_seconds = 0.0
	empty_seconds = 0.0
	peak = player.kmh()
	scenario = label
	recording = false
	snapshot = _settings()


func tuning_changed() -> bool:
	return snapshot != _settings()


func yaw_error() -> float:
	var h := Vector3(player.heading.x, 0.0, player.heading.z)
	var v := Vector3(player.velocity.x, 0.0, player.velocity.z)
	return rad_to_deg(h.signed_angle_to(v, Vector3.UP)) if h.length() > 0.01 and v.length() > 0.5 else 0.0


func divergence() -> float:
	return rad_to_deg(player.heading.angle_to(player.velocity.normalized())) if player.speed() > 0.5 else 0.0


func _physics_process(dt: float) -> void:
	if not recording or rows.size() >= LIMIT:
		return
	elapsed += dt
	if player.propulsion_active_tick: propulsion_seconds += dt
	if player.fuel <= 0.0: empty_seconds += dt
	peak = maxf(peak, player.kmh())
	var v := player.velocity
	var h := player.heading
	var p := player.global_position
	var flat := Vector3(v.x, 0.0, v.z)
	var previous_flat := Vector3(previous_velocity.x, 0.0, previous_velocity.z)
	var lateral_accel := (flat - previous_flat).dot(previous_flat.normalized().cross(Vector3.UP)) / dt if previous_flat.length() > 1.0 else 0.0
	previous_velocity = v
	var row := PackedStringArray()
	for value in [elapsed,player.kmh(),v.x,v.y,v.z,h.x,h.y,h.z,yaw_error(),divergence(),player.fuel,int(player.grounded),player.throttle_in,player.steer_in,player.brake_in,int(player.jump_held),int(player.drifting),int(player.jetting),player.spin_t,player.crashes,player.scrapes,player.hard_landings,p.x,p.y,p.z,player.protection_charge(),player.boost_spent,player.impact_spent,player.fuel_regained,player.armor_regained,int(player.boost_held),int(player.boosting),player.yaw_requested,player.yaw_applied,player.grip_yaw_limit,lateral_accel,player.slide_speed_lost,player.side_in,int(player.side_remaining > 0.0 or player.hybrid_kick_remaining > 0.0),player.side_cd,player.side_count,player.side_spent,player.contact_hits,player.shunt_contacts,player.last_contact_closing,player.last_contact_delta_v.x,player.last_contact_delta_v.y,player.last_contact_delta_v.z]:
		row.append(str(value))
	if is_instance_valid(peer):
		for value in [peer.global_position.x,peer.global_position.y,peer.global_position.z,peer.velocity.x,peer.velocity.y,peer.velocity.z,peer.fuel,peer.protection_charge()]:
			row.append(str(value))
	else:
		for i in 8:
			row.append("")
	for value in [player.disruption_remaining, player.melee_attempts, player.melee_hits, player.melee_spent, str(peer.disruption_remaining) if is_instance_valid(peer) else "", player.melee_presses, player.blade_attempts, player.blade_hits, player.blade_opportunities, int(player.blade_ready), player.melee_event, player.attack_preview_move if player.ready_attack_target() != null else "", player.attack_ready_windows, player.attack_ready_seconds]:
		row.append(str(value))
	for value in [player.vector_in.x, player.vector_in.y, player.hybrid_kick_remaining, player.hybrid_sustain_spent, player.road_load, player.road_gap, int(player.armor_overboost), player.armor_boost_spent, player.deaths, int(player.propulsion_active_tick), int(player.propulsion_committed), int(player.can_begin_propulsion()), int(player.fuel <= 0.0), player.reflex_hits, player.ranged_presses, player.ranged_shots, player.ranged_hits, player.ranged_spent, player.ranged_ready_windows, player.ranged_ready_seconds, player.ranged_lock_acquisitions, player.ranged_lateral_delta_v, player.slope_speed_gained, player.slope_speed_lost, player.landing_speed_retained, player.floor_n.y, int(player.grinding()), player.grind_mounts, player.grind_station, player.grind_distance, player.grind_entry_speed, player.grind_exit_speed, player.grind_exit]:
		row.append(str(value))
	rows.append(row)


func summary() -> String:
	return "%.1f km/h | peak %.1f | yaw error %+.1f deg | fuel %.2f s | %s | %.1f s | %d samples%s" % [player.kmh(),peak,yaw_error(),player.fuel,"GRIND" if player.grinding() else ("GROUND" if player.grounded else "AIR"),elapsed,rows.size()," (FULL)" if rows.size() >= LIMIT else ""]


func resource_summary() -> String:
	return "%s | charge %.0f%% | armor %.0f%%\nSpent: thrust %.2f / impact %.2f | %s %s\nBoost duty %.0f%% | empty %.2fs | armor for boost %.2f" % [
		(player.resource_mode + " / " + player.boost_mode).to_upper(), 100.0 * player.fuel / player.tuning.fuel_max,
		100.0 * player.protection_charge() / player.tuning.armor_max,
		player.boost_spent, player.impact_spent, player.resource_event, player.boost_event, 100.0 * propulsion_seconds / maxf(elapsed, 0.001), empty_seconds, player.armor_boost_spent]


func export_csv() -> String:
	if rows.is_empty():
		return "No samples yet — drive a trial first."
	var root := "res://playtests/telemetry" if TuningStore.development_build() else "user://playtests/telemetry"
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	if err != OK:
		return "Telemetry export failed: cannot create " + root
	var stem := root.path_join("lab_%s_%s_%s") % [snapshot["frame"], str(int(Time.get_unix_time_from_system())), str(Time.get_ticks_msec())]
	var file := FileAccess.open(stem + ".csv", FileAccess.WRITE)
	if file == null:
		return "Telemetry export failed"
	file.store_line(HEADER)
	for row in rows:
		file.store_csv_line(row)
	file.close()
	var meta := FileAccess.open(stem + ".json", FileAccess.WRITE)
	if meta == null:
		return "CSV saved; metadata failed: " + stem
	meta.store_string(JSON.stringify({"scenario":scenario,"settings":snapshot,"sample_count":rows.size(),"duration_s":elapsed,"sector_times_s":sector_times,"missed_gates":missed_gates,"flights":flights}, "\t"))
	meta.close()
	return "Saved: " + ProjectSettings.globalize_path(stem + ".csv")
