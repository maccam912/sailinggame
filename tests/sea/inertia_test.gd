extends SceneTree

const Sailing := preload("res://scripts/sea/sailing.gd")
const DT := 1. / 60.
# Course, wind from, true wind in knots, sheet, reef, warmup and measured seconds.
const TRIALS := {
	"preview": [302.,22.,16.,.35,0,6,8],
	"reach": [225.,313.,15.,.42,0,20,70],
	"head seas": [343.,71.,22.,.35,0,20,70],
	"gale": [190.,310.,32.,.52,1,20,70],
	"flat": [225.,313.,15.,.42,0,50,50]
}
# Measured before the added-mass change, running the same deterministic game
# inputs and physics clock. Each vector is RMS/peak angle then RMS/peak rate.
const PREVIOUS := {
	"Meridian": {"preview":Vector4(5.52,10.11,13.86,26.77), "reach":Vector4(6.18,14.94,16.90,35.47),
		"head seas":Vector4(6.12,13.38,13.78,36.20), "gale":Vector4(13.22,27.50,21.54,58.58)},
	"Pétrel": {"preview":Vector4(5.43,9.79,13.42,27.49), "reach":Vector4(6.12,15.32,16.73,35.60),
		"head seas":Vector4(6.01,13.51,13.71,35.89), "gale":Vector4(12.99,27.50,23.16,55.59)}
}
var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1

func _initialize() -> void:
	for boat: String in PREVIOUS:
		check_equilibrium(boat)
		for trial: String in TRIALS:
			run_sea_trial(boat, trial)
	if failures == 0:
		print("PASS — hull inertia, pitch amplitude and rate, water contact, helm, sail heel and per-side bow entry")
	quit(failures)

func check_equilibrium(boat: String) -> void:
	var sim := Sailing.new()
	var cutter_inertia := sim.pitch_inertia
	sim.fit_hull(boat)
	check(sim.effective_heave_mass > sim.boat_mass and sim.pitch_inertia > sim.dry_pitch_inertia and sim.roll_inertia > sim.dry_roll_inertia, boat + " accelerates a finite added water mass.")
	if boat == "Pétrel":
		check(sim.pitch_inertia > cutter_inertia, "Longer Pétrel has greater pitch inertia.")
	sim.wind_sea_exposure = 0.
	sim.swell_height = 0.
	sim.seed_weather()
	sim.heave = 2.6
	sim.elapsed = 127.
	sim._buoyancy(DT)
	check(is_equal_approx(sim.heave_rate, -Sailing.GRAVITY * DT), boat + " in air accelerates under gravity.")
	check(sim.bow_impact == Vector2.ZERO, boat + " starts silently before depth history exists.")
	for step in 1800:
		sim._buoyancy(DT)
	check(absf(sim.heave + sim.load_waterline) < .01 and absf(sim.pitch) < .006 and absf(sim.roll) < .006, boat + " recovers its designed draft and trim after a drop.")
	sim.bow_impact = Vector2.ONE
	sim.fit_hull(boat)
	check(not sim.depth_history_valid and sim.bow_impact == Vector2.ZERO, boat + " swap clears bow entry history.")
	sim.swell_height = 2.4
	sim.seed_weather()
	sim._buoyancy(DT)
	check(sim.bow_impact == Vector2.ZERO, boat + " swap cannot trigger a first-frame splash at an old passage time.")
	sim.held = true
	var held_peak := 0.
	for step in 500:
		sim.elapsed += DT
		sim._buoyancy(DT)
		held_peak = maxf(held_peak, maxf(sim.bow_impact.x, sim.bow_impact.y))
	check(held_peak == 0., boat + " suppresses passage spray when held.")

func run_sea_trial(boat: String, trial: String) -> void:
	var config: Array = TRIALS[trial]
	var sim := Sailing.new()
	sim.fit_hull(boat)
	sim.heading = config[0]
	sim.course = config[0]
	sim.wind_from = config[1]
	sim.target_wind = config[2]
	sim.sheet = config[3]
	sim.reef = config[4]
	sim.swell_height = 3.1 if trial == "gale" else (2.8 if trial == "head seas" else 1.45)
	sim.swell_from = sim.course if trial == "head seas" else 310.
	if trial == "flat":
		sim.wind_sea_exposure = 0.
		sim.swell_height = 0.
	sim.seed_weather()
	var warmup := int(config[5]) * 60
	var count := int(config[6]) * 60
	var angle_sq := 0.
	var rate_sq := 0.
	var max_angle := 0.
	var max_rate := 0.
	var heel_sum := 0.
	var speed_sum := 0.
	var heading_error := 0.
	var dry := 0
	var hits := Vector2i.ZERO
	var malformed_contacts := 0
	var max_surface_error := 0.
	for step in warmup + count:
		var prior_heave := sim.heave
		var prior_pitch := sim.pitch
		var prior_roll := sim.roll
		sim.tick(DT)
		if step < warmup:
			continue
		var angle := rad_to_deg(sim.pitch)
		var rate := rad_to_deg(sim.pitch_rate)
		angle_sq += angle * angle
		rate_sq += rate * rate
		max_angle = maxf(max_angle, absf(angle))
		max_rate = maxf(max_rate, absf(rate))
		heel_sum += rad_to_deg(sim.roll)
		speed_sum += sim.speed / Sailing.KNOT
		heading_error = maxf(heading_error, absf(wrapf(sim.heading - sim.course, -180., 180.)))
		var wet := false
		for i in sim.shell_point_count:
			if sim.hull_depth[i] > 0.:
				wet = true
				break
		if not wet:
			dry += 1
		for side in 2:
			var strength := sim.bow_impact[side]
			if strength < 0. or strength > 1.:
				malformed_contacts += 1
			if strength <= .04:
				continue
			hits[side] += 1
			var point := sim.bow_contact_port if side == 0 else sim.bow_contact_starboard
			var side_sign := -1. if side == 0 else 1.
			if not point.is_finite() or point.x * side_sign <= 0. or point.z > -1.9:
				malformed_contacts += 1
			# Depths were sampled after navigation, immediately before integrating
			# this step's pitch, roll and heave. Use that same hull pose.
			var basis := Basis.from_euler(Vector3(prior_pitch,-deg_to_rad(sim.heading),prior_roll), EULER_ORDER_YXZ)
			var offset := basis * point
			var water := sim.wave_at(sim.water_position + Vector2(offset.x, offset.z))
			max_surface_error = maxf(max_surface_error, absf(water - prior_heave - offset.y))
	var rms := sqrt(angle_sq / count)
	var rms_rate := sqrt(rate_sq / count)
	var label := boat + " " + trial
	print("%s: pitch %.2f / %.2f° RMS / peak, rate %.2f / %.2f°/s, heading error %.1f°, dry %d/%d, bow %s, surface error %.3fm" % [label,rms,max_angle,rms_rate,max_rate,heading_error,dry,count,hits,max_surface_error])
	check(heading_error < 4., label + " holds the reference heading against weather helm.")
	check(malformed_contacts == 0 and max_surface_error < .10, label + " contacts stay on the correct bow panel at the waterline.")
	if trial == "flat":
		print("%s: mean heel %.2f°, speed %.2f kt" % [label,heel_sum / count,speed_sum / count])
		check(heel_sum / count > 4. and heel_sum / count < 16. and absf(speed_sum / count - sim.hull_speed / Sailing.KNOT) < 1., label + " settles at a plausible reaching heel and speed.")
		check(rms_rate < .2 and hits == Vector2i.ZERO and dry == 0, label + " does not generate chop or spray.")
		return
	var baseline: Vector4 = PREVIOUS[boat][trial]
	var angle_fraction := .97 if trial == "gale" else .70
	check(rms < angle_fraction * baseline.x and max_angle < angle_fraction * baseline.y, label + " pitch excursions exceed the inertia budget.")
	check(rms_rate < .50 * baseline.z and max_rate < .60 * baseline.w, label + " pitch changes too quickly.")
	check(dry < count * .007, label + " should stay in contact with the sea.")
	if trial == "gale":
		check(rms > 3. and max_angle > 7., label + " retains substantial motion in storm swell.")
