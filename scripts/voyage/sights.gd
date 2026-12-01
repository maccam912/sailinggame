extends RefCounted

# Compact almanac for the 1998 race. Solar elements and equatorial-to-horizon
# transformation follow https://aa.usno.navy.mil/faq/sun_approx and
# https://aa.usno.navy.mil/faq/alt_az . The ship's watch reads local apparent
# solar time, so noon means meridian passage wherever the hull happens to be.
const FIRST_MIDNIGHT := 899251200
const J2000_UNIX := 946728000
# Bright navigational stars; rounded ICRS J2000 catalog coordinates (degrees).
# Source: CDS SIMBAD. Epoch precession over the two-year interval is small
# compared with a small-boat sight; the same coordinates are used in reduction.
const STARS := [
	["Sirius",101.2872,-16.7161],["Canopus",95.9879,-52.6957],["Arcturus",213.9153,19.1824],
	["Vega",279.2347,38.7837],["Capella",79.1723,45.9979],["Rigel",78.6345,-8.2016],
	["Procyon",114.8255,5.2250],["Achernar",24.4285,-57.2368],["Betelgeuse",88.7929,7.4071],
	["Hadar",210.9559,-60.3730],["Altair",297.6958,8.8683],["Acrux",186.6496,-63.0991],
	["Aldebaran",68.9802,16.5093],["Spica",201.2983,-11.1613],["Antares",247.3519,-26.4320],
	["Pollux",116.3289,28.0262],["Fomalhaut",344.4128,-29.6222],["Deneb",310.3580,45.2803],
	["Regulus",152.0930,11.9672],["Alnair",332.0583,-46.9609],["Dubhe",165.9319,61.7510],
	["Hamal",31.7934,23.4624],["Alphard",141.8968,-8.6586],["Rasalhague",263.7336,12.5600]
]

static func _sun(unix_time:float) -> Dictionary:
	var days := (unix_time-J2000_UNIX)/86400.0
	var anomaly := deg_to_rad(fposmod(357.529+0.98560028*days,360.0))
	var mean_lon := fposmod(280.459+0.98564736*days,360.0)
	var lon := deg_to_rad(mean_lon+1.915*sin(anomaly)+0.020*sin(2.0*anomaly))
	var tilt := deg_to_rad(23.439-0.00000036*days)
	var ra := fposmod(rad_to_deg(atan2(cos(tilt)*sin(lon),cos(lon))),360.0)
	var radius := 1.00014-0.01671*cos(anomaly)-0.00014*cos(2.0*anomaly)
	return {"body":"Sun","ra":ra,"dec":rad_to_deg(asin(sin(tilt)*sin(lon))),
		"eot":wrapf(mean_lon-ra,-180,180)/15.0,"sd":0.2666/radius}

static func _utc(day:int,local_hour:float,lon:float) -> float:
	var mean_time := FIRST_MIDNIGHT+(day-1)*86400+(local_hour-lon/15.0)*3600.0
	var rough := _sun(mean_time)
	return mean_time-float(_sun(mean_time-rough.eot*3600.0).eot)*3600.0

static func _sidereal(utc:float) -> float:
	var days := (utc-J2000_UNIX)/86400.0
	return fposmod(280.46061837+360.98564736629*days,360.0)

static func _horizon(lat:float,lon:float,ra:float,dec:float,sidereal:float) -> Vector2:
	var angle := deg_to_rad(wrapf(sidereal+lon-ra,-180,180))
	var phi := deg_to_rad(lat)
	var delta := deg_to_rad(dec)
	var elevation := asin(clampf(sin(phi)*sin(delta)+cos(phi)*cos(delta)*cos(angle),-1.0,1.0))
	var bearing := atan2(-sin(angle)*cos(delta),sin(delta)*cos(phi)-cos(delta)*sin(phi)*cos(angle))
	return Vector2(rad_to_deg(elevation),fposmod(rad_to_deg(bearing),360.0))

static func twilight_hour(state:Dictionary, evening:bool) -> float:
	var lat:float=state.get("true_lat",state.get("lat",50.15))
	var lon:float=state.get("true_lon",state.get("lon",-5.05))
	var dec:float=_sun(_utc(int(state.day),18.0 if evening else 6.0,lon)).dec
	var phi:=deg_to_rad(lat)
	var d:=deg_to_rad(dec)
	# Center of the Sun six degrees down: bright stars and a discernible horizon.
	var cos_h:float=(sin(deg_to_rad(-6.0))-sin(phi)*sin(d))/maxf(0.0001,cos(phi)*cos(d))
	if absf(cos_h)>1.0: return -1.0
	var half_day:=rad_to_deg(acos(cos_h))/15.0
	return 12.0+half_day if evening else 12.0-half_day

static func _select_star(lat:float,lon:float,sidereal:float,index:int) -> Dictionary:
	var candidates := []
	for star in STARS:
		var sky:=_horizon(lat,lon,star[1],star[2],sidereal)
		if sky.x>9.0 and sky.x<79.0:
			candidates.append({"body":star[0],"ra":star[1],"dec":star[2],"az":sky.y,"alt":sky.x})
	# Prefer moderate altitude, then widely separated bearings for two crossing fixes.
	var chosen := []
	for pick in range(mini(3,candidates.size())):
		var best:int=0
		var high_score:float=-INF
		for i in candidates.size():
			var c:Dictionary=candidates[i]
			var score:float=-0.35*absf(c.alt-41.0)
			if pick>0:
				var separation:float=180.0
				for first in chosen:
					var diff:=absf(wrapf(c.az-first.az,-180,180))
					# Opposite azimuths yield parallel lines of position.
					separation=minf(separation,minf(diff,180.0-diff))
				score+=separation
			if score>high_score:
				best=i
				high_score=score
		chosen.append(candidates.pop_at(best))
	if chosen.is_empty(): return {}
	return chosen[clampi(index,0,chosen.size()-1)]

static func _clock(hour:float) -> String:
	var minute := posmod(roundi(hour*60.0),1440)
	return "%02d:%02d"%[minute/60,minute%60]

static func working(state:Dictionary,action:String,star_index:int=0) -> Dictionary:
	if action=="recheck" and not state.get("sight_working",{}).is_empty():
		var saved:Dictionary=state.sight_working
		var bodies:Array=saved.get("bodies",[])
		return bodies[clampi(star_index,0,bodies.size()-1)].duplicate(true) if not bodies.is_empty() else saved.duplicate(true)
	if action=="rework" and not state.get("target_fix",{}).is_empty():
		return working(state.target_fix,"sun_line")
	var lat:float=state.get("true_lat",state.get("lat",50.15))
	var lon:float=state.get("true_lon",state.get("lon",-5.05))
	var assumed_lat:float=state.get("dr_lat",lat)
	var assumed_lon:float=state.get("dr_lon",lon)
	var day:=int(state.get("day",1))
	var hour:=float(state.get("hour",12.0))
	var is_star := action in ["stars","star"]
	if is_star:
		hour=twilight_hour(state,hour>=12)
		if hour<0.0: return {}
	elif action not in ["sun_line","afternoon","current"]: hour=12.0
	var utc:=_utc(day,hour,lon)
	var sidereal:=_sidereal(utc)
	var obj:Dictionary=_select_star(lat,lon,sidereal,star_index) if is_star else _sun(utc)
	if obj.is_empty(): return {}
	var observed:=_horizon(lat,lon,obj.ra,obj.dec,sidereal)
	var computed:=_horizon(assumed_lat,assumed_lon,obj.ra,obj.dec,sidereal)
	var semi:float=obj.get("sd",0.0)
	# Approximate dip for an eye 2 m above the water and standard refraction.
	# Raw Hs uses the lower solar limb. Ho uses the corrected center.
	var refraction:=0.0
	if observed.x>0.0 and observed.x<89.9:
		refraction=1.02/(60.0*tan(deg_to_rad(observed.x+10.3/(observed.x+5.11))))
	var dip:=1.76*sqrt(2.0)/60.0
	var intercept:float=(observed.x-computed.x)*60.0
	var utc_parts:=Time.get_datetime_dict_from_unix_time(roundi(utc))
	var explanation := "Add the Sun's semidiameter, correct for dip and refraction, then find latitude from its meridian altitude."
	if is_star: explanation="Correct the center sight for dip and refraction. Draw a line across the body's bearing, then cross the other two lines."
	elif action=="sun_line": explanation="Mark the intercept along the Sun's bearing. Carry this line forward by the log and course to cross the noon latitude."
	elif action=="afternoon": explanation="The Sun has passed the meridian. Draw a time sight across its present bearing. A morning line supplies a second crossing."
	return {"action":action,"day":day,"body":obj.body,"altitude":observed.x-semi+dip+refraction,
		"declination":obj.dec,"chronometer":"%02d:%02d:%02d UTC"%[utc_parts.hour,utc_parts.minute,utc_parts.second],
		"utc_date":"%04d-%02d-%02d"%[utc_parts.year,utc_parts.month,utc_parts.day],
		"local_time":_clock(hour),"local_hour":hour,"computed_altitude":computed.x,"observed_altitude":observed.x,
		"azimuth":computed.y,"intercept_nm":intercept,"assumed_lat":assumed_lat,"assumed_lon":assumed_lon,
		"semidiameter":semi,"dip":dip,"refraction":refraction,"explanation":explanation}

# Each sight is a line n·x = intercept, where n points toward the observed body.
# A meridian sight alone constrains northing only. Multiple bearings give the
# least-squares intersection in the tangent plane around the assumed position.
static func reduce(lines:Array) -> Vector2:
	var xx:=0.0
	var xy:=0.0
	var yy:=0.0
	var bx:=0.0
	var by:=0.0
	for line in lines:
		var a:=deg_to_rad(float(line.azimuth))
		var east:=sin(a)
		var north:=cos(a)
		xx+=east*east
		xy+=east*north
		yy+=north*north
		bx+=east*float(line.intercept_nm)
		by+=north*float(line.intercept_nm)
	var determinant:=xx*yy-xy*xy
	if determinant<0.015: return Vector2(bx,by)/maxf(0.001,xx+yy)
	return Vector2((yy*bx-xy*by)/determinant,(xx*by-xy*bx)/determinant)
