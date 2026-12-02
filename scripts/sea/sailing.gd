extends RefCounted
## Metres, seconds, kilograms. Heading is clockwise from north; the bow is local -Z.

const KNOT := 0.514444
const RHO := 1025.0
const GRAVITY := 9.81
# Two swell trains and two local wind waves. Deep water dispersion is omega² = gk.
const WAVE_OMEGA := Vector4(TAU/12.8, TAU/8.6, TAU/5.4, TAU/3.1)
const WAVE_K := WAVE_OMEGA*WAVE_OMEGA/GRAVITY
const WAVE_SHARPNESS := Vector4(.045,.07,.12,.13)
const WAVE_PHASE := Vector4(.4,1.8,.6,2.3)

var wind_kn := 14.0
var wind_from := 288.0
var sheet := .47
var tiller := 0.0
var vane := true
var course := 208.0
var reef := 0
var sail_factor := 1.0
var steering_factor := 1.0
var vane_factor := 1.0
var engine := false
var held := false
var heaving_to := false
var target_wind := 14.0
var gustiness := .18
var wind_sample := 0.
var wind_noise := FastNoiseLite.new()
var true_wind_kn := 14.
var true_wind_from := 288.
var wind_sea_exposure := 1.
var swell_height := 1.1
var swell_from := 296.
var swell_heading := 0.
var chop_heading := 0.
var wave_x := Vector4.ZERO
var wave_z := Vector4.ZERO
var wave_phase := WAVE_PHASE
var wave_amplitude := Vector4.ZERO
var flat_ring:=false
var heading := 208.0
var speed := 1.55
var leeway := 0.0
var distance_nm := 0.0
var water_position := Vector2.ZERO
var elapsed := 0.0
var roll := 0.0
var pitch := 0.0
var heave := 0.0
var yaw_rate := 0.0
var roll_rate := 0.0
var pitch_rate := 0.0
var heave_rate := 0.0
var ideal_sheet := .45
var trim_quality := .9
var apparent_angle := 75.0
var apparent_speed := 14.0
var side_of_boom := 1.0
var actual_tiller := 0.0
var sail_area_unreefed:=48.5
var length_scale:=1.0
var beam_scale:=1.0
var boat_mass := 0.
var hull_speed := 0.
# Height of the loaded waterline above the Blender hull origin.
var load_waterline := 0.0
var wave_slope_response := 0.0
var center_of_mass_z := 0.0
# Effective inertia includes water accelerated with the hull. Its static weight
# is the weight of the volume displaced at its designed loaded waterline.
var effective_heave_mass:=0.
var dry_pitch_inertia:=0.
var dry_roll_inertia:=0.
var section_mean_surface:=0.
var section_surface_velocity:=0.
var pitch_inertia:=0.
var roll_inertia:=0.
var heave_damping:=0.
var pitch_damping:=0.
var roll_damping:=0.
var heave_form_drag:=0.
var pitch_form_drag:=0.
var roll_form_drag:=0.
# Most energetic newly immersing bow panel on each side this tick (port, starboard).
var bow_impact:=Vector2.ZERO
var bow_contact_port:=Vector3.ZERO
var bow_contact_starboard:=Vector3.ZERO
var depth_history_valid:=false
var hull_last_depth := PackedFloat32Array()
var jury_rig:=false
var furled:=false
var short_reef:=false
var spliced_halyard:=false
var cloth_load:=Vector3.ZERO
var effort_heights:=Vector3.ZERO
var hull_points := PackedVector3Array()
var hull_depth := PackedFloat32Array()
var faces := PackedInt32Array()
var projected_areas := PackedFloat32Array()
var shell_point_count := 0
var side_panel_count := 0
var keel_volumes := PackedFloat32Array()
var pressure_normals := PackedVector3Array()
var pressure_roll_arms := PackedVector3Array()
var pressure_pitch_arms := PackedVector3Array()
var main_force:=Vector2.ZERO
var jib_force:=Vector2.ZERO
var staysail_force:=Vector2.ZERO
var sail_roll_moment:=0.
var sail_yaw_moment:=0.
var wave_acceleration:=Vector2.ZERO
var hydrostatic_force:=0.
var hydrostatic_roll:=0.
var hydrostatic_pitch:=0.
var effective_sail_areas:=Vector3.ZERO
var is_cutter:=true
# The combined ballast, structure and voyage stores lie below the loaded line.
const CG_Y:=-.17
const KEEL_BOTTOM_Y:=-1.55
# The lower moulded strakes and sheer follow tools/blender_fleet.py, in Godot
# axes. The centimetre-scale decorative bands near the gunwale are merged.
const HULL_STATIONS := [
	Vector4(4.45,.81,.90,.06), Vector4(3.7,1.23,.80,-.38), Vector4(2.6,1.54,.73,-.62),
	Vector4(1.1,1.65,.71,-.82), Vector4(-.55,1.61,.74,-.89), Vector4(-1.95,1.43,.83,-.72),
	Vector4(-3.0,1.10,.95,-.41), Vector4(-3.88,.68,1.12,-.10), Vector4(-4.68,.12,1.28,.40),
	Vector4(-4.83,.035,1.32,.73)
]
const HALF_SECTION := 6
const SECTION_POINTS := HALF_SECTION * 2 + 1

func _init()->void:
	fit_hull("Meridian")
	wind_noise.frequency=.025
	wind_noise.fractal_octaves=3
	seed_weather()

func moor()->void:
	# Arrival relocates the vessel to the quay. Seed the new sheltered sea and
	# then allow ordinary, held-vessel buoyancy to respond on subsequent steps.
	seed_weather()
	heave=wave_at(water_position)-load_waterline
	pitch=0.
	roll=0.
	heave_rate=0.
	pitch_rate=0.
	roll_rate=0.
	yaw_rate=0.
	speed=0.
	leeway=0.
	bow_impact=Vector2.ZERO
	depth_history_valid=false
	section_surface_velocity=0.

func fit_hull(boat:String)->void:
	hull_points.clear()
	faces.clear()
	projected_areas.clear()
	pressure_normals.clear()
	pressure_roll_arms.clear()
	pressure_pitch_arms.clear()
	keel_volumes.clear()
	center_of_mass_z=0.
	depth_history_valid=false
	section_surface_velocity=0.
	bow_impact=Vector2.ZERO
	bow_contact_port=Vector3.ZERO
	bow_contact_starboard=Vector3.ZERO
	var petrel:=boat=="Pétrel"
	is_cutter=not petrel
	length_scale=(34. if petrel else 32.)*.3048/9.28
	beam_scale=1.025 if petrel else 1.0
	sail_area_unreefed=45.2 if petrel else 48.5
	# Carry the passage's existing wave displacement through a hull change.
	heave += load_waterline
	load_waterline = .19 if petrel else .21
	heave -= load_waterline
	# Deep-water orbital motion falls with exp(-k * depth). The first-order
	# surge/leeway response samples the middle of the immersed hull and keel.
	wave_slope_response=.54*exp(-WAVE_K.z*(load_waterline-KEEL_BOTTOM_Y)*.5)
	var bilge_depth:=.38 if petrel else .34
	var waterline_ends:=Vector2(INF,-INF)
	for station: Vector4 in HULL_STATIONS:
		var beam := station.y * beam_scale
		var sheer := station.z
		var keel := station.w * bilge_depth if station.w < 0. else station.w
		var radii := PackedFloat32Array([0.,.198,.383,.528,.616,.977,1.])
		var heights := PackedFloat32Array([keel,keel*.89,keel*.55,.005+keel*.04,.07+keel*.04,sheer-.216,sheer])
		for across in range(-HALF_SECTION, HALF_SECTION + 1):
			var band := absi(across)
			hull_points.append(Vector3(signi(across)*radii[band]*beam, heights[band], station.x*length_scale))
	for index in range(HULL_STATIONS.size()-1):
		var aft:=hull_points[index*SECTION_POINTS + HALF_SECTION]
		var fore:=hull_points[(index+1)*SECTION_POINTS + HALF_SECTION]
		if aft.y<=load_waterline and fore.y>load_waterline:
			var end:=lerpf(aft.z,fore.z,inverse_lerp(aft.y,fore.y,load_waterline))
			waterline_ends.x=minf(waterline_ends.x,end)
		if aft.y<=load_waterline:
			waterline_ends.y=maxf(waterline_ends.y,aft.z)
	hull_speed=1.34*sqrt((waterline_ends.y-waterline_ends.x)/.3048)*KNOT
	for station in HULL_STATIONS.size()-1:
		for j in SECTION_POINTS-1:
			var a := station*SECTION_POINTS+j
			var b := a+1
			var c := a+SECTION_POINTS
			var d := c+1
			if j<HALF_SECTION:
				_add_pressure_face(a,b,c)
				_add_pressure_face(b,d,c)
			else:
				_add_pressure_face(a,b,d)
				_add_pressure_face(a,d,c)
	side_panel_count=pressure_normals.size()
	for station in HULL_STATIONS.size()-1:
		# A breaking crest can bury the deck edge. Pressure on the deck closes
		# the hull volume instead of allowing an unbounded bottom-only lift.
		var a:=station*SECTION_POINTS
		var b:=a+SECTION_POINTS-1
		var c:=a+SECTION_POINTS
		var d:=b+SECTION_POINTS
		_add_pressure_face(a,c,d)
		_add_pressure_face(a,d,b)
	# Vertical stems contribute horizontal pressure and restoring moments when
	# inclined. Their projected area vanishes for an upright level hull.
	for station: int in [0,HULL_STATIONS.size()-1]:
		var base := station*SECTION_POINTS
		var rim := hull_points[base]
		var crown := hull_points.size()
		hull_points.append(Vector3(0.,rim.y,rim.z))
		for j in SECTION_POINTS-1:
			if station==0: _add_pressure_face(crown,base+j+1,base+j)
			else: _add_pressure_face(crown,base+j,base+j+1)
	shell_point_count=hull_points.size()
	_fit_keel()
	hull_depth.resize(hull_points.size())
	hull_last_depth.resize(hull_points.size())
	# At the design draft, weight and longitudinal centre of gravity are
	# obtained from exactly the same clipped pressure integral as at sea.
	for i in hull_points.size():
		hull_depth[i]=load_waterline-hull_points[i].y
	integrate_pressure(Basis.IDENTITY)
	boat_mass=hydrostatic_force/GRAVITY
	center_of_mass_z=-hydrostatic_pitch/hydrostatic_force
	integrate_pressure(Basis.IDENTITY)
	_fit_motion_inertia(HULL_STATIONS.size())

func _add_pressure_face(a:int,b:int,c:int)->void:
	var p:=hull_points[a]
	var q:=hull_points[b]
	var r:=hull_points[c]
	var normal:=(q-p).cross(r-p)*.5
	pressure_normals.append(normal)
	pressure_roll_arms.append(Vector3(p.x*normal.y-(p.y-CG_Y)*normal.x,q.x*normal.y-(q.y-CG_Y)*normal.x,r.x*normal.y-(r.y-CG_Y)*normal.x))
	pressure_pitch_arms.append(Vector3((p.y-CG_Y)*normal.z-p.z*normal.y,(q.y-CG_Y)*normal.z-q.z*normal.y,(r.y-CG_Y)*normal.z-r.z*normal.y))
	faces.append_array(PackedInt32Array([a,b,c]))
	projected_areas.append(normal.y)

func _fit_keel()->void:
	# The Blender keel is a tapered wedge which partly overlaps the bilge.
	# Sample only the outward projection so shared volume is counted once.
	const STRIPS:=8
	var aft:=2.85*length_scale
	var fore:=-2.05*length_scale
	var dz:=(aft-fore)/STRIPS
	for strip in STRIPS:
		var fraction:=(strip+.5)/STRIPS
		var z:=lerpf(aft,fore,fraction)
		var width:=lerpf(.28,.08,fraction)
		var bottom:=lerpf(KEEL_BOTTOM_Y,-.70,fraction)
		var top:=bottom+1.15
		for station in HULL_STATIONS.size()-1:
			var a:=station*SECTION_POINTS+HALF_SECTION
			var b:=a+SECTION_POINTS
			if z>hull_points[a].z or z<hull_points[b].z:continue
			var along:=inverse_lerp(hull_points[a].z,hull_points[b].z,z)
			var floor_y:=lerpf(hull_points[a].y,hull_points[b].y,along)
			var inner:=hull_points[a+1].lerp(hull_points[b+1],along)
			var average_shell:=lerpf(floor_y,inner.y,width*.25/inner.x)
			top=minf(top,average_shell)
			break
		hull_points.append(Vector3(0,bottom,z))
		hull_points.append(Vector3(0,top,z))
		keel_volumes.append(width*dz*(top-bottom))

func _waterplane_radius(station:int)->float:
	# Walk in from the sheer to find the outer waterline at the transom
	# and the narrow, rising forefoot, as well as the full midship sections.
	var root:=station*SECTION_POINTS+HALF_SECTION
	for j in range(HALF_SECTION-1,-1,-1):
		var inner:=hull_points[root+j]
		var outer:=hull_points[root+j+1]
		if inner.y<=load_waterline and outer.y>load_waterline:
			return lerpf(inner.x,outer.x,(load_waterline-inner.y)/(outer.y-inner.y))
	return 0.

func _fit_motion_inertia(stations:int)->void:
	var area:=0.
	var pitch_area_moment:=0.
	var roll_area_moment:=0.
	var pitch_cubic_moment:=0.
	var roll_cubic_moment:=0.
	effective_heave_mass=boat_mass
	dry_pitch_inertia=boat_mass*pow(2.40*length_scale,2.)
	dry_roll_inertia=boat_mass*pow(1.28*beam_scale,2.)
	pitch_inertia=dry_pitch_inertia
	roll_inertia=dry_roll_inertia
	for station in range(stations-1):
		var z0:=hull_points[station*SECTION_POINTS+HALF_SECTION].z
		var z1:=hull_points[(station+1)*SECTION_POINTS+HALF_SECTION].z
		var dz:=absf(z1-z0)
		var arm:=(z0+z1)*.5-center_of_mass_z
		var r:=(_waterplane_radius(station)+_waterplane_radius(station+1))*.5
		var strip_area:=2.*r*dz
		# Strip-theory estimate for a half-immersed cylinder. A pitching strip
		# also accelerates water ahead of and behind its longitudinal station.
		var added_mass:=.5*PI*RHO*r*r*dz
		var arm_squared:=arm*arm+dz*dz/12.
		effective_heave_mass+=.41*added_mass
		pitch_inertia+=1.35*added_mass*arm_squared
		roll_inertia+=.48*added_mass*r*r
		area+=strip_area
		pitch_area_moment+=strip_area*arm_squared
		roll_area_moment+=strip_area*r*r/3.
		pitch_cubic_moment+=strip_area*absf(arm)*arm_squared
		roll_cubic_moment+=strip_area*r*r*r*.25
	# Radiation damping scaled by each mode's hydrostatic stiffness and
	# effective mass. These are tuned hull coefficients, not measured RAOs.
	heave_damping=2.*.79*sqrt(RHO*GRAVITY*area*effective_heave_mass)
	pitch_damping=2.*1.55*sqrt(RHO*GRAVITY*pitch_area_moment*pitch_inertia)
	roll_damping=2.*.95*sqrt(RHO*GRAVITY*roll_area_moment*roll_inertia)
	heave_form_drag=.32*RHO*area
	pitch_form_drag=.32*RHO*pitch_cubic_moment
	roll_form_drag=.45*RHO*roll_cubic_moment

## Integrate linear hydrostatic pressure over the wet part of one triangle.
## A clipped-off triangular corner's area scales with both edge fractions.
func _wet_mean(a:float,b:float,c:float)->float:
	var weights:=_pressure_weights(a,b,c)
	return weights.x+weights.y+weights.z

## The barycentric first moments integrate pressure and its actual point of
## application, including a triangular corner clipped by the water surface.
func _pressure_weights(a:float,b:float,c:float)->Vector3:
	if maxf(a,maxf(b,c))<=0.:return Vector3.ZERO
	var total:=a+b+c
	var full:=Vector3(total+a,total+b,total+c)/12.
	if minf(a,minf(b,c))>=0.:return full
	var corner:=0
	var one_wet:=(int(a>0.)+int(b>0.)+int(c>0.))==1
	var depth:=Vector3(a,b,c)
	if (b>0.)==one_wet and b!=0.:corner=1
	elif (c>0.)==one_wet and c!=0.:corner=2
	var left:=(corner+1)%3
	var right:=(corner+2)%3
	var d:=depth[corner]
	var u:=d/(d-depth[left])
	var v:=d/(d-depth[right])
	var weight:=d*u*v/3.
	var clipped:=Vector3.ZERO
	clipped[left]=weight*u*.25
	clipped[right]=weight*v*.25
	clipped[corner]=weight-clipped[left]-clipped[right]
	return clipped if one_wet else full-clipped

func _weather_amplitudes() -> Vector4:
	# Convert each sea's target significant height to two independent amplitudes.
	# Longer wind waves carry more of the energy as the breeze builds.
	var wind_height:=.0033*target_wind*target_wind*wind_sea_exposure
	var wind_mix:=lerpf(.47,.91,smoothstep(7.,31.,target_wind))
	return Vector4(.86*swell_height,.51*swell_height,wind_height*wind_mix,
		wind_height*sqrt(1.-wind_mix*wind_mix))/sqrt(8.)

func seed_weather() -> void:
	wind_kn=target_wind
	true_wind_kn=target_wind
	true_wind_from=wind_from
	swell_heading=deg_to_rad(swell_from)
	chop_heading=deg_to_rad(wind_from)
	wave_amplitude=_weather_amplitudes()
	_point_wave_trains()

func _point_wave_trains() -> void:
	# Directions refer to where a train comes from. Preserve its phase at the
	# hull when slowly rotating the wave vectors as the weather changes.
	var bearings:=Vector4(swell_heading-.12,swell_heading+.27,chop_heading-.18,chop_heading+.34)
	var next_x:=Vector4(-sin(bearings.x),-sin(bearings.y),-sin(bearings.z),-sin(bearings.w))
	var next_z:=Vector4(cos(bearings.x),cos(bearings.y),cos(bearings.z),cos(bearings.w))
	wave_phase+=((wave_x-next_x)*water_position.x+(wave_z-next_z)*water_position.y)*WAVE_K
	wave_x=next_x
	wave_z=next_z

func _advance_weather(dt:float) -> void:
	wind_kn=lerpf(wind_kn,target_wind,1.-exp(-dt*.23))
	var gust:=wind_noise.get_noise_2d(elapsed*4.1,wind_sample+71.)
	true_wind_kn=wind_kn*(1.+gustiness*(gust*.64+pow(maxf(0.,gust),2.)*1.6))
	var shift:=wind_noise.get_noise_2d(elapsed*1.7,wind_sample+405.)
	var incoming:=wind_from+shift*(5.+gustiness*21.)
	true_wind_from=fposmod(rad_to_deg(lerp_angle(deg_to_rad(true_wind_from),deg_to_rad(incoming),1.-exp(-dt*.9))),360.)
	var target:=_weather_amplitudes()
	var swell_blend:=1.-exp(-dt*.036)
	var wind_blend:=1.-exp(-dt*.067)
	if target.is_zero_approx():
		swell_blend=1.-exp(-dt*.55)
		wind_blend=swell_blend
	wave_amplitude+= (target-wave_amplitude)*Vector4(swell_blend,swell_blend,wind_blend,wind_blend)
	swell_heading=lerp_angle(swell_heading,deg_to_rad(swell_from),1.-exp(-dt*.026))
	chop_heading=lerp_angle(chop_heading,deg_to_rad(wind_from),1.-exp(-dt*.042))
	_point_wave_trains()

func wave_at(p: Vector2) -> float:
	var phase:=(wave_x*p.x+wave_z*p.y)*WAVE_K-WAVE_OMEGA*elapsed+wave_phase
	var sn:=Vector4(sin(phase.x),sin(phase.y),sin(phase.z),sin(phase.w))
	var amplitude:=wave_amplitude
	var radius:=p.distance_to(water_position)
	if radius>15.8:
		var footprint:=maxf(.28,radius*.039)
		for band in 4:amplitude[band]*=1.-smoothstep(.74,2.7,WAVE_K[band]*footprint)
	var wave:=amplitude.dot(sn+WAVE_SHARPNESS*(2.*sn*sn-Vector4.ONE))
	return wave*lerpf(.035,1.,smoothstep(42.,66.,radius)) if flat_ring else wave

func _foil_coefficients(attack: float) -> Vector2:
	# Smooth separation above ~20 degrees, curved-plate lift in the stall.
	var attached := 1.0-smoothstep(.30,.68,absf(attack))
	var lift := lerpf(1.04*sin(2.0*attack),clampf(4.6*attack,-1.4,1.4),attached)
	return Vector2(lift,.045+.09*lift*lift+1.28*sin(attack)*sin(attack))

## Per-sail force in hull coordinates (forward, starboard). The three centers
## have different height, twist, sheeting angle and longitudinal lever arm.
func _sail_force(awa:float,wind_mps:float,area:float,boom:float,twist:float,height:float)->Vector2:
	var exposure:=pow(maxf(1.,height)/4.,.105)
	var incidence:=clampf(absf(awa)-boom-twist,0.,PI)
	var coefficients:=_foil_coefficients(incidence)
	var q:=.5*1.225*wind_mps*wind_mps*exposure*exposure*area
	var luff:=smoothstep(.11,.36,absf(awa))
	var longitudinal:=coefficients.x*sin(absf(awa))-coefficients.y*cos(awa)
	var lateral:=-signf(awa)*(coefficients.x*cos(awa)+coefficients.y*sin(absf(awa)))
	return Vector2(longitudinal,lateral)*q*luff

func main_hoist()->float:
	if jury_rig:return .35
	return pow(.78,maxi(reef,int(short_reef)))*(.94 if spliced_halyard else 1.)

func main_chord()->float:
	if jury_rig:return 1.
	return pow(.795,maxi(reef,int(short_reef)))

func jib_hoist()->float:
	return .34 if jury_rig else 1.

func _cloth_pressure(force:Vector2,area:float)->float:
	if area<.0001:return 0.
	return clampf(force.length()/(area*62.),0.,1.4)

func _load_sails(awa:float,wind_mps:float)->Vector2:
	var main_area:=sail_area_unreefed*(.445 if is_cutter else .51)
	var jib_area:=sail_area_unreefed*(.365 if is_cutter else .49)
	var stay_area:=sail_area_unreefed-main_area-jib_area if is_cutter else 0.
	# First reef lowers the mainsail's center of effort; the headsails retain
	# their full luff unless the permanent sail plan has lost drive.
	var main_height_scale:=main_hoist()
	var jib_height_scale:=jib_hoist()
	effective_sail_areas=Vector3(main_area*main_chord()*main_height_scale,jib_area*jib_height_scale,0. if jury_rig else stay_area)*sail_factor
	if furled:effective_sail_areas=Vector3.ZERO
	var main_height:=2.31+2.75*main_height_scale
	var jib_height:=1.35+((4.42 if is_cutter else 4.16)-1.35)*jib_height_scale
	var stay_height:=3.35
	effort_heights=Vector3(main_height,jib_height,0. if jury_rig or not is_cutter else stay_height)
	main_force=_sail_force(awa,wind_mps,effective_sail_areas.x,.052+sheet*1.22,.045+sheet*.10,main_height)
	jib_force=_sail_force(awa,wind_mps,effective_sail_areas.y,.076+sheet*1.29,.075+sheet*.075,jib_height)
	staysail_force=_sail_force(awa,wind_mps,effective_sail_areas.z,.061+sheet*1.12,.068,stay_height)
	var lateral_heights:=Vector3(main_height-CG_Y,jib_height-CG_Y,stay_height-CG_Y)
	sail_roll_moment=-Vector3(main_force.y,jib_force.y,staysail_force.y).dot(lateral_heights)
	# CE distances from the lateral resistance center (+forward).
	sail_yaw_moment=main_force.y*(-1.40)+jib_force.y*1.56+staysail_force.y*.68
	cloth_load=Vector3(_cloth_pressure(main_force,effective_sail_areas.x),_cloth_pressure(jib_force,effective_sail_areas.y),_cloth_pressure(staysail_force,effective_sail_areas.z))
	return main_force+jib_force+staysail_force

func tick(dt: float) -> void:
	elapsed += dt
	_advance_weather(dt)
	var angle := deg_to_rad(heading)
	var ahead := Vector2(sin(angle),-cos(angle))
	var starboard := Vector2(cos(angle),sin(angle))
	var velocity := ahead*speed+starboard*leeway
	var air_from := deg_to_rad(true_wind_from)
	var wind_velocity := Vector2(-sin(air_from),cos(air_from))*true_wind_kn*KNOT
	var relative_air := wind_velocity-velocity
	var apparent := Vector2(-relative_air.dot(ahead),-relative_air.dot(starboard))
	var awa := atan2(apparent.y,apparent.x)
	apparent_angle = rad_to_deg(awa)
	apparent_speed = apparent.length()/KNOT
	var side := signf(awa)
	if absf(apparent_angle)>8.0: side_of_boom=-side
	ideal_sheet = clampf((absf(awa)*.55-.16-.052)/1.22,0,1)
	var upright:=cos(roll)
	var heel:=sin(roll)
	var wind_on_sails:=Vector2(apparent.x,apparent.y*upright).length()
	var wind_force:=_load_sails(awa,wind_on_sails)
	var drive:=wind_force.x
	var side_force:=wind_force.y*upright
	sail_roll_moment*=upright
	trim_quality = clampf(1.0-absf(sheet-ideal_sheet)*1.55,0.,1.)*smoothstep(.11,.36,absf(awa))
	var water_speed:=absf(speed)
	var speed_ratio:=water_speed/hull_speed
	var water_load:=.5*RHO*(speed*speed+leeway*leeway)
	var keel_attack := atan2(leeway*upright,water_speed+.25)
	var keel := _foil_coefficients(keel_attack)
	var keel_force := -water_load*2.15*keel.x*upright
	leeway += ((side_force+keel_force-900.*leeway*absf(leeway)-400.*leeway)/boat_mass+wave_acceleration.y)*dt
	leeway = clampf(leeway,-2.4,2.4)
	var course_error := wrapf(course-heading,-180.0,180.0)
	if vane and absf(tiller)<.055:
		actual_tiller = clampf(course_error*.053-yaw_rate*.16,-.9,.9)*vane_factor
	else:
		actual_tiller = tiller
	var rudder_attack := deg_to_rad(actual_tiller*34.)-keel_attack*.2
	var rudder := _foil_coefficients(rudder_attack)
	# Wave-making resistance climbs sharply near waterline speed. Foil drag
	# grows as the keel and rudder work harder to resist leeway and helm.
	var wave_drag:=1100.*pow(maxf(0.,speed_ratio-.70)/.30,3.)
	wave_drag+=3700.*pow(maxf(0.,speed_ratio-.92)/.18,2.)
	var hull_drag:=(115.+75.*water_speed)*water_speed*(1.+.48*heel*heel)
	var foil_drag:=water_load*(.29*keel.x*keel.x+.39*maxf(0.,rudder.y-.045))
	var motor := 810.0 if engine else 0.0
	if heaving_to: drive *= .10
	speed += ((drive+motor-signf(speed)*(hull_drag+wave_drag+foil_drag))/boat_mass+wave_acceleration.x)*dt
	speed = clampf(speed,-.38,6.8)
	var steer := rudder.x*speed*water_speed*2.8*steering_factor*upright
	var weather_helm:=2.3*heel*speed*water_speed
	yaw_rate += (steer+rad_to_deg(sail_yaw_moment/(boat_mass*6.15))+weather_helm-(1.+.21*water_speed)*yaw_rate)*dt
	if held:
		speed *= exp(-dt*1.8)
		leeway *= exp(-dt*2)
		yaw_rate *= exp(-dt*2)
	heading = fposmod(heading + yaw_rate*dt,360.)
	var motion := (ahead*speed+starboard*leeway)*dt
	water_position += motion
	distance_nm += motion.length()/1852.
	_buoyancy(dt)

func hull_basis()->Basis:
	return Basis.from_euler(Vector3(pitch,-deg_to_rad(heading),roll),EULER_ORDER_YXZ)

func _buoyancy(dt:float)->void:
	var orientation:=hull_basis()
	for i in range(hull_points.size()):
		var p:=orientation*hull_points[i]
		hull_last_depth[i]=hull_depth[i]
		hull_depth[i]=wave_at(water_position+Vector2(p.x,p.z))-(heave+p.y)
	integrate_pressure(orientation)
	# First-order horizontal pressure-gradient response. Attenuation over the
	# laden hull moderates the short chop that drives a floating surface tracer.
	var heading_angle:=deg_to_rad(heading)
	var ahead:=Vector2(sin(heading_angle),-cos(heading_angle))
	var right:=Vector2(cos(heading_angle),sin(heading_angle))
	var fore:=wave_at(water_position+ahead*3.5)
	var aft:=wave_at(water_position-ahead*3.5)
	var port:=wave_at(water_position-right*1.35)
	var starboard:=wave_at(water_position+right*1.35)
	var encountered_surface:=(fore+aft+port+starboard)*.25
	if depth_history_valid:
		var change:=(encountered_surface-section_mean_surface)/dt
		section_surface_velocity=lerpf(section_surface_velocity,change,1.-exp(-dt*6.))
	section_mean_surface=encountered_surface
	wave_acceleration=Vector2((aft-fore)/7.,(port-starboard)/2.7)*GRAVITY*wave_slope_response
	if held:wave_acceleration=Vector2.ZERO
	var force:=hydrostatic_force
	var torque_roll:=hydrostatic_roll
	var torque_pitch:=hydrostatic_pitch
	var bow_drag:=0.
	bow_impact=Vector2.ZERO
	if depth_history_valid:
		for i in side_panel_count:
			var a:=faces[i*3]
			var b:=faces[i*3+1]
			var c:=faces[i*3+2]
			var wet_now:=(hull_depth[a]+hull_depth[b]+hull_depth[c])/3.
			var wet_before:=(hull_last_depth[a]+hull_last_depth[b]+hull_last_depth[c])/3.
			if wet_now<=0. or wet_before>=.085:continue
			var entry_rate:=clampf((wet_now-wet_before)/dt-.40,0.,3.5)
			if entry_rate<=0.:continue
			# Entry loading fades as the panel becomes fully wetted; hydrostatic
			# pressure has already been counted over the clipped triangle.
			var loading:=1.-smoothstep(0.,.085,wet_before)
			var impact_load:=.5*RHO*projected_areas[i]*entry_rate*entry_rate*loading
			force+=impact_load
			var center:=(hull_points[a]+hull_points[b]+hull_points[c])/3.
			torque_roll+=center.x*impact_load
			torque_pitch-=(center.z-center_of_mass_z)*impact_load
			if not held and center.z< -2.18*length_scale:
				# The forward-facing part of an entering panel pushes aft as it
				# takes the wave. This gives steep head seas a speed cost.
				bow_drag+=.5*RHO*maxf(0.,pressure_normals[i].z)*entry_rate*entry_rate*loading
				if minf(hull_depth[a],minf(hull_depth[b],hull_depth[c]))<=0.:
					_record_bow_entry(a,b,c,center.x,smoothstep(.06,2.0,entry_rate)*loading)
	wave_acceleration.x-=bow_drag/boat_mass*smoothstep(.35,1.6,speed)
	depth_history_valid=true
	# As the hull emerges it sheds entrained water. An airborne hull falls at
	# g with its dry inertia and sees no fluid damping until it meets water.
	var weight:=boat_mass*GRAVITY
	var immersion:=smoothstep(0.,.91,maxf(0.,hydrostatic_force)/weight)
	var heave_mass_now:=lerpf(boat_mass,effective_heave_mass,immersion)
	var pitch_mass_now:=lerpf(dry_pitch_inertia,pitch_inertia,immersion)
	var roll_mass_now:=lerpf(dry_roll_inertia,roll_inertia,immersion)
	# Heave drag partly follows the sampled orbital water motion. Radiation
	# damps hull velocity; viscous drag responds to relative entry velocity.
	var heave_relative:=heave_rate-section_surface_velocity
	var heave_resistance:=immersion*(heave_damping*(heave_rate-.34*section_surface_velocity)+heave_form_drag*heave_relative*absf(heave_relative))
	var roll_resistance:=immersion*roll_rate*(roll_damping+roll_form_drag*absf(roll_rate))
	var pitch_resistance:=immersion*pitch_rate*(pitch_damping+pitch_form_drag*absf(pitch_rate))
	heave_rate+=(force-weight-heave_resistance)/heave_mass_now*dt
	roll_rate+=(torque_roll+sail_roll_moment-roll_resistance)/roll_mass_now*dt
	pitch_rate+=(torque_pitch-pitch_resistance)/pitch_mass_now*dt
	heave += heave_rate*dt
	roll=clampf(roll+roll_rate*dt,-.79,.79)
	pitch=clampf(pitch+pitch_rate*dt,-.48,.48)
	if held:
		roll = lerpf(roll,0,1.0-exp(-dt*6))
		pitch = lerpf(pitch,0,1.0-exp(-dt*6))
		roll_rate *= exp(-dt*4)
		pitch_rate *= exp(-dt*4)

func _record_bow_entry(a:int,b:int,c:int,side:float,strength:float)->void:
	var port:=side<0.
	if strength<=(bow_impact.x if port else bow_impact.y):return
	# A newly wetted, still straddling triangle has two waterline crossings.
	# Interpolate the same signed sample depths that supplied its impact load.
	var indices:=Vector3i(a,b,c)
	var contact:=Vector3.ZERO
	var hits:=0
	for edge in 3:
		var i:=indices[edge]
		var j:=indices[(edge+1)%3]
		var di:=hull_depth[i]
		var dj:=hull_depth[j]
		if (di>0.)==(dj>0.):continue
		contact+=hull_points[i].lerp(hull_points[j],di/(di-dj))
		hits+=1
	if hits<2:return
	contact/=hits
	if port:
		bow_impact.x=strength
		bow_contact_port=contact
	else:
		bow_impact.y=strength
		bow_contact_starboard=contact

func integrate_pressure(orientation:Basis)->void:
	# Sum the inward normal forces on each clipped triangle. Project the
	# result into world-up for heave; retain body-space moments for roll/pitch.
	var world_up_in_body:=Vector3(orientation.x.y,orientation.y.y,orientation.z.y)
	var normal_resultant:=Vector3.ZERO
	var roll_moment:=0.
	var pitch_moment:=0.
	for i in range(pressure_normals.size()):
		var at:=i*3
		var loads:=_pressure_weights(hull_depth[faces[at]],hull_depth[faces[at+1]],hull_depth[faces[at+2]])
		normal_resultant+=pressure_normals[i]*(loads.x+loads.y+loads.z)
		roll_moment+=pressure_roll_arms[i].dot(loads)
		pitch_moment+=pressure_pitch_arms[i].dot(loads)
	hydrostatic_force=RHO*GRAVITY*world_up_in_body.dot(normal_resultant)
	hydrostatic_roll=RHO*GRAVITY*roll_moment
	hydrostatic_pitch=RHO*GRAVITY*(pitch_moment+center_of_mass_z*normal_resultant.y)
	# The narrow appendage's displaced volume supplies world-up buoyancy at
	# its submerged centroid, including when only part of it remains wet.
	for i in keel_volumes.size():
		var base:=shell_point_count+i*2
		var bottom_depth:=hull_depth[base]
		if bottom_depth<=0.:continue
		var wet:=clampf(bottom_depth/maxf(.001,bottom_depth-hull_depth[base+1]),0.,1.)
		var arm:=hull_points[base].lerp(hull_points[base+1],.5*wet)-Vector3(0,CG_Y,center_of_mass_z)
		var lift:=RHO*GRAVITY*keel_volumes[i]*wet
		var torque:=arm.cross(world_up_in_body)*lift
		hydrostatic_force+=lift
		hydrostatic_roll+=torque.z
		hydrostatic_pitch+=torque.x
