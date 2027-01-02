extends Node3D
## v0.86 地面掉落物（Pickup3D）（同步 2D《废土孤影》拾取规范）：
## 弹出落到地面后留在原地，不再自动飞向角色；走近才亮起贴地金色虚线圈 + 头顶「拾取 名称×N」小牌，
## 由玩家按右下主键（LDoE 主键）手动拾取。

const FONT_PATH := "res://assets/fonts/game_sans.ttf"
const GOLD := Color(1.0, 0.80, 0.30, 0.95)

var id := ""
var n := 1
var highlighted := false
var landed := false
var _t := 0.0
var _body: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _label: Label3D


## 贴地虚线圆环（XZ 平面，单位米）
static func build_ring_mesh(radius: float, width: float, dashes: int = 18, fill: float = 0.55) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := radius - width * 0.5
	var r1 := radius + width * 0.5
	for i in dashes:
		var a0 := TAU * float(i) / float(dashes)
		var a1 := a0 + TAU / float(dashes) * fill
		var p0 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var p1 := Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
		var p2 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
		var p3 := Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
		for v in [p0, p1, p2, p0, p2, p3]:
			st.add_vertex(v)
	return st.commit()


static func make_ring_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func make_label(text: String, y: float) -> Label3D:
	var lb := Label3D.new()
	lb.text = text
	lb.font = load(FONT_PATH)
	lb.font_size = 40
	lb.pixel_size = 0.0036
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.outline_size = 12
	lb.outline_modulate = Color(0.06, 0.05, 0.03, 0.96)
	lb.modulate = Color(1.0, 0.93, 0.72)
	lb.no_depth_test = true
	lb.shaded = false
	lb.position = Vector3(0.0, y, 0.0)
	lb.visible = false
	return lb


static func build_body_mesh(kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.92
	if kind == "wood":
		var bm := BoxMesh.new()
		bm.size = Vector3(0.34, 0.10, 0.10)
		mi.mesh = bm
		mat.albedo_color = Color(0.52, 0.36, 0.20)
	elif kind == "crystal":
		var pm := PrismMesh.new()
		pm.size = Vector3(0.16, 0.24, 0.14)
		mi.mesh = pm
		mat.albedo_color = Color(0.50, 0.86, 0.95)
		mat.emission_enabled = true
		mat.emission = Color(0.30, 0.72, 0.90)
		mat.emission_energy_multiplier = 1.4
		mat.roughness = 0.35
	elif kind == "cloth":
		var cm := BoxMesh.new()
		cm.size = Vector3(0.28, 0.11, 0.23)
		mi.mesh = cm
		mat.albedo_color = Color(0.56, 0.60, 0.38)
	elif kind == "parts":
		var pm2 := BoxMesh.new()
		pm2.size = Vector3(0.24, 0.15, 0.19)
		mi.mesh = pm2
		mat.albedo_color = Color(0.62, 0.66, 0.70)
		mat.metallic = 0.65
		mat.roughness = 0.38
	elif kind == "bandage":
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.27, 0.13, 0.19)
		mi.mesh = bm2
		mat.albedo_color = Color(0.94, 0.95, 0.91)
		mat.emission_enabled = true
		mat.emission = Color(0.55, 0.95, 0.62)
		mat.emission_energy_multiplier = 0.35
	elif kind == "food":
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.09
		cyl.bottom_radius = 0.09
		cyl.height = 0.19
		mi.mesh = cyl
		mat.albedo_color = Color(0.86, 0.62, 0.26)
		mat.metallic = 0.45
		mat.roughness = 0.42
	else:
		mi.mesh = FX3D.faceted_sphere(0.12, 5, 3, 0.28)
		mat.albedo_color = Color(0.56, 0.56, 0.54)
		mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## from_pos：弹出起点（箱口/尸体胸口高度）；land_pos：落到地面的位置。弹出沿抛物线落地，之后不再移动。
func setup(kind: String, amount: int, from_pos: Vector3, land_pos: Vector3, land_y: float = 0.0) -> void:
	id = kind
	n = amount
	var nm := String(Player3D.ITEM_NAMES.get(kind, kind))
	# 贴地薄椭圆影（不再上下浮动、不再大光圈）
	var sh := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.17
	sm.bottom_radius = 0.17
	sm.height = 0.004
	sh.mesh = sm
	var shm := StandardMaterial3D.new()
	shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shm.albedo_color = Color(0.0, 0.0, 0.0, 0.30)
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh.material_override = shm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.position = Vector3(0.0, 0.012, 0.0)
	add_child(sh)
	# 物品本体
	_body = build_body_mesh(kind)
	add_child(_body)
	_body.position = Vector3(0.0, 0.11, 0.0)
	# 贴地金色虚线圈
	_ring = MeshInstance3D.new()
	_ring.mesh = build_ring_mesh(0.40, 0.07, 16, 0.55)
	_ring_mat = make_ring_mat(GOLD)
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(0.0, 0.035, 0.0)
	_ring.visible = false
	add_child(_ring)
	# 头顶小牌「拾取 名称×N」
	_label = make_label("拾取 %s×%d" % [nm, amount], 0.74)
	add_child(_label)
	global_position = Vector3(land_pos.x, land_y, land_pos.z)
	# 抛物线弹出落地（0.36s）
	var p0 := from_pos
	var p1 := Vector3(land_pos.x, land_y, land_pos.z)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		var p := p0.lerp(p1, k)
		p.y = lerpf(p0.y, p1.y, k) + sin(k * PI) * 0.30 + 0.11 * (1.0 - k)
		global_position = p
	, 0.0, 1.0, 0.36)
	tw.tween_callback(func() -> void:
		landed = true
		global_position = p1 + Vector3(0.0, 0.11, 0.0)
		_body.position = Vector3.ZERO
		# 落地轻弹一下
		var t2 := create_tween()
		t2.tween_property(_body, "position:y", 0.07, 0.09)
		t2.tween_property(_body, "position:y", 0.0, 0.10)
	)


func set_highlight(on: bool) -> void:
	highlighted = on
	if _ring != null:
		_ring.visible = on
		_ring.scale = Vector3.ONE
	if _label != null:
		_label.visible = on


func _process(delta: float) -> void:
	if not highlighted:
		return
	_t += delta
	if _ring != null:
		_ring.scale = Vector3.ONE * (1.0 + 0.055 * sin(_t * 4.5))
	if _ring_mat != null:
		var a := 0.62 + 0.30 * (0.5 + 0.5 * sin(_t * 5.0))
		_ring_mat.albedo_color = Color(GOLD.r, GOLD.g, GOLD.b, a)
