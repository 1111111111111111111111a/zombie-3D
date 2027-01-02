class_name Campfire3D
extends Node3D
## v0.88 家园篝火：石圈 + 交叉柴堆 + 余烬 + 三层低模火苗（橙红/亮黄芯/小火尖）+ 暖橙点光。
## 建好时未点燃（只有柴堆和暗红余烬）；走近按「点燃篝火」后 set_lit(true) 点燃并驱散家园迷雾。

var lit := false
var _flames: Array[MeshInstance3D] = []
var _flame_base: Array[Vector3] = []
var _ember: MeshInstance3D = null
var _light: OmniLight3D = null
var _t := 0.0
static var _mats: Dictionary = {}

static func _mat(col: Color, unshaded: bool = false) -> StandardMaterial3D:
	var key := "%.3f,%.3f,%.3f,%.2f,%s" % [col.r, col.g, col.b, col.a, str(unshaded)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.92
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if col.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m


func _ready() -> void:
	_build()


func _build() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_flames.clear()
	_flame_base.clear()
	# 石圈：8 块不规则灰石
	var stone_cols := [Color(0.34, 0.34, 0.33), Color(0.28, 0.29, 0.29), Color(0.39, 0.38, 0.36)]
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.22
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.bottom_radius = 0.17 + 0.03 * float(i % 3)
		cm.top_radius = 0.12
		cm.height = 0.15 + 0.03 * float((i * 2) % 3)
		cm.radial_segments = 6
		mi.mesh = cm
		mi.position = Vector3(cos(a) * 0.62, 0.075, sin(a) * 0.62)
		mi.rotation.y = a * 1.7
		mi.material_override = _mat(stone_cols[i % 3])
		add_child(mi)
	# 交叉柴堆：4 根原木斜靠中心
	var log_col := Color(0.30, 0.20, 0.12)
	var log_col2 := Color(0.39, 0.27, 0.16)
	for i in 4:
		var mi2 := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.bottom_radius = 0.07
		lm.top_radius = 0.06
		lm.height = 0.92
		lm.radial_segments = 6
		mi2.mesh = lm
		var a2 := TAU * float(i) / 4.0 + 0.4
		mi2.position = Vector3(cos(a2) * 0.12, 0.22, sin(a2) * 0.12)
		mi2.rotation = Vector3(PI * 0.5 - 0.32, 0.0, a2)
		mi2.material_override = _mat(log_col if i % 2 == 0 else log_col2)
		add_child(mi2)
	# 余烬堆
	_ember = MeshInstance3D.new()
	var em := CylinderMesh.new()
	em.bottom_radius = 0.26
	em.top_radius = 0.10
	em.height = 0.12
	em.radial_segments = 7
	_ember.mesh = em
	_ember.position = Vector3(0.0, 0.08, 0.0)
	_ember.material_override = _mat(Color(0.22, 0.09, 0.05))
	add_child(_ember)
	# 火苗：外层橙红 → 亮黄芯 → 顶部小火尖（低模多面体，照火把口径）
	var cols := [Color(1.0, 0.42, 0.10), Color(1.0, 0.82, 0.28), Color(1.0, 0.60, 0.16)]
	var specs := [
		[Vector3(0.0, 0.36, 0.0), 0.19, 0.56],
		[Vector3(0.0, 0.30, 0.0), 0.11, 0.40],
		[Vector3(0.02, 0.70, -0.01), 0.075, 0.26],
	]
	for i in 3:
		var fm := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.bottom_radius = float(specs[i][1])
		cone.top_radius = 0.015
		cone.height = float(specs[i][2])
		cone.radial_segments = 7
		cone.rings = 1
		fm.mesh = cone
		fm.position = specs[i][0]
		fm.material_override = _mat(cols[i], true)
		add_child(fm)
		_flames.append(fm)
		_flame_base.append(fm.scale)
	# 暖橙点光（GL Compatibility 位置光不开阴影）
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 0.95, 0.0)
	_light.light_color = Color(1.0, 0.58, 0.26)
	_light.light_energy = 1.7
	_light.omni_range = 6.8
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = false
	add_child(_light)
	set_lit(lit)


func set_lit(on: bool) -> void:
	lit = on
	for fm in _flames:
		fm.visible = on
	if _light != null:
		_light.visible = on
	if _ember != null:
		_ember.material_override = _mat(Color(1.0, 0.34, 0.10), true) if on else _mat(Color(0.22, 0.09, 0.05))


func _process(delta: float) -> void:
	if not lit:
		return
	_t += delta
	for i in _flames.size():
		var fm := _flames[i]
		var base: Vector3 = _flame_base[i]
		var k := 1.0 + 0.09 * sin(_t * (9.5 + float(i) * 2.3) + float(i) * 1.7) + 0.05 * sin(_t * 21.0 + float(i))
		fm.scale = Vector3(base.x * (1.0 + 0.06 * sin(_t * 13.0 + float(i))), base.y * k, base.z)
		fm.rotation.y = _t * (0.8 + float(i) * 0.35)
	if _light != null:
		_light.light_energy = 1.55 + 0.20 * sin(_t * 11.3) + 0.10 * sin(_t * 23.7)
