extends Node3D
## v0.53 地面尸体（复用主角人类建模摆成瘫软仰躺姿势后冻结动作，去背包、配血泊与掉在旁边的背包道具）
## 原点位于躯干中段地面投影，头朝局部 +Z 方向；chest_world() 提供给丧尸嘴/手对齐的胸腹撕咬点。

var body: Humanoid = null
var _chest_local := Vector3(0.0, 0.20, 0.30)
var _body_base_pos := Vector3.ZERO
var _jostle_t := -1.0
var _jostle_dir := Vector3.ZERO


func setup(cpos: Vector3, yaw_rad: float, seed_v: int = 0) -> void:
	position = Vector3(cpos.x, 0.0, cpos.z)
	rotation.y = yaw_rad

	body = Humanoid.new()
	body.name = "Body"
	add_child(body)
	body.hide_backpack = true
	body.build("player")
	if body.weapon != null:
		body.weapon.visible = false

	# 瘫软不对称仰躺：一手外甩微屈肘、一手半搭在腹侧、头偏向一侧、双腿略分开微屈膝
	var flip := 1.0 if (seed_v % 2 == 0) else -1.0
	var pose: Array = [
		0.03, 0.06 * flip, -0.04,
		0.10, 0.44 * flip, 0.16 * flip,
		0.16 if flip > 0.0 else 0.10, 0.0, (-0.32 if flip > 0.0 else -0.20), 0.30,
		0.10 if flip < 0.0 else 0.14, 0.0, (0.38 if flip < 0.0 else 0.32), 0.40,
		0.02, -0.10, 0.08,
		-0.03, 0.13, 0.04,
		0.085, 0.0, 0.03, -0.04, 0.04, 0.0,
	]
	var q: Quaternion = body._lie_q(true, -0.16 + 0.05 * flip)   # 抵消默认侧翻角，身体平躺在草地上
	body._zpose_apply(pose, q)
	body.set_process(false)
	body.set_physics_process(false)
	if body.skin_rig != null:
		body.skin_rig._process(0.0)
		body.skin_rig._process(0.0)

	# 计算刚体网格在自身局部空间的最低 Y，把尸体抬到贴地不陷地（离地约 1.6cm）
	var boxes: Array = []
	_collect_boxes(body, boxes)
	var min_y := 0.0
	if boxes.size() > 0:
		min_y = (boxes[0] as AABB).position.y
		for b in boxes:
			min_y = minf(min_y, (b as AABB).position.y)
	body.position.y += (0.016 - min_y)
	body.position.z -= 0.96   # 躯干居中：Corpse3D 原点落在胸腹下，头在 +Z 约 0.65m、脚在 -Z 约 0.85m

	# 胸口撕咬点：torso 原点沿躯干上端前移 0.26m，贴合身体表面
	if body.torso != null:
		var cw := body.torso.to_global(Vector3(0.0, 0.26, -0.05))
		_chest_local = to_local(cw)
		_chest_local.y = maxf(_chest_local.y, 0.18)

	_body_base_pos = body.position
	_build_blood_and_wound()
	_build_dropped_pack()


func chest_world() -> Vector3:
	return global_transform * _chest_local


func _collect_boxes(n: Node, out: Array) -> void:
	if n is MeshInstance3D and n.is_visible_in_tree():
		if not ("/SkinRig/" in str(n.get_path())) and not (body.weapon != null and body.weapon.is_ancestor_of(n)):
			var b: AABB = (global_transform.affine_inverse() * n.global_transform) * n.get_aabb()
			out.append(b)
	for c in n.get_children():
		_collect_boxes(c, out)


func _disc(pos_l: Vector3, sx: float, sz: float, col: Color, rot_y: float = 0.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 18
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.scale = Vector3(sx, 0.006, sz)
	mi.position = pos_l
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.38
	mi.material_override = m
	add_child(mi)
	return mi


func _build_blood_and_wound() -> void:
	var blood_dark := Color(0.31, 0.02, 0.026, 1.0)
	var blood_mid := Color(0.32, 0.028, 0.03, 1.0)
	# 胸背下大面积暗红血泊 + 头部下方血滩 + 向外拖曳的血痕（y 稍错开避免深度闪烁）
	_disc(Vector3(0.0, 0.007, _chest_local.z - 0.05), 0.52, 0.62, blood_dark)
	_disc(Vector3(0.20, 0.009, _chest_local.z + 0.30), 0.30, 0.34, blood_dark, 0.4)
	_disc(Vector3(-0.24, 0.011, _chest_local.z - 0.32), 0.24, 0.16, blood_mid, -0.5)
	_disc(Vector3(0.36, 0.012, _chest_local.z - 0.15), 0.30, 0.09, blood_mid, 0.35)
	_disc(Vector3(-0.40, 0.013, _chest_local.z + 0.22), 0.22, 0.075, blood_mid, -0.3)
	# 胸口撕裂血肉痕（略高于身体表面，俯视角一眼看出正在被啃食的位置）
	var sp := SphereMesh.new()
	sp.radius = 0.13
	sp.height = 0.26
	sp.radial_segments = 14
	sp.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sp
	mi.scale = Vector3(1.0, 0.35, 1.45)
	mi.position = _chest_local + Vector3(0.0, -0.01, 0.0)
	mi.rotation.y = 0.25
	mi.material_override = _std_mat(Color(0.28, 0.02, 0.025))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_dropped_pack() -> void:
	# 掉在尸体旁边草地上的背包（解释尸体没背背包）
	var root_p := Node3D.new()
	add_child(root_p)
	root_p.position = Vector3(-0.62, 0.11, _chest_local.z - 0.42)
	root_p.rotation = Vector3(0.18, 0.55, 0.28)
	var pack_c := Color(0.32, 0.29, 0.21)
	var dark_c := Color(0.23, 0.20, 0.15)
	_box_prop(root_p, Vector3(0.30, 0.18, 0.36), Vector3.ZERO, pack_c)
	_box_prop(root_p, Vector3(0.32, 0.05, 0.37), Vector3(0.0, 0.10, -0.01), dark_c)
	_box_prop(root_p, Vector3(0.045, 0.035, 0.37), Vector3(-0.09, 0.11, 0.0), dark_c)
	_box_prop(root_p, Vector3(0.045, 0.035, 0.37), Vector3(0.09, 0.11, 0.0), dark_c)


func _box_prop(parent: Node3D, sz: Vector3, pos: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _std_mat(col)
	parent.add_child(mi)


func _std_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.88
	return m

# 被撕咬/扯肉时尸体轻微被扯动一下（阻尼回弹 0.3s 归位，血泊留在地面不动）
func jostle(strength: float = 1.0, from_dir: Vector3 = Vector3.ZERO) -> void:
	if body == null:
		return
	_jostle_t = 0.0
	_jostle_dir = Vector3(from_dir.x, 0.0, from_dir.z).limit_length(1.0)


func _process(delta: float) -> void:
	if body == null:
		return
	if _jostle_t >= 0.0:
		_jostle_t += delta
		if _jostle_t > 0.32:
			_jostle_t = -1.0
			body.position = _body_base_pos
			body.rotation.y = 0.0
			return
		var u := _jostle_t / 0.32
		var osc := sin(u * PI * 3.0) * exp(-u * 3.5)
		body.position = _body_base_pos + _jostle_dir * (0.018 * osc)
		body.rotation.y = 0.028 * osc
