extends SceneTree

const Sights = preload("res://scripts/voyage/sights.gd")
var failures := 0

func expect(value:bool,label:String) -> void:
	if not value:
		printerr(label)
		failures+=1

func _initialize() -> void:
	var state := {"day":1,"hour":12.0,"true_lat":50.15,"true_lon":-5.05,"dr_lat":50.15,"dr_lon":-5.05}
	var noon:=Sights.working(state,"sight")
	# 1 July is shortly after the June solstice. At transit H=90°−|lat−decl|.
	expect(absf(noon.declination-23.1)<0.18,"Summer solstitial declination")
	expect(absf(noon.observed_altitude-(90.0-absf(50.15-noon.declination)))<0.002,"Noon meridian altitude identity")
	expect(noon.chronometer.begins_with("12:24") and noon.local_time=="12:00","Falmouth apparent noon to UTC")
	expect(noon.utc_date=="1998-07-01" and absf(noon.azimuth-180)<0.15,"Southern bearing of Falmouth noon Sun")
	expect(absf(noon.intercept_nm)<0.001,"Zero intercept at true assumed position")
	expect(absf(noon.altitude+noon.semidiameter-noon.dip-noon.refraction-noon.observed_altitude)<0.001,"Lower limb and horizon corrections")
	state.dr_lat+=1.0
	noon=Sights.working(state,"sight")
	expect(absf(noon.intercept_nm-60.0)<0.06,"One-degree southerly meridian intercept")
	var single:=Sights.reduce([noon])
	expect(absf(single.x)<0.15 and absf(single.y+60)<0.1,"Meridian sight corrects latitude only")
	state.hour=8
	var morning:=Sights.working(state,"sun_line")
	expect(morning.azimuth<180 and morning.altitude<noon.altitude,"Morning Sun east of meridian and below culmination")
	state.true_lon=165.0
	state.dr_lon=165.0
	state.hour=1
	expect(Sights.working(state,"current").utc_date=="1998-06-30","UTC day crosses previous date east of Greenwich")
	var samples:=0
	for day in [1,35,80]:
		for lat in [-45.0,-20.0,0.0,23.0,50.15]:
			for hour in [4.0,19.0]:
				state.day=day
				state.hour=hour
				state.true_lat=lat
				state.true_lon=45.0
				state.dr_lat=lat+0.12
				state.dr_lon=44.9
				var trio:=[]
				var names:=[]
				for i in 3:
					var star:=Sights.working(state,"stars",i)
					expect(not star.is_empty(),"No twilight star for sample")
					if star.is_empty(): continue
					expect(not names.has(star.body) and star.observed_altitude>8.0 and star.observed_altitude<80.0,"Stars must be distinct and sightable")
					names.append(star.body)
					trio.append(star)
				var offset:=Sights.reduce(trio)
				expect(absf(offset.y+7.2)<0.15 and absf(offset.x-6.0*cos(deg_to_rad(lat)))<0.15,"Three-star intercept intersection")
				var twilight:Dictionary=state.duplicate()
				twilight.hour=trio[0].local_hour
				expect(absf(Sights.working(twilight,"current").observed_altitude+6.0)<0.15,"Chosen watch must have stars and a horizon")
				samples+=1
	print("Celestial reduction checked at ",samples," dawn/dusk positions, Falmouth meridian passage, UTC date rollover and horizon corrections.")
	quit(0 if failures==0 else 1)
