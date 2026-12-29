class_name ResourceNode3D
extends Node3D
## 3D 可采集物：树（砍 3 下倒下给木材）与石头（挖 3 下碎掉给石头）。

signal collected(kind: String, amount: int, pos: Vector3)

var kind := "tree"
var max_hp := 3
var hp := 3
var dead := false

var _pivot: Node3D
var _body: StaticBody3D
var _mats: Array = []
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _shake := 0.0
var _dead_t := 0.0
var _fall_yaw := 0.0
var _opacity := 1.0


func setup(k: String, seed_val: int = 0, size_scale: float = 1.0) -> void:
	kind = k
	_rng.seed = seed_val * 7919 + 13
	max_hp = 3
	hp = max_hp
	add_to_group("resources")

	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	_body = StaticBody3D.new()
	add_child(_body)

	if kind == "tree":
		scale = Vector3.ONE * size_scale
		_build_tree()
	else:
		scale = Vector3.ONE * size_scale
		_build_rock()


func _mat(col: Color, rough: float = 0.95, vcol: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.vertex_color_use_as_albedo = vcol
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats.append(m)
	return m


func _build_tree() -> void:
	# 树干
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.15
	tm.bottom_radius = 0.28
	tm.height = 2.4
	tm.radial_segments = 6
	tm.rings = 1
	trunk.mesh = tm
	trunk.material_override = _mat(Color(0.27, 0.20, 0.14), 0.95)
	trunk.position = Vector3(0.0, 1.2, 0.0)
	_pivot.add_child(trunk)

	# 树冠：三层多面体，逐层偏小偏亮
	var g := _rng.randf_range(-0.03, 0.03)
	var cols := [
		Color(0.14 + g, 0.27 + g, 0.13 + g),
		Color(0.17 + g, 0.32 + g, 0.15 + g),
		Color(0.21 + g, 0.37 + g, 0.17 + g),
	]
	var layers := [[2.45, 1.05], [3.15, 0.82], [3.72, 0.56]]
	for i in layers.size():
		var mi := MeshInstance3D.new()
		mi.mesh = FX3D.faceted_sphere(float(layers[i][1]), 7, 4, 0.22)
		mi.material_override = _mat(cols[i], 0.95, true)
		mi.position = Vector3(_rng.randf_range(-0.14, 0.14), float(layers[i][0]), _rng.randf_range(-0.14, 0.14))
		mi.scale = Vector3(1.0, 0.82, 1.0)
		mi.rotation.y = _rng.randf_range(0.0, TAU)
		_pivot.add_child(mi)

	# 碰撞
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.34
	cyl.height = 2.4
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	cs.position = Vector3(0.0, 1.2, 0.0)
	_body.add_child(cs)


func _build_rock() -> void:
	var gr := _rng.randf_range(-0.03, 0.03)
	var main := MeshInstance3D.new()
	main.mesh = FX3D.faceted_sphere(0.86, 6, 3, 0.26)
	main.material_override = _mat(Color(0.40 + gr, 0.40 + gr, 0.385 + gr), 0.98, true)
	main.scale = Vector3(1.12, 0.74, 1.0)
	main.position = Vector3(0.0, 0.40, 0.0)
	main.rotation.y = _rng.randf_range(0.0, TAU)
	_pivot.add_child(main)
	# 旁边两块小石头
	var offs := [Vector3(0.62, 0.16, 0.28), Vector3(-0.52, 0.13, -0.34)]
	for o in offs:
		var mi := MeshInstance3D.new()
		mi.mesh = FX3D.faceted_sphere(0.32, 5, 3, 0.26)
		mi.material_override = _mat(Color(0.36 + gr, 0.36 + gr, 0.345 + gr), 0.98, true)
		mi.position = o
		mi.rotation.y = _rng.randf_range(0.0, TAU)
		mi.scale = Vector3(1.0, 0.7, 0.9)
		_pivot.add_child(mi)

	var sph := SphereShape3D.new()
	sph.radius = 0.72
	var cs := CollisionShape3D.new()
	cs.shape = sph
	cs.position = Vector3(0.0, 0.42, 0.0)
	_body.add_child(cs)


func hit(dir: Vector3) -> void:
	if dead:
		return
	hp -= 1
	_shake = 1.0
	var d := dir.normalized()
	if kind == "tree":
		var p := global_position + Vector3(0.0, 1.5, 0.0) + d * 0.3
		FX3D.burst(get_parent(), p, Color(0.44, 0.31, 0.19), 12, 4.2, 0.065, 0.5)
		FX3D.burst(get_parent(), p + Vector3(0.0, 0.8, 0.0), Color(0.22, 0.36, 0.16), 10, 3.6, 0.07, 0.8)
	else:
		var p2 := global_position + Vector3(0.0, 0.7, 0.0) + d * 0.55
		FX3D.burst(get_parent(), p2, Color(0.54, 0.54, 0.52), 12, 4.2, 0.065, 0.45)
	if hp <= 0:
		_die(dir)


func _die(dir: Vector3) -> void:
	dead = true
	_dead_t = 0.0
	_fall_yaw = atan2(dir.x, dir.z)
	if _body != null:
		_body.collision_layer = 0
		_body.collision_mask = 0
	for c in _body.get_children():
		if c is CollisionShape3D:
			c.disabled = true
	if kind == "tree":
		collected.emit("wood", 2, global_position + Vector3(0.0, 1.8, 0.0))
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 2.0, 0.0), Color(0.24, 0.38, 0.16), 36, 5.2, 0.09, 0.95, -10.0)
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 0.45, 0.0), Color(0.55, 0.45, 0.30), 18, 4.0, 0.07, 0.6, -9.0)
	else:
		collected.emit("stone", 2, global_position + Vector3(0.0, 1.3, 0.0))
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 0.55, 0.0), Color(0.54, 0.54, 0.52), 34, 5.2, 0.085, 0.75, -13.0)


func set_opacity(a: float) -> void:
	# 树冠挡住玩家时的半透明（只给活着的树用）
	if kind != "tree":
		return
	if absf(a - _opacity) < 0.01:
		return
	_opacity = a
	for m in _mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
		var c := mm.albedo_color
		c.a = a
		mm.albedo_color = c


func set_alpha(a: float) -> void:
	for m in _mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := mm.albedo_color
		c.a = a
		mm.albedo_color = c


func _process(delta: float) -> void:
	_t += delta
	if dead:
		_dead_t += delta
		if kind == "tree":
			var p := clampf(_dead_t / 0.55, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - p, 2.0)
			_pivot.rotation = Vector3(1.48 * e, _fall_yaw, 0.0)
			if _dead_t > 3.2:
				var a := 1.0 - clampf((_dead_t - 3.2) / 1.0, 0.0, 1.0)
				set_alpha(a)
				position.y = -0.45 * (1.0 - a)
				if _dead_t > 4.3:
					queue_free()
		else:
			var p2 := clampf(_dead_t / 0.26, 0.0, 1.0)
			_pivot.scale = Vector3.ONE * maxf(0.01, 1.0 - p2)
			if _dead_t > 0.28:
				queue_free()
		return
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.5)
		_pivot.rotation.z = sin(_t * 43.0) * 0.05 * _shake
		_pivot.rotation.x = sin(_t * 37.0 + 0.8) * 0.035 * _shake