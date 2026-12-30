extends Node3D
## 补给木箱：未搜刮时有琥珀地面脉冲圈 + 顶部浮动菱形信标；走近持续搜刮 3.2s 后开盖、信标与光圈消失。

var looted := false
var lid_open := false
var search_p := 0.0
var lid: Node3D
var _beacon: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _t := 0.0


func setup_crate(seed_val: int = 0) -> void:
	_t = float(seed_val) * 0.73
	rotation.y = float(seed_val % 5) * 0.23 - 0.42
	var olive := Color(0.37, 0.42, 0.27)
	var olive_dk := Color(0.28, 0.32, 0.20)
	var metal := Color(0.22, 0.23, 0.23)
	# 箱体
	_box(self, Vector3(0.86, 0.44, 0.62), Vector3(0.0, 0.22, 0.0), olive)
	# 木板横缝（前后两道略深凹槽色条，俯视角侧看有木板感）
	for yy in [0.14, 0.30]:
		_box(self, Vector3(0.87, 0.018, 0.632), Vector3(0.0, yy, 0.0), olive_dk)
	# 四条角铁与两道打包铁箍
	for xx in [-0.42, 0.42]:
		_box(self, Vector3(0.05, 0.45, 0.635), Vector3(xx, 0.225, 0.0), metal)
	for xx in [-0.24, 0.24]:
		_box(self, Vector3(0.055, 0.45, 0.638), Vector3(xx, 0.225, 0.0), Color(0.26, 0.27, 0.26))

	# 铰链盖：轴放在箱体 +Z 后沿 (0, 0.44, 0.31)，开盖绕局部 X 正转 1.85 rad 向后上方翻开
	lid = Node3D.new()
	lid.position = Vector3(0.0, 0.44, 0.31)
	add_child(lid)
	_box(lid, Vector3(0.88, 0.08, 0.64), Vector3(0.0, 0.04, -0.31), olive.lightened(0.06))
	# 顶面两道铁箍与白色医疗十字涂装（作为盖子的子节点随盖翻开）
	for xx in [-0.24, 0.24]:
		_box(lid, Vector3(0.055, 0.086, 0.65), Vector3(xx, 0.04, -0.31), Color(0.26, 0.27, 0.26))
	_box(lid, Vector3(0.26, 0.008, 0.085), Vector3(0.0, 0.084, -0.31), Color(0.90, 0.91, 0.86))
	_box(lid, Vector3(0.085, 0.008, 0.26), Vector3(0.0, 0.084, -0.31), Color(0.90, 0.91, 0.86))
	# 前侧金属锁扣
	_box(self, Vector3(0.12, 0.11, 0.03), Vector3(0.0, 0.41, -0.32), Color(0.58, 0.50, 0.28))

	# 地面琥珀脉冲光圈
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.06
	tm.rings = 40
	tm.ring_segments = 10
	_ring.mesh = tm
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1.0, 0.78, 0.26, 0.75)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring.material_override = _ring_mat
	_ring.scale = Vector3(1.0, 0.06, 1.0)
	_ring.position = Vector3(0.0, 0.05, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	# 顶部浮动琥珀菱形信标（俯视角一眼识别未搜刮点）
	_beacon = MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.24, 0.32, 0.24)
	_beacon.mesh = pm
	_beacon.position = Vector3(0.0, 1.12, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.82, 0.32)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.72, 0.22)
	bmat.emission_energy_multiplier = 1.4
	_beacon.material_override = bmat
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon)


func _box(parent: Node, sz: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.86
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t += delta
	if looted:
		return
	if _beacon != null:
		_beacon.rotation.y += delta * 1.8
		_beacon.position.y = 1.12 + sin(_t * 2.4) * 0.08
	if _ring != null and _ring_mat != null:
		var pulse := 0.5 + 0.5 * sin(_t * 3.0)
		_ring_mat.albedo_color.a = 0.40 + 0.38 * pulse + 0.22 * search_p
		var sc := 1.0 + 0.06 * pulse
		_ring.scale = Vector3(sc, 0.06, sc)
	# 开盖后保持敞开；未开盖前只有极轻微松扣晃动
	if lid != null and not lid_open:
		lid.rotation.x = 0.0 if search_p <= 0.01 else (0.025 + 0.015 * sin(_t * 28.0)) * minf(search_p * 3.0, 1.0)
	if _ring_mat != null and search_p > 0.01:
		_ring_mat.albedo_color = _ring_mat.albedo_color.lerp(Color(0.45, 1.0, 0.52, 0.85), clampf(search_p, 0.0, 1.0))


func set_search_progress(p: float) -> void:
	search_p = clampf(p, 0.0, 1.0)


func open_lid() -> void:
	if lid_open:
		return
	lid_open = true
	if _beacon != null:
		_beacon.visible = false
	if lid != null:
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(lid, "rotation:x", 1.85, 0.32)


func open_up() -> void:
	if looted:
		return
	looted = true
	search_p = 1.0
	lid_open = true
	if _beacon != null:
		_beacon.visible = false
	if _ring != null:
		_ring.visible = false
	if lid != null and lid.rotation.x < 1.5:
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(lid, "rotation:x", 1.85, 0.46)
