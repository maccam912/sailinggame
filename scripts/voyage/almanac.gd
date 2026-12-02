extends RefCounted

# Each leg stays offshore. Coordinates are latitude, longitude in degrees.
const ROUTE := [[50.15,-5.05],[48.4,-7.6],[42.0,-13.0],[29.0,-21.0],[15.0,-25.0],[4.0,-27.0],[-9.0,-29.0],[-24.0,-29.0],[-35.5,-22.0],[-40.0,-6.0],[-42.8,18.5],[-44.0,41.0],[-45.0,73.0]]
const REGIONS := ["Western Approaches", "Trade winds", "Doldrums", "South Atlantic high", "Southern Ocean", "The empty quarter"]
const PATTERNS := [
	["Fair passage","Passing front","Sea fog","Drizzle"],
	["Trade breeze","Clear reach","Trade showers","Fresh trades"],
	["Light airs","Rain squalls","Sun showers","Still heat"],
	["Light airs","Shifting breeze","Sea fog","Clear reach"],
	["Following seas","Rain squalls","Cold front","Following gale"],
	["Long swell","Sea fog","Following seas","Clear reach"]
]
# Speed in knots, barometer hPa, short forecast read from the cockpit.
const WEATHER := {
	"Fair passage":[13,1018,"Fine ripples run across the long swell. A good morning to learn the boat."],
	"Passing front":[21,1006,"A low band of cloud is overtaking the stern. Shorten sail before it reaches you."],
	"Sea fog":[7,1012,"Mist has eaten the horizon. Count miles on the speed log until the sun comes back."],
	"Drizzle":[12,1011,"Rain beads along the boom. The sail cover makes a clean water catcher."],
	"Trade breeze":[16,1019,"Small white crests march the same way. A line rubbing in one place all day can wear through."],
	"Clear reach":[13,1022,"The sun lifts cleanly off the horizon. Take a second line while the one you made is fresh."],
	"Trade showers":[19,1014,"Three separate curtains of rain to windward. Keep the bucket handy."],
	"Fresh trades":[23,1016,"The lee rail dips. A smaller sail can drive as well and take less out of the stitching."],
	"Light airs":[5,1016,"The sail fills slowly between breaths. Give the boom room instead of pulling the sheet tight."],
	"Rain squalls":[27,1002,"A charcoal streak trails a low cloud. Put a reef in early and lay out a water catcher."],
	"Sun showers":[11,1012,"The sky ahead is blue with rain falling out of it. A bright enough gap for a sun line."],
	"Still heat":[3,1009,"The cloth hangs down while the old swell rolls underneath. The tank is warm to the touch."],
	"Shifting breeze":[9,1025,"The wind arrow swings through twenty degrees. Check the vane at each change."],
	"Following seas":[24,1009,"The crests come up from astern. Keep enough rudder in the water to hold the bow straight."],
	"Cold front":[29,994,"The glass fell overnight and the air cuts through wool. Reef before breakfast."],
	"Following gale":[35,986,"The wind tears the tops from the waves. Shorten sail and leave space to leeward."],
	"Long swell":[12,1014,"The boat rises and falls in a long, empty swell. The next crest takes its time getting here."]
}
const ENCOUNTERS := {
	"flying_fish":["Flying fish","A silver fish in the scupper. The bow is a metre above the water."],
	"dolphins":["Bow riders","Two pale outlines in the bow wave. Each turn leaves a green trail of plankton."],
	"plankton":["A luminous wake","The water coming off the rudder glitters. A bucketful glows when you stir it."],
	"ship":["Crossing lights","A ship’s white masthead light and lower sidelight move across the bow. The bearing is changing."],
	"float":["A fishing float","A sun-bleached fishing float noses through the chop. Its cracked orange paint has a thumbprint shape."],
	"tree":["A tree at sea","A tangle of roots breaks the surface. A pale length of trunk rolls into view behind it. Give it a wide berth."],
	"sail":["A sail on the horizon","A little triangle of cream cloth. For half a minute there is another boat in the world."],
	"albatross":["A visitor astern","An albatross passes the vane without beating its wings, then banks for another pass."],
	"ice":["Low ice","A blue shape in the trough fails to rise with the sea. Alter course while you can still pick it out."],
	"container":["A steel corner","A rust-colored corner lifts clear of the water and slips under. Something large is drifting just awash."]
}
const ENCOUNTER_POOLS := [
	["ship","sail","float","tree"],["flying_fish","dolphins","plankton","float"],["dolphins","float","tree","plankton"],
	["container","flying_fish","sail","albatross"],["ice","albatross","container","ship"],["albatross","ice","float"]
]
const EVENTS := {
	"far_light":["One light","A single white-green point hangs beyond the wake. No second light appears as it turns.","HQ has no ship on that bearing."],
	"wrong_calm":["A line in the glass","Wind leaves the masthead in less than a minute. Across the still patch the swell keeps running.","The barograph pen draws one unbroken straight line through the calm."],
	"compass_swing":["The compass card","The card hangs toward the cold light while the telltales stream the other way.","The heading returns when the point fades."],
	"radio_pulse":["Under the static","Between stations the signal needle rises and falls in a slow regular beat.","Bud copied the same beat an ocean frequency away."],
	"pacing_lights":["Company to leeward","Two lights one mile off keep station through every change of course.","Their bearing follows the tack, even with fog between you."],
	"vane_holds":["A vane in still air","The wind vane has fallen limp. The boat holds a ruler-straight course.","The pencil track runs straight through three wind changes."],
	"held_level":["Held level","The horizon stops tilting. Outside the rail great hills of water keep passing.","The water log turns. A second sight puts you in the first one's hole."],
	"moved_overnight":["Forty miles","The kitchen timer rang on time. The sun line falls forty miles beyond the pencil cross.","A second working and the evening beacon agree with the sight."],
	"flat_ring":["A circle in the swell","Waves fold flat along the edge of a perfect circle. The surface outside it still runs.","The ring is gone by the next watch."],
	"prop_taken":["The dry fitting","The engine falls silent. A dry bronze propeller sits in the cockpit, nut beside it.","The engine has no propeller. The bronze is dry even in the screw holes."],
	"paddle_taken":["The dry fitting","The vane's paddle lies on the cockpit boards. Its pins sit beside it in size order.","The paddle is dry. The sea still drips from the empty bracket."],
	"float_returned":["The thumbprint","The float with the thumbprint of missing paint is here again.","The float sits on the cockpit sole. The rope locker beneath it is dry."],
	"sky_ring":["Stars before dusk","Cloud opens overhead in a clean circle. Stars are visible in daylight.","The last line in the log is in your handwriting."]
}
const REPAIRS := {
	"seam":["Mainsail seam","A pale line of daylight shows through the stitching.","Sew a patch","Reef above the tear","Double-stitched sail panel","Permanent short reef","drive",0.97,0.89],
	"halyard":["Chafed halyard","The line that lifts the sail has gone furry at the masthead.","Fit spare line","Splice the ends","New halyard around rough sheave","Short spliced halyard","drive",0.99,0.94],
	"headstay":["Loose bow shackle","The pin has worked loose. The jib shakes each time the bow falls away.","Fit a spare shackle","Seize the pin with wire","New bow shackle","Wire-seized bow shackle","drive",0.99,0.93],
	"paddle":["Steering paddle","A split opens in the vane paddle when you lean on it.","Fit spare paddle","Cut a locker-lid vane","Spare wind-vane paddle","Locker-lid wind vane","steer",0.98,0.86],
	"tiller":["Cracked tiller","A dark crack runs down the tiller handle.","Fit emergency tiller","Lash a splint","Short emergency tiller","Splinted tiller","steer",0.97,0.89],
	"mast":["Lost upper mast","The crosstrees came down in the night. The boom and spinnaker pole are sound.","Rig the spare pole","Raise the boom as a mast","Pole jury rig","Boom jury rig","drive",0.82,0.73],
	"gland":["Stern gland leak","A thin thread of water is running along the propeller shaft.","Repack the gland","Lash a soft patch","Repacked stern gland","Weeping shaft patch","bilge",0.20,0.55],
	"sextant":["Sextant index","The two horizons refuse to coincide when the drum is on zero.","Use backup sextant","Measure index error","Plastic backup sextant","Index correction on the lid","sight",1.2,1.5],
	"clock":["Stopped chronometer","The balance wheel has gone quiet. Radio time still comes on the minute.","Fit spare movement","Rate the wristwatch","Spare chronometer movement","Watch rated to radio time","sight",1.15,1.65],
	"charge":["Charging fault","The meter barely lifts off its stop when the generator turns.","Fit spare alternator belt","Bleed and hand-start","Spare drive belt","Hand-start charging routine","battery",0.96,0.84],
	"rudder":["Damaged rudder","A knock under the stern. The tiller pulls to one side.","Shim the stock","Rig a steering oar","Shimmed rudder stock","Lashed steering oar","steer",0.96,0.83]
}
const RADIO_BEATS := {
	6:["Kenji · Hayate","I have a crack below the mast step. I could keep going, but I would keep thinking about it. I am turning for land."],
	12:["Ulla · Skarv","Falmouth receives nothing from me. If you can hear two taps, please send my position on."],
	18:["Bud · Narragansett","Anybody else get the lunch break? Whole sky went slack at once. Maybe the night shift knocked off early."],
	24:["Graham · Second Mortgage","Green on its own. I watched long enough to see red or white if there was any. Tell me somebody else saw it."],
	31:["Moira · Race HQ","I have your reported dead reckoning. Your beacon puts you forty miles farther along. Reading both into the log."],
	38:["Yves · Maestral","If the list moved me back overnight, the list is wrong. I sailed through. There was nothing there."],
	44:["Tomás · Golondrina","I used to fish off Chiloé. We would know all the lamps in the bay. I have talked long enough. Does your compass point at the lights too?"],
	47:["Moira · Race HQ","Golondrina missed both schedules. Her beacon is transmitting. Boats in the area, keep a lookout."],
	52:["Moira · Race HQ","Golondrina's beacon is still under way. I have an empty line beside the microphone."],
	58:["Bud · Narragansett","Found four screws lined up on the hatch, like somebody had a job in mind and went for a cup of tea."],
	66:["Ally · Corrie","I'd say stars, except I have never yet tacked a star across my wake."],
	74:["Moira · Race HQ","Poor signal east of the Cape. I will leave the channel open after the list."]
}
const FLEET := [
	["Ally Reid","Corrie",1.05],["Graham Pike","Second Mortgage",0.91],["Tomás Ibarra","Golondrina",1.01],
	["Ulla Brandvold","Skarv",0.96],["Bud Kessler","Narragansett",1.02],["Yves Marchand","Maestral",1.10],
	["Kenji Arai","Hayate",0.88],["Inès Lacombe","Pétrel",1.0],["Kit Aronsen","Meridian",1.0]
]
const RADIO := {
	"Corrie":[["The glass climbed two marks since breakfast. I have put the spare shirt away dry.","Trade me the pressure you had at noon."],["I spent a whole watch chasing a squeak. Spoon handle against a tin.","How is your steering today?"],["You can feel the long swell under the new sea, if you sit on the cabin step.","There is cold air on the back of this front."]],
	"Second Mortgage":[["I can hear water somewhere behind my books. Might just be the kettle again.","Has your glass moved?"],["My daughter's got the globe out at school today. She has stuck a pin through the kitchen table.","Stay till the next roll call?"],["I counted eleven shades of grey today. I'm starting with numbers tomorrow.","Can you see the front from there?"]],
	"Golondrina":[["Golondrina. Here is my position. The water changed color at noon.","Copy?"],["A little bird landed in the cockpit and slept on my boot. It left before I moved.","Good night."],["A catch of flying fish at dawn. Enough for breakfast.","Can you hear Skarv from there?"]],
	"Skarv":[["Did the relay reach them? I can hear Moira very well. It is the way back that's gone.","Two taps if you have me."],["I have scratched my position into the paint above the radio.","Please send it slowly."],["The antenna socket is green with salt again.","Can you pass on that the mast is sound?"]],
	"Narragansett":[["You have any spare blue sky? I've got wet wool to trade.","What does your glass say?"],["Made a hinge from a biscuit tin. The biscuits were a sacrifice, but somebody had to eat them.","Still making way?"],["Had a visit from that bird with the long wings. Won't take a biscuit.","I'll stand by another minute."]],
	"Maestral":[["There is a seam of wind south of me. You should try it. I shall go the other way.","What course are you holding?"],["Of course I am where the list says. Where else would I be?","Tell me about the wind."],["Light air here. Glorious for varnish, less so for racing.","Have you seen Corrie?"]]
}
const HOME := [
	"Jo · Bayfield: Your old blue mug is still on the draining board. I thought you'd want to know.",
	"Jo · Bayfield: There's ice in the bottom of the bait freezer from last winter. Same old place.",
	"Jo · Bayfield: Someone asked after the charter today. I told them you were out on a slightly longer trip.",
	"Jo · Bayfield: They have a pin for you at the library. The librarian moves it on Monday mornings.",
	"Jo · Bayfield: A boat went past out here with your old sail number. Listen to me, I nearly shouted.",
	"Jo · Bayfield: I left the kitchen window open so you could hear the dock bell through the phone."
]
const DAY_LOG := [
	"The wake divides behind us like a seam opening.","The spoon dried in the same place I left it yesterday.",
	"There is salt on the inside of my spectacles.","I have begun to tell the shades of blue apart.",
	"I could find every loose thing in the cabin with the lights out.","A warm place on the cabin sole where the sun fell.",
	"Five minutes without my hands on anything. She sailed herself.","The sea is the same height from the rail as it was at home."
]

static func leg_length(a:Array, b:Array) -> float:
	var mid := deg_to_rad((float(a[0])+float(b[0]))*0.5)
	return 60.0 * Vector2(float(b[1]-a[1])*cos(mid),float(b[0]-a[0])).length()

static func position_at(miles:float, offset:float=0.0) -> Dictionary:
	var remaining := maxf(0.0,miles)
	for index in range(1,ROUTE.size()):
		var a:Array=ROUTE[index-1]
		var b:Array=ROUTE[index]
		var length_nm := leg_length(a,b)
		var north := float(b[0]-a[0])
		var east := float(b[1]-a[1])*cos(deg_to_rad((a[0]+b[0])*0.5))
		var bearing := atan2(east,north)
		if remaining<=length_nm or index==ROUTE.size()-1:
			if index==ROUTE.size()-1 and remaining>length_nm:
				# There is no finish gate. Carry on east in deep water when the skipper postpones the turn.
				var further := remaining-length_nm
				return {"lat":b[0]-offset/60.0,"lon":wrapf(float(b[1])+further/(60.0*cos(deg_to_rad(b[0]))),-180,180),"bearing":90.0}
			var t := minf(remaining/length_nm,1.0)
			var lat := lerpf(a[0],b[0],t)-sin(bearing)*offset/60.0
			var lon := lerpf(a[1],b[1],t)+cos(bearing)*offset/(60.0*maxf(0.30,cos(deg_to_rad(lat))))
			return {"lat":lat,"lon":lon,"bearing":fposmod(rad_to_deg(bearing),360.0)}
		remaining-=length_nm
	return {}

static func coordinate(lat:float, lon:float) -> String:
	return "%.2f°%s   %.2f°%s" % [absf(lat),"N" if lat>=0 else "S",absf(lon),"E" if lon>=0 else "W"]

static func date_for(day:int) -> String:
	var months := ["JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC"]
	var calendar := Time.get_date_dict_from_unix_time(899251200 + (day-1)*86400)
	return "%02d %s %d" % [calendar.day,months[calendar.month-1],calendar.year]
