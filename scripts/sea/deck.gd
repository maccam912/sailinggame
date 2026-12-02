extends RefCounted

const SAIL_SHADER := preload("res://shaders/sea/sail.gdshader")
const ROPE_SHADER := preload("res://shaders/sea/rigging.gdshader")
const CANVAS := preload("res://assets/textures/sailcloth.webp")
const TEAK := preload("res://assets/textures/teak.webp")
const TEAK_NORMAL := preload("res://assets/textures/teak_normal.png")
const TEAK_ORM := preload("res://assets/textures/teak_orm.png")
const TREAD_NORMAL := preload("res://assets/textures/tread_normal.png")
const TREAD_ORM := preload("res://assets/textures/tread_orm.png")
const CLOTH_SURFACE := preload("res://assets/textures/sail_surface.png")
const PLAQUE := preload("res://assets/textures/race_plate.webp")

static func material(color:Color,metallic:=0.0,roughness:=.72)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.metallic=metallic
	mat.roughness=roughness
	return mat

static func fishing_float(parent:Node3D) -> Node3D:
	var float_body:=Node3D.new()
	float_body.name="Thumbprint float"
	parent.add_child(float_body)
	var paint:=material(Color("#c57c48"),.03,.67)
	var cork:=material(Color("#c3aa85"),0.,.87)
	var spar:=material(Color("#493f33"))
	var body:=SphereMesh.new()
	body.radial_segments=32
	body.rings=16
	paint.albedo_texture=CANVAS
	var painted:=instance(float_body,body,Vector3(0,.11,0),paint)
	painted.scale=Vector3(.44,.53,.51)
	# A thumb of bare cork identifies the same float in the cockpit later.
	oval(float_body,Vector3(.202,.16,-.053),Vector3(.035,.088,.084),cork)
	rod(float_body,Vector3(0,.32,0),Vector3(.02,.84,0),.031,spar,.022)
	rod(float_body,Vector3(.02,.77,0),Vector3(.02,.85,0),.024,cork)
	return float_body

static func instance(parent:Node3D,mesh:Mesh,at:Vector3,mat:Material=null)->MeshInstance3D:
	var body:=MeshInstance3D.new()
	body.mesh=mesh
	body.position=at
	if mat: body.material_override=mat
	parent.add_child(body)
	return body

static func rod(parent:Node3D,a:Vector3,b:Vector3,r:float,mat:Material,end_radius:float=-1)->MeshInstance3D:
	var axis:=b-a
	var cyl:=CylinderMesh.new()
	cyl.radial_segments=10
	cyl.rings=0
	cyl.height=axis.length()
	cyl.bottom_radius=r
	cyl.top_radius=r if end_radius<0 else end_radius
	var body:=instance(parent,cyl,(a+b)*.5,mat)
	body.quaternion=Quaternion(Vector3.UP,axis.normalized())
	return body

static func rope(parent:Node3D,radius:float,color:Color,tracer:Color)->MeshInstance3D:
	var mat:=ShaderMaterial.new()
	mat.shader=ROPE_SHADER
	mat.set_shader_parameter("fibre_color",color)
	mat.set_shader_parameter("tracer_color",tracer)
	var strand:=rod(parent,Vector3.ZERO,Vector3.UP,radius,mat)
	var tube:=strand.mesh as CylinderMesh
	tube.rings=8
	tube.cap_top=false
	tube.cap_bottom=false
	strand.extra_cull_margin=.45
	return strand

static func lead_rope(strand:MeshInstance3D,a:Vector3,b:Vector3,slack:float)->void:
	var axis:=b-a
	var length:=maxf(.001,axis.length())
	var direction:=axis/length
	strand.position=(a+b)*.5
	strand.quaternion=Quaternion(Vector3.UP,direction)
	strand.scale=Vector3(1.,length,1.)
	var drop:=Vector3.DOWN.slide(direction)*slack
	var local_drop:=strand.quaternion.inverse()*drop
	var mat:=strand.material_override as ShaderMaterial
	mat.set_shader_parameter("sag",Vector3(local_drop.x,local_drop.y/length,local_drop.z))
	mat.set_shader_parameter("metres",length)

static func box(parent:Node3D,at:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=size
	return instance(parent,mesh,at,mat)

static func oval(parent:Node3D,at:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
	var mesh:=SphereMesh.new()
	mesh.radial_segments=12
	mesh.rings=6
	var ob:=instance(parent,mesh,at,mat)
	ob.scale=size
	return ob

static func triangle(parent:Node3D,vertices:PackedVector3Array,mat:Material)->MeshInstance3D:
	var mesh:=ArrayMesh.new()
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices
	var normal:=(vertices[2]-vertices[0]).cross(vertices[1]-vertices[0]).normalized()
	arr[Mesh.ARRAY_NORMAL]=PackedVector3Array([normal,normal,normal])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return instance(parent,mesh,Vector3.ZERO,mat)

static func fit_surfaces(parent:Node3D)->Array[StandardMaterial3D]:
	var exposed:Array[StandardMaterial3D]=[]
	var installed:Dictionary={}
	for node in parent.find_children("*","MeshInstance3D",true,false):
		var obj:=node as MeshInstance3D
		for i in range(obj.mesh.get_surface_count()):
			var base:=obj.get_active_material(i) as StandardMaterial3D
			if not base: continue
			if installed.has(base):
				obj.set_surface_override_material(i,installed[base])
				continue
			var surface:=base.resource_name
			if surface not in ["Teak","Antislip","Ivory gelcoat","Dark varnish","Oiled edge","Hull navy","Racing stripe"]:
				continue
			var copy:=base.duplicate() as StandardMaterial3D
			if surface=="Teak":
				copy.albedo_texture=TEAK
				copy.albedo_color=Color(.90,.82,.68)
			if surface in ["Teak","Antislip"]:
				var is_timber:=surface=="Teak"
				var packed:=TEAK_ORM if is_timber else TREAD_ORM
				copy.normal_enabled=true
				copy.normal_scale=.72 if is_timber else .53
				copy.normal_texture=TEAK_NORMAL if is_timber else TREAD_NORMAL
				copy.ao_enabled=true
				copy.ao_texture=packed
				copy.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
				copy.roughness_texture=packed
				copy.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
				copy.roughness=1.
				copy.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			copy.set_meta("dry_roughness",copy.roughness)
			copy.set_meta("dry_color",copy.albedo_color)
			copy.set_meta("wet_darkening",.23 if surface=="Teak" else .05)
			exposed.append(copy)
			installed[base]=copy
			obj.set_surface_override_material(i,copy)
	return exposed

static func wet_surfaces(materials:Array[StandardMaterial3D],wet:bool)->void:
	for mat in materials:
		var dry_color:Color=mat.get_meta("dry_color")
		mat.albedo_color=dry_color.darkened(float(mat.get_meta("wet_darkening"))) if wet else dry_color
		mat.roughness=float(mat.get_meta("dry_roughness"))*(.55 if wet else 1.)

static func sign_on(parent:Node3D,at:Vector3,size:Vector2)->MeshInstance3D:
	var quad:=QuadMesh.new()
	quad.size=size
	var mat:=material(Color.WHITE,0,.51)
	mat.albedo_texture=PLAQUE
	return instance(parent,quad,at,mat)

static func sail(parent:Node3D,tack:Vector3,head:Vector3,clew:Vector3)->MeshInstance3D:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows:=11
	var across:=8
	for i in range(rows+1):
		var y:=float(i)/rows
		# A narrow headboard at the peak, and a slight hollow to the leech.
		var left:=tack.lerp(head,y)
		var right:=clew.lerp(head+Vector3(0,0,.033),pow(y,1.04))
		for j in range(across+1):
			var u:=float(j)/across
			var p:=left.lerp(right,u)
			surface.set_uv(Vector2(u,y))
			surface.set_normal(Vector3.RIGHT)
			surface.add_vertex(p)
	for i in range(rows):
		for j in range(across):
			var a:=i*(across+1)+j
			for k in [a,a+1,a+across+1,a+1,a+across+2,a+across+1]:
				surface.add_index(k)
	var mat:=ShaderMaterial.new()
	mat.shader=SAIL_SHADER
	mat.set_shader_parameter("canvas",CANVAS)
	mat.set_shader_parameter("cloth_surface",CLOTH_SURFACE)
	return instance(parent,surface.commit(),Vector3.ZERO,mat)

static func water_mesh()->ArrayMesh:
	# A radial grid concentrates the wave geometry at the hull and reaches past the horizon.
	var vertices:=PackedVector3Array([Vector3.ZERO])
	var indices:=PackedInt32Array()
	var count:=120 if OS.has_feature("mobile") else 164
	var rings:=122
	for ring in range(rings):
		var radius:=(exp(mini(ring+1,34)*.027+maxi(0,ring+1-34)*.057)-1.0)*6.2
		var start:=vertices.size()
		for j in range(count):
			var angle:=TAU*j/count
			vertices.append(Vector3(sin(angle)*radius,0,cos(angle)*radius))
		for j in range(count):
			var a:=start+j
			var b:=start+(j+1)%count
			if ring==0:
				indices.append_array(PackedInt32Array([0,b,a]))
			else:
				indices.append_array(PackedInt32Array([a,b,b-count,b-count,a-count,a]))
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices
	arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh

static func deck_instruments(parent:Node3D)->Dictionary:
	# Brass binnacle and speed log on the aft face of the coachroof.
	var brass:=material(Color("#ac9162"),.55,.29)
	var face:=material(Color("#e4d9b8"),0,.74)
	var ink:=material(Color("#263a3a"),0,.74)
	var red:=material(Color("#99503c"))
	var indicators:={}
	for instrument in ["compass","speed"]:
		var x:=-.72 if instrument=="compass" else .71
		var center:=Vector3(x,1.07,1.546)
		rod(parent,center,center+Vector3(0,0,.041),.166,brass)
		rod(parent,center+Vector3(0,0,.041),center+Vector3(0,0,.052),.144,face)
		var pivot:=Node3D.new()
		parent.add_child(pivot)
		pivot.position=center+Vector3(0,0,.056)
		var dial:Node3D=pivot if instrument=="compass" else parent
		for i in range(24):
			var a:=TAU*i/24.
			var pos:=Vector3(sin(a)*.121,cos(a)*.121,0)
			if dial==parent: pos+=pivot.position
			var mark:=box(dial,pos,Vector3(.005,.015 if i%2 else .024,.003),ink)
			mark.rotation.z=-a
		if instrument=="compass":
			for i in range(4):
				var a:=TAU*i/4.
				var letter:=Label3D.new()
				letter.text=["N","E","S","W"][i]
				letter.pixel_size=.00082
				letter.font_size=39
				letter.modulate=Color("#242e2a")
				letter.outline_size=0
				pivot.add_child(letter)
				letter.position=Vector3(sin(a)*.081,cos(a)*.081,.004)
				letter.rotation.z=-a
			triangle(parent,PackedVector3Array([center+Vector3(-.015,.145,.063),center+Vector3(0,.114,.063),center+Vector3(.015,.145,.063)]),red)
		else:
			rod(pivot,Vector3(0,-.016,.008),Vector3(0,.099,.008),.008,red,.003)
		indicators[instrument]=pivot
	return indicators
