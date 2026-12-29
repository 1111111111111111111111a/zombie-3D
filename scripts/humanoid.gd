class_name Humanoid
extends Node3D
## 程序化低模人形：用方盒拼出躯干/头/四肢，关节为 Node3D 枢轴，动作全靠代码驱动。
## 模型正面朝 -Z（与 Godot 的 look_at 一致）：肩膀旋转 x 为正 = 手臂向前摆。

var kind := "player"        # player / walker / brute
var mats: Array = []        # 本角色独占材质，用于死亡淡出
var root_visual: Node3D
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
var weapon: Node3D

var run_ratio := 0.0
var run_phase := 0.0
var attack_t := -1.0
var attack_dur := 0.42
var hit_t := -1.0
var dead := false
var _dead_t := 0.0
var _t := 0.0
var hunch := 0.0
var _rng := RandomNumberGenerator.new()


func build(k: String) -> void:
	kind = k
	_rng.seed = hash(k) + 17
	var p := _palette(k)
	hunch = 0.0 if k == "player" else 0.30

	root_visual = Node3D.new()
	root_visual.name = "Visual"
	add_child(root_visual)

	# 骨盆
	pelvis = _node(root_visual, Vector3(0.0, 0.90, 0.0))
	_box(pelvis, Vector3(0.36, 0.20, 0.24), Vector3(0.0, 0.0, 0.0), p["pants_dark"])

	# 躯干（枢轴在腰）
	torso = _node(root_visual, Vector3(0.0, 1.00, 0.0))
	_box(torso, Vector3(0.44, 0.50, 0.26), Vector3(0.0, 0.28, 0.0), p["shirt"])
	_box(torso, Vector3(0.40, 0.09, 0.25), Vector3(0.0, 0.05, 0.0), p["belt"])
	_box(torso, Vector3(0.50, 0.11, 0.27), Vector3(0.0, 0.50, 0.0), p["shirt"])

	# 头
	head = _node(torso, Vector3(0.0, 0.58, 0.0))
	_box(head, Vector3(0.26, 0.27, 0.26), Vector3(0.0, 0.15, 0.0), p["skin"])
	_box(head, Vector3(0.285, 0.09, 0.285), Vector3(0.0, 0.285, 0.0), p["hair"])
	_box(head, Vector3(0.285, 0.17, 0.055), Vector3(0.0, 0.20, 0.13), p["hair"])
	var eye_col: Color = p["eye"]
	var eye_em: Color = p.get("eye_glow", Color(0, 0, 0))
	_box(head, Vector3(0.05, 0.04, 0.02), Vector3(-0.062, 0.16, -0.132), eye_col, 0.0, 0.9, eye_em)
	_box(head, Vector3(0.05, 0.04, 0.02), Vector3(0.062, 0.16, -0.132), eye_col, 0.0, 0.9, eye_em)
	_box(head, Vector3(0.11, 0.035, 0.02), Vector3(0.0, 0.065, -0.132), p["mouth"])

	# 左臂（丧尸左袖撕烂，露出皮肤）
	arm_l = _node(torso, Vector3(-0.30, 0.46, 0.0))
	var sleeve_l: Color = p["sleeve"] if k == "player" else p["skin"]
	_box(arm_l, Vector3(0.12, 0.30, 0.12), Vector3(0.0, -0.15, 0.0), sleeve_l)
	fore_l = _node(arm_l, Vector3(0.0, -0.30, 0.0))
	_box(fore_l, Vector3(0.11, 0.26, 0.11), Vector3(0.0, -0.13, 0.0), sleeve_l)
	_box(fore_l, Vector3(0.10, 0.12, 0.10), Vector3(0.0, -0.32, 0.0), p["skin"])

	# 右臂 + 手
	arm_r = _node(torso, Vector3(0.30, 0.46, 0.0))
	_box(arm_r, Vector3(0.12, 0.30, 0.12), Vector3(0.0, -0.15, 0.0), p["sleeve"])
	fore_r = _node(arm_r, Vector3(0.0, -0.30, 0.0))
	_box(fore_r, Vector3(0.11, 0.26, 0.11), Vector3(0.0, -0.13, 0.0), p["sleeve"])
	var hand_r := _node(fore_r, Vector3(0.0, -0.31, 0.0))
	_box(fore_r, Vector3(0.10, 0.12, 0.10), Vector3(0.0, -0.32, 0.0), p["skin"])

	# 腿
	leg_l = _node(root_visual, Vector3(-0.11, 0.90, 0.0))
	_box(leg_l, Vector3(0.155, 0.42, 0.17), Vector3(0.0, -0.21, 0.0), p["pants"])
	shin_l = _node(leg_l, Vector3(0.0, -0.42, 0.0))
	_box(shin_l, Vector3(0.135, 0.36, 0.145), Vector3(0.0, -0.18, 0.0), p["pants"])
	_box(shin_l, Vector3(0.145, 0.12, 0.26), Vector3(0.0, -0.42, -0.045), p["boots"])

	leg_r = _node(root_visual, Vector3(0.11, 0.90, 0.0))
	_box(leg_r, Vector3(0.155, 0.42, 0.17), Vector3(0.0, -0.21, 0.0), p["pants"])
	shin_r = _node(leg_r, Vector3(0.0, -0.42, 0.0))
	_box(shin_r, Vector3(0.135, 0.36, 0.145), Vector3(0.0, -0.18, 0.0), p["pants"])
	_box(shin_r, Vector3(0.145, 0.12, 0.26), Vector3(0.0, -0.42, -0.045), p["boots"])

	if k == "player":
		# 背包 + 卷起的睡袋
		_box(torso, Vector3(0.34, 0.40, 0.17), Vector3(0.0, 0.26, 0.21), p["pack"])
		_box(torso, Vector3(0.36, 0.07, 0.19), Vector3(0.0, 0.40, 0.21), p["pack_dark"])
		var roll := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.075
		cm.bottom_radius = 0.075
		cm.height = 0.42
		cm.radial_segments = 8
		roll.mesh = cm
		roll.material_override = _mat(p["roll"], 0.95)
		roll.rotation.z = PI * 0.5
		roll.position = Vector3(0.0, 0.52, 0.21)
		torso.add_child(roll)
		# 柴刀（挂在右手）
		weapon = _node(hand_r, Vector3(0.0, -0.02, 0.0))
		_box(weapon, Vector3(0.048, 0.20, 0.055), Vector3(0.0, 0.02, 0.0), p["grip"])
		_box(weapon, Vector3(0.055, 0.03, 0.10), Vector3(0.0, -0.07, 0.0), p["grip"])
		_box(weapon, Vector3(0.026, 0.56, 0.105), Vector3(0.0, -0.37, 0.012), p["blade"], 0.65, 0.35)
		_box(weapon, Vector3(0.030, 0.10, 0.14), Vector3(0.0, -0.66, 0.030), p["blade"], 0.65, 0.35)
	else:
		# 丧尸：胸口血渍 + 破布条
		_box(torso, Vector3(0.22, 0.16, 0.022), Vector3(-0.06, 0.30, -0.135), p["blood"])
		_box(torso, Vector3(0.10, 0.12, 0.022), Vector3(0.14, 0.18, -0.135), p["blood"])
		_box(torso, Vector3(0.12, 0.20, 0.022), Vector3(0.02, 0.40, 0.135), p["blood"])
		if k == "walker":
			# 破烂下摆
			_box(torso, Vector3(0.20, 0.16, 0.02), Vector3(-0.10, 0.02, -0.135), p["shirt_dark"])
			_box(torso, Vector3(0.14, 0.10, 0.02), Vector3(0.12, 0.03, 0.135), p["shirt_dark"])


func _palette(k: String) -> Dictionary:
	if k == "player":
		return {
			"skin": Color(0.80, 0.62, 0.45), "hair": Color(0.13, 0.11, 0.09),
			"shirt": Color(0.24, 0.30, 0.20), "sleeve": Color(0.22, 0.27, 0.18),
			"belt": Color(0.14, 0.11, 0.08), "pants": Color(0.20, 0.22, 0.26),
			"pants_dark": Color(0.16, 0.18, 0.21), "boots": Color(0.15, 0.11, 0.08),
			"pack": Color(0.36, 0.28, 0.19), "pack_dark": Color(0.26, 0.20, 0.13),
			"roll": Color(0.44, 0.24, 0.18),
			"grip": Color(0.20, 0.13, 0.09), "blade": Color(0.76, 0.78, 0.82),
			"eye": Color(0.05, 0.05, 0.05), "mouth": Color(0.25, 0.12, 0.10),
			"blood": Color(0.30, 0.06, 0.05),
		}
	if k == "brute":
		return {
			"skin": Color(0.30, 0.37, 0.27), "hair": Color(0.08, 0.08, 0.07),
			"shirt": Color(0.25, 0.23, 0.21), "sleeve": Color(0.22, 0.20, 0.18),
			"shirt_dark": Color(0.18, 0.16, 0.15),
			"belt": Color(0.10, 0.09, 0.08), "pants": Color(0.17, 0.16, 0.15),
			"pants_dark": Color(0.13, 0.12, 0.12), "boots": Color(0.10, 0.09, 0.08),
			"eye": Color(1.0, 0.30, 0.12), "eye_glow": Color(1.0, 0.25, 0.08),
			"mouth": Color(0.22, 0.04, 0.04), "blood": Color(0.26, 0.05, 0.04),
		}
	return {
		"skin": Color(0.42, 0.50, 0.34), "hair": Color(0.10, 0.09, 0.08),
		"shirt": Color(0.47, 0.44, 0.37), "sleeve": Color(0.43, 0.40, 0.34),
		"shirt_dark": Color(0.36, 0.34, 0.29),
		"belt": Color(0.14, 0.12, 0.10), "pants": Color(0.28, 0.26, 0.24),
		"pants_dark": Color(0.22, 0.20, 0.19), "boots": Color(0.16, 0.14, 0.12),
		"eye": Color(1.0, 0.32, 0.14), "eye_glow": Color(1.0, 0.28, 0.10),
		"mouth": Color(0.20, 0.04, 0.04), "blood": Color(0.32, 0.05, 0.04),
	}


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _mat(col: Color, rough: float = 0.92, metallic: float = 0.0, emission: Color = Color(0, 0, 0)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emission.r + emission.g + emission.b > 0.001:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.8
	mats.append(m)
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, metallic: float = 0.0, rough: float = 0.92, emission: Color = Color(0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, rough, metallic, emission)
	mi.position = pos
	parent.add_child(mi)
	return mi


func play_attack(dur: float = 0.42) -> void:
	attack_t = dur
	attack_dur = dur


func play_hit() -> void:
	hit_t = 0.20


func die() -> void:
	dead = true
	_dead_t = 0.0
	attack_t = -1.0
	hit_t = 0.0


func set_alpha(a: float) -> void:
	for m in mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := mm.albedo_color
		c.a = a
		mm.albedo_color = c


func _process(delta: float) -> void:
	if dead:
		_dead_t += delta
		var dp := clampf(_dead_t / 0.5, 0.0, 1.0)
		root_visual.rotation.x = 1.46 * (1.0 - pow(1.0 - dp, 2.0))
		root_visual.position.y = -0.06 * dp
		# 膝盖微软
		leg_l.rotation.x = -0.25 * dp
		leg_r.rotation.x = 0.18 * dp
		arm_l.rotation.x = 0.6 * dp
		arm_r.rotation.x = 0.75 * dp
		return

	_t += delta
	if run_ratio > 0.03:
		run_phase += delta * (7.0 + 5.0 * run_ratio)
	var sw := sin(run_phase) * 0.82 * run_ratio
	var r := run_ratio

	# 腿
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	shin_l.rotation.x = -maxf(0.0, -sin(run_phase)) * 0.85 * r
	shin_r.rotation.x = -maxf(0.0, sin(run_phase)) * 0.85 * r

	# 身体起伏 + 呼吸
	root_visual.position.y = absf(sin(run_phase)) * 0.05 * r + sin(_t * 1.9) * 0.008
	root_visual.rotation.x = 0.0

	# 手臂基础角
	var base_x := 0.24
	if kind != "player":
		base_x = 1.15
	var a_l := base_x - sw * 0.72
	var a_r := base_x + sw * 0.72
	fore_l.rotation.x = -0.22 - maxf(0.0, sw) * 0.35
	fore_r.rotation.x = -0.30 - maxf(0.0, -sw) * 0.35

	# 躯干
	var lean := -0.12 * r - hunch
	var twist := 0.0
	if hit_t > 0.0:
		hit_t -= delta
		lean += 0.22 * sin(clampf(hit_t / 0.20, 0.0, 1.0) * PI)

	if attack_t > 0.0:
		attack_t -= delta
		var p := 1.0 - clampf(attack_t / attack_dur, 0.0, 1.0)
		if p < 0.34:
			var q := smoothstep(0.0, 0.34, p)
			arm_r.rotation = Vector3(base_x, 0.0, 0.0).lerp(Vector3(-2.15, -0.25, -0.30), q)
			fore_r.rotation.x = lerpf(-0.30, -0.55, q)
			twist = lerpf(0.0, 0.38, q)
		else:
			var q2 := smoothstep(0.34, 0.62, p)
			arm_r.rotation = Vector3(-2.15, -0.25, -0.30).lerp(Vector3(0.95, 0.25, 0.20), q2)
			fore_r.rotation.x = lerpf(-0.55, 0.15, q2)
			twist = lerpf(0.38, -0.55, q2)
		lean -= 0.16 * sin(p * PI)
	arm_l.rotation = Vector3(a_l, 0.0, 0.06)
	if attack_t <= 0.0:
		arm_r.rotation = Vector3(a_r, 0.0, -0.06)

	torso.rotation.x = lean
	torso.rotation.y = twist
	head.rotation.x = -lean * 0.55