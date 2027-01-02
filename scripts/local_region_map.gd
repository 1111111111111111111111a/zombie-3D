class_name LocalRegionMap
extends Node3D
## v0.89 划区后程序化生成的局部地图：按区域尺寸（格数×32m）、地形类型与种子生成可进入的 3D 场景。
## 每张局部图建在固定远端 REGION_ORIGIN，同一时间只存在一张；离开时整棵节点释放。

const WR = preload("res://scripts/world_regions.gd")
const REGION_ORIGIN := Vector3(700.0, 0.0, 700.0)
const WALL_H := 3.2

var region: Dictionary = {}
var half := Vector2(32.0, 32.0)
var walk_rect := Rect2(-30.0, -30.0, 60.0, 60.0)   # 局部坐标可走范围
var exit_local := Vector2(0.0, 28.0)              # 南侧出口门位置（局部坐标）
var spawn_points: Array = []
var spawn_local := Vector2(0.0, 28.0)
var map_marks: Array = []            # 局部小地图标记：[Vector2 局部坐标, Color, 半径 m]
var _rng := RandomNumberGenerator.new()
var _w := 64.0
var _h := 64.0


func build(r: Dictionary, _player: Node3D = null) -> void:
	region = r
	name = "LocalRegionMap"
	position = REGION_ORIGIN
	_rng.seed = int(r.get("seed", 12345))
	_w = float(int(r.get("cw", 2)) * 32)
	_h = float(int(r.get("ch", 2)) * 32)
	half = Vector2(_w * 0.5, _h * 0.5)
	walk_rect = Rect2(-half.x + 1.4, -half.y + 1.4, _w - 2.8, _h - 2.8)
	_build_ground()
	_build_perimeter()
	var biome := String(r.get("biome", "wasteland"))
	if biome == "river":
		_build_river()
		# 河岸可走范围缩到水面北侧，出口门按新范围摆在河岸上
		var water_h := maxf(9.0, _h * 0.30)
		var z_water_edge := half.y - water_h
		walk_rect = Rect2(-half.x + 1.4, -half.y + 1.4, _w - 2.8, (z_water_edge - 1.2) - (-half.y + 1.4))
	_build_gate()
	spawn_local = Vector2(0.0, exit_local.y - 5.0)
	map_marks.clear()
	match biome:
		"woods":
			_build_woods()
		"town":
			_build_town()
		"industrial":
			_build_industrial()
		"river":
			_build_riverbank()
		_:
			_build_wasteland()
	_build_groundcover(biome)
	_build_spawn_points()
	# 冷色月光补光：局部地图没有营地探照灯，给一层柔和顶光保证夜景能看清地形与丧尸
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.66, 0.74, 0.92)
	moon.light_energy = 1.15
	moon.rotation_degrees = Vector3(-58.0, 34.0, 0.0)
	moon.shadow_enabled = false
	add_child(moon)
	# 出生点附近再加一盏暖色小灯照亮南侧出口与主角
	var spawn_lamp := OmniLight3D.new()
	spawn_lamp.light_color = Color(0.92, 0.84, 0.68)
	spawn_lamp.light_energy = 1.4
	spawn_lamp.omni_range = maxf(16.0, minf(_w, _h) * 0.75)
	spawn_lamp.position = Vector3(0.0, 5.5, exit_local.y - 6.0)
	add_child(spawn_lamp)


func _mat(col: Color, rough: float = 0.92, emission: Color = Color(0, 0, 0)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emission != Color(0, 0, 0):
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.2
	return m


func _add_box(size: Vector3, col: Color, pos: Vector3, yaw: float = 0.0, collide: bool = false, parent: Node = null, tilt: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col)
	mi.position = pos
	mi.rotation = Vector3(tilt.x, yaw, tilt.z)
	(parent if parent != null else self).add_child(mi)
	if collide:
		_add_box_collider(size, pos, yaw, parent)
	return mi


func _add_box_collider(size: Vector3, pos: Vector3, yaw: float = 0.0, parent: Node = null) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	sb.position = pos
	sb.rotation.y = yaw
	(parent if parent != null else self).add_child(sb)
	return sb


func _add_cyl(radius: float, height: float, col: Color, pos: Vector3, collide: bool = false, parent: Node = null, top_radius: float = -1.0, sides: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col)
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	if collide:
		_add_box_collider(Vector3(radius * 1.7, height, radius * 1.7), pos, 0.0, parent)
	return mi


func _ground_height() -> float:
	return 0.0


# —— 地面 + 碰撞 + 四周挡墙 ——
func _build_ground() -> void:
	var biome := String(region.get("biome", "wasteland"))
	var tint: Color = (WR.BIOMES.get(biome, WR.BIOMES["wasteland"]) as Dictionary).get("ground", Color(0.78, 0.74, 0.66))

	var mi := MeshInstance3D.new()
	mi.name = "RegionGround"
	var pm := PlaneMesh.new()
	pm.size = Vector2(_w, _h)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = load("res://assets/tex/ground.png")
	mat.uv1_scale = Vector3(_w / 4.0, _h / 4.0, 1.0)
	mat.roughness = 1.0
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, 0.0)
	add_child(mi)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(_w, 2.0, _h)
	cs.shape = bs
	cs.position = Vector3(0.0, -1.0, 0.0)
	sb.add_child(cs)
	add_child(sb)


func _build_perimeter() -> void:
	# 四周低矮岩墙 + 碰撞（视觉上明确这是一张独立局部图）
	var rock_cols := [Color(0.34, 0.33, 0.31), Color(0.30, 0.29, 0.27), Color(0.38, 0.36, 0.33)]
	var t := 1.0
	var seg := 3.0
	var n_x := maxi(2, int(ceil(_w / seg)))
	var n_z := maxi(2, int(ceil(_h / seg)))
	for side in 4:
		var horizontal := side % 2 == 0
		var sgn := -1.0 if side < 2 else 1.0
		var length := _w if horizontal else _h
		var count := n_x if horizontal else n_z
		for i in count:
			var along := -length * 0.5 + (float(i) + 0.5) * (length / float(count))
			var px := along if horizontal else sgn * (_w * 0.5 - t * 0.5)
			var pz := sgn * (_h * 0.5 - t * 0.5) if horizontal else along
			var hh := _rng.randf_range(1.2, 2.6)
			var ww := length / float(count) * _rng.randf_range(0.96, 1.06)
			_add_box(Vector3(ww, hh, t * 1.2) if horizontal else Vector3(t * 1.2, hh, ww), rock_cols[i % rock_cols.size()], Vector3(px, hh * 0.5, pz), _rng.randf_range(-0.06, 0.06), false, null, Vector3(_rng.randf_range(-0.05, 0.05), 0.0, _rng.randf_range(-0.05, 0.05)))
		# 碰撞挡墙放在岩墙外侧
		var cpos := Vector3(sgn * (_w * 0.5 + 0.5), WALL_H * 0.5, 0.0) if horizontal else Vector3(0.0, WALL_H * 0.5, sgn * (_h * 0.5 + 0.5))
		var csize := Vector3(_w + 2.0, WALL_H, 1.0) if horizontal else Vector3(1.0, WALL_H, _h + 2.0)
		_add_box_collider(csize, cpos)


func _build_gate() -> void:
	# 南侧出口木门（走到门口即返回营地）
	var gz := walk_rect.position.y + walk_rect.size.y - 1.0
	exit_local = Vector2(0.0, gz)
	var wood := Color(0.42, 0.31, 0.20)
	var wood_dk := Color(0.30, 0.22, 0.14)
	for sx in [-1.0, 1.0]:
		_add_box(Vector3(0.22, 2.7, 0.22), wood_dk, Vector3(sx * 1.6, 1.35, gz), 0.0, true)
	_add_box(Vector3(3.8, 0.22, 0.24), wood_dk, Vector3(0.0, 2.65, gz))
	# 绿色路牌
	_add_box(Vector3(2.0, 0.62, 0.08), Color(0.18, 0.62, 0.32), Vector3(0.0, 2.05, gz))
	_add_box(Vector3(1.1, 0.12, 0.10), Color(0.94, 0.96, 0.90), Vector3(0.0, 2.05, gz - 0.02 * (1.0 if gz < 0.0 else -1.0)))
	# 门口两侧小石灯（暖光点出出口方向）
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.74, 0.42)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	lamp.position = Vector3(0.0, 2.2, gz - 1.4)
	add_child(lamp)


func _build_spawn_points() -> void:
	spawn_points.clear()
	var a := walk_rect.size.x * walk_rect.size.y
	var n := clampi(int(round(a / 900.0)) + 1, 2, 5)
	var guard := 0
	while spawn_points.size() < n and guard < 200:
		guard += 1
		var p := Vector2(
			_rng.randf_range(walk_rect.position.x + 3.0, walk_rect.end.x - 3.0),
			_rng.randf_range(walk_rect.position.y + 3.0, exit_local.y - 6.0))
		# 避开出生点与出口
		if p.distance_to(spawn_local) < 9.0:
			continue
		if absf(p.x) < 3.5 and p.y > exit_local.y - 6.0:
			continue
		var ok := true
		for q in spawn_points:
			if p.distance_to(q) < 7.0:
				ok = false
				break
		if ok:
			spawn_points.append(p)


func _scatter_pos(_min_center_dist: float = 4.0) -> Vector2:
	var p := Vector2.ZERO
	for attempt in 10:
		p = Vector2(
			_rng.randf_range(walk_rect.position.x + 2.0, walk_rect.end.x - 2.0),
			_rng.randf_range(walk_rect.position.y + 2.0, exit_local.y - 3.5))
		if p.distance_to(spawn_local) < 3.6:
			continue
		if absf(p.x) < 2.2 and p.y > exit_local.y - 5.0:
			continue
		return p
	return p


func _tree(pos: Vector2, scale: float = 1.0, dead: bool = false) -> void:
	var th := _rng.randf_range(2.2, 3.4) * scale
	var tr := _rng.randf_range(0.14, 0.24) * scale
	var bark := Color(0.28, 0.21, 0.15).lerp(Color(0.36, 0.29, 0.20), _rng.randf())
	if dead:
		bark = Color(0.24, 0.22, 0.19)
	map_marks.append([pos, Color(0.10, 0.24, 0.12, 0.95), 2.0 if not dead else 1.2])
	_add_cyl(tr, th, bark, Vector3(pos.x, th * 0.5, pos.y), true, null, tr * 0.72, 8)
	if dead:
		for k in 2:
			var ang := _rng.randf_range(0.0, TAU)
			_add_box(Vector3(0.09, 0.09, _rng.randf_range(0.9, 1.6) * scale), bark, Vector3(pos.x, th * 0.78 + float(k) * 0.25, pos.y), ang, false, null, Vector3(_rng.randf_range(-0.5, -0.2), 0.0, 0.0))
		return
	var green := Color(0.13, 0.27, 0.13).lerp(Color(0.20, 0.36, 0.16), _rng.randf())
	for k in 3:
		var cr := _rng.randf_range(1.15, 1.8) * scale * (1.0 - float(k) * 0.18)
		var ch := _rng.randf_range(1.5, 2.1) * scale
		_add_cyl(cr, ch, green.darkened(float(k) * 0.05), Vector3(pos.x + _rng.randf_range(-0.15, 0.15) * scale, th + 0.35 * scale + float(k) * 0.85 * scale, pos.y + _rng.randf_range(-0.15, 0.15) * scale), false, null, 0.0, 7)


func _rock(pos: Vector2, scale: float = 1.0, collide: bool = true) -> void:
	var s := _rng.randf_range(0.55, 1.15) * scale
	var col := Color(0.36, 0.35, 0.33).lerp(Color(0.46, 0.44, 0.40), _rng.randf())
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = s
	sm.height = s * 1.5
	sm.radial_segments = 7
	sm.rings = 4
	mi.mesh = sm
	mi.material_override = _mat(col)
	mi.position = Vector3(pos.x, s * 0.35, pos.y)
	mi.scale = Vector3(_rng.randf_range(0.8, 1.3), _rng.randf_range(0.55, 0.85), _rng.randf_range(0.8, 1.3))
	mi.rotation.y = _rng.randf_range(0.0, TAU)
	add_child(mi)
	if s > 0.7:
		map_marks.append([pos, Color(0.50, 0.49, 0.46, 0.9), s * 1.1])
	if collide and s > 0.7:
		_add_box_collider(Vector3(s * 1.5, s * 1.1, s * 1.5), Vector3(pos.x, s * 0.5, pos.y))


func _barrel(pos: Vector2, col: Color) -> void:
	_add_cyl(0.34, 0.92, col, Vector3(pos.x, 0.46, pos.y), true, null, -1.0, 10)
	map_marks.append([pos, Color(0.72, 0.50, 0.30, 0.95), 0.9])


func _crate(pos: Vector2, scale: float = 1.0) -> void:
	var s := _rng.randf_range(0.8, 1.15) * scale
	_add_box(Vector3(0.95, 0.8, 0.95) * s, Color(0.46, 0.35, 0.22), Vector3(pos.x, 0.4 * s, pos.y), _rng.randf_range(0.0, TAU), true)
	map_marks.append([pos, Color(0.86, 0.68, 0.36, 0.95), 1.1])


# —— 地表点缀：低矮草丛（按地形换色，不做碰撞） ——
func _build_groundcover(biome: String) -> void:
	var area := walk_rect.size.x * walk_rect.size.y
	var n := clampi(int(area / 22.0), 24, 150)
	if biome == "industrial" or biome == "town":
		n = clampi(int(area / 46.0), 16, 70)
	var cols := [Color(0.20, 0.28, 0.14), Color(0.26, 0.30, 0.14), Color(0.32, 0.28, 0.16), Color(0.16, 0.24, 0.13)]
	if biome == "town" or biome == "industrial":
		cols = [Color(0.30, 0.29, 0.25), Color(0.36, 0.32, 0.26), Color(0.24, 0.26, 0.20), Color(0.42, 0.36, 0.26)]
	for i in n:
		var p := _scatter_pos()
		if p.distance_to(spawn_local) < 1.6:
			continue
		var hh := _rng.randf_range(0.22, 0.52)
		var col: Color = cols[_rng.randi() % cols.size()]
		var mi := _add_box(Vector3(_rng.randf_range(0.05, 0.10), hh, _rng.randf_range(0.05, 0.10)), col, Vector3(p.x, hh * 0.5, p.y), _rng.randf_range(0.0, TAU), false, null, Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35)))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# —— 各地形 ——
func _build_wasteland() -> void:
	for i in 4:
		var p := _scatter_pos()
		_tree(p, _rng.randf_range(0.85, 1.1), true)
	for i in 7:
		_rock(_scatter_pos(), _rng.randf_range(0.7, 1.2))
	for i in 3:
		_barrel(_scatter_pos(), Color(0.42, 0.30, 0.20) if i % 2 == 0 else Color(0.30, 0.36, 0.30))
	for i in 3:
		_crate(_scatter_pos())
	for i in 10:
		var p := _scatter_pos()
		_add_box(Vector3(0.06, 0.42, 0.06), Color(0.30, 0.27, 0.16), Vector3(p.x, 0.21, p.y), 0.0, false, null, Vector3(_rng.randf_range(-0.25, 0.25), 0.0, _rng.randf_range(-0.25, 0.25)))


func _build_woods() -> void:
	var area := walk_rect.size.x * walk_rect.size.y
	var n := clampi(int(round(area / 18.0)), 16, 120)
	var placed: Array = []
	# 先在出生点周围 4.5–11m 环上放一圈树，进图第一眼就是密林
	for k in 9:
		var ang := (float(k) / 9.0) * TAU + _rng.randf_range(-0.22, 0.22)
		var dd := _rng.randf_range(4.6, 10.5)
		var p0 := spawn_local + Vector2(cos(ang), sin(ang)) * dd
		if p0.x < walk_rect.position.x + 2.0 or p0.x > walk_rect.end.x - 2.0 or p0.y < walk_rect.position.y + 2.0 or p0.y > exit_local.y - 3.0:
			continue
		if absf(p0.x) < 2.4 and p0.y > exit_local.y - 5.0:
			continue
		placed.append(p0)
		_tree(p0, _rng.randf_range(1.0, 1.35))
	var guard := 0
	while placed.size() < n and guard < n * 14:
		guard += 1
		var p := _scatter_pos()
		if p.distance_to(spawn_local) < 3.4:
			continue
		if absf(p.x) < 2.2 and p.y > exit_local.y - 5.0:
			continue
		var ok := true
		for q in placed:
			if p.distance_to(q) < 2.3:
				ok = false
				break
		if ok:
			placed.append(p)
			_tree(p, _rng.randf_range(0.9, 1.4))
	for i in 4:
		_rock(_scatter_pos(), _rng.randf_range(0.6, 1.0))
	for i in 2:
		_crate(_scatter_pos())


func _ruin(cx: float, cz: float, w: float, d: float, yaw: float) -> void:
	map_marks.append([Vector2(cx, cz), Color(0.62, 0.52, 0.40, 0.92), maxf(w, d) * 0.42])
	var wall_cols := [Color(0.40, 0.37, 0.33), Color(0.35, 0.32, 0.29), Color(0.46, 0.42, 0.37)]
	var base_y := 0.06
	# 地板
	_add_box(Vector3(w, 0.12, d), Color(0.30, 0.29, 0.27), Vector3(cx, base_y, cz), yaw)
	var c := cos(yaw)
	var s := sin(yaw)
	var corners := [Vector2(-w * 0.5, -d * 0.5), Vector2(w * 0.5, -d * 0.5), Vector2(w * 0.5, d * 0.5), Vector2(-w * 0.5, d * 0.5)]
	for i in 4:
		if _rng.randf() < 0.22:
			continue   # 塌掉的墙留缺口
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var mid := (a + b) * 0.5
		var seg_len := a.distance_to(b)
		var along_x := absf(a.y - b.y) < 0.01
		var hh := _rng.randf_range(1.5, 2.7)
		var wp := Vector2(cx + mid.x * c - mid.y * s, cz + mid.x * s + mid.y * c)
		var size := Vector3(seg_len, hh, 0.24) if along_x else Vector3(0.24, hh, seg_len)
		_add_box(size, wall_cols[i % wall_cols.size()], Vector3(wp.x, hh * 0.5, wp.y), yaw, true)
	# 残破屋顶横梁
	if _rng.randf() < 0.7:
		_add_box(Vector3(w * 0.9, 0.14, 0.16), Color(0.26, 0.20, 0.15), Vector3(cx, 2.5, cz), yaw, false, null, Vector3(0.0, 0.0, _rng.randf_range(-0.12, 0.12)))


func _build_town() -> void:
	# 东西向街道
	_add_box(Vector3(_w - 2.0, 0.06, 6.0), Color(0.22, 0.22, 0.21), Vector3(0.0, 0.03, 0.0))
	for i in 12:
		var lx := -_w * 0.5 + 4.0 + float(i) * ((_w - 8.0) / 11.0)
		_add_box(Vector3(1.5, 0.045, 0.14), Color(0.66, 0.62, 0.46), Vector3(lx, 0.065, 0.0))
	var n_house := clampi(int(round((_w * _h) / 420.0)), 2, 6)
	var placed: Array = []
	var guard := 0
	while placed.size() < n_house and guard < 80:
		guard += 1
		var bw := _rng.randf_range(6.5, 10.0)
		var bd := _rng.randf_range(5.5, 8.0)
		var px := _rng.randf_range(walk_rect.position.x + bw * 0.5 + 1.0, walk_rect.end.x - bw * 0.5 - 1.0)
		var pz := _rng.randf_range(walk_rect.position.y + bd * 0.5 + 1.0, exit_local.y - bd * 0.5 - 4.0)
		if absf(pz) < bd * 0.5 + 4.5:
			continue   # 不压街道
		if Vector2(px, pz).length() < 11.0:
			continue
		if Vector2(px, pz).distance_to(spawn_local) < 10.0:
			continue
		var rr := Rect2(px - bw * 0.5 - 1.0, pz - bd * 0.5 - 1.0, bw + 2.0, bd + 2.0)
		var ok := true
		for q in placed:
			if (q as Rect2).intersects(rr):
				ok = false
				break
		if ok:
			placed.append(rr)
			_ruin(px, pz, bw, bd, _rng.randf_range(-0.08, 0.08))
	# 废弃汽车（沿街）
	for i in 2:
		var cx := _rng.randf_range(-_w * 0.28, _w * 0.28)
		if i == 1:
			cx += _w * 0.12
		if absf(cx) > _w * 0.5 - 4.0:
			continue
		var cz := _rng.randf_range(-1.6, 1.6)
		var carcol := Color(0.38, 0.24, 0.18) if i == 0 else Color(0.24, 0.30, 0.34)
		_add_box(Vector3(4.0, 0.72, 1.85), carcol, Vector3(cx, 0.62, cz), 0.0, true)
		_add_box(Vector3(2.1, 0.62, 1.65), carcol.darkened(0.12), Vector3(cx - 0.2, 1.25, cz), 0.0)
		for wx in [-1.25, 1.25]:
			for wz in [-0.85, 0.85]:
				_add_cyl(0.34, 0.24, Color(0.08, 0.08, 0.08), Vector3(cx + wx, 0.34, cz + wz), false, null, -1.0, 10).rotation.z = PI * 0.5
	# 路灯杆
	for i in 4:
		var lx2 := -_w * 0.5 + 5.0 + float(i) * ((_w - 10.0) / 3.0)
		_add_cyl(0.09, 4.2, Color(0.22, 0.23, 0.24), Vector3(lx2, 2.1, -3.6), false, null, 0.07, 8)
		_add_box(Vector3(0.9, 0.10, 0.12), Color(0.22, 0.23, 0.24), Vector3(lx2 + 0.4, 4.15, -3.6))
	for i in 3:
		_crate(_scatter_pos())


func _build_industrial() -> void:
	# 中央水泥场
	var pad_w := minf(_w - 14.0, 26.0)
	var pad_h := minf(_h - 16.0, 18.0)
	_add_box(Vector3(pad_w, 0.08, pad_h), Color(0.36, 0.37, 0.37), Vector3(0.0, 0.04, -2.0))
	for i in 4:
		var lx := -pad_w * 0.5 + 2.0 + float(i) * ((pad_w - 4.0) / 3.0)
		_add_box(Vector3(0.16, 0.03, pad_h - 2.0), Color(0.56, 0.54, 0.46), Vector3(lx, 0.09, -2.0))
	# 集装箱
	var cols := [Color(0.48, 0.26, 0.20), Color(0.22, 0.34, 0.44), Color(0.52, 0.44, 0.22), Color(0.24, 0.38, 0.28), Color(0.40, 0.40, 0.42)]
	var n := clampi(int(round((_w * _h) / 320.0)) + 2, 4, 9)
	var placed: Array = []
	var guard := 0
	while placed.size() < n and guard < 90:
		guard += 1
		var cw := _rng.randf_range(3.8, 5.2)
		var cd := 2.1
		var yaw := 0.0 if _rng.randf() < 0.5 else PI * 0.5
		var px := _rng.randf_range(walk_rect.position.x + 4.0, walk_rect.end.x - 4.0)
		var pz := _rng.randf_range(walk_rect.position.y + 4.0, exit_local.y - 5.0)
		if Vector2(px, pz).length() < 7.5:
			continue
		if Vector2(px, pz).distance_to(spawn_local) < 8.0:
			continue
		var rr := Rect2(px - 3.2, pz - 3.2, 6.4, 6.4)
		var ok := true
		for q in placed:
			if (q as Rect2).intersects(rr):
				ok = false
				break
		if not ok:
			continue
		placed.append(rr)
		var size := Vector3(cw, 2.35, cd) if yaw == 0.0 else Vector3(cd, 2.35, cw)
		var col: Color = cols[placed.size() % cols.size()]
		_add_box(size, col, Vector3(px, 1.2, pz), 0.0, true)
		map_marks.append([Vector2(px, pz), col.darkened(0.1), 2.4])
		# 箱体竖楞
		for k in 4:
			var ox := (-0.4 + float(k) * 0.26) * size.x
			_add_box(Vector3(0.06, 2.25, size.z + 0.06), col.darkened(0.16), Vector3(px + ox, 1.2, pz))
	# 储罐
	for sx in [-1.0, 1.0]:
		var tx: float = float(sx) * (pad_w * 0.5 - 4.0)
		if absf(tx) > _w * 0.5 - 3.0:
			continue
		var tz := _h * 0.5 - 7.0
		if tz > exit_local.y - 4.0:
			tz = -_h * 0.5 + 6.0
		_add_cyl(1.45, 3.4, Color(0.44, 0.46, 0.48), Vector3(tx, 1.7, tz), true, null, -1.0, 12)
		_add_cyl(1.5, 0.16, Color(0.30, 0.31, 0.33), Vector3(tx, 3.45, tz), false, null, -1.0, 12)
	# 铁桶与围栏
	for i in 8:
		_barrel(_scatter_pos(), Color(0.44, 0.28, 0.18) if i % 3 == 0 else Color(0.26, 0.34, 0.40))
	for i in 3:
		_crate(_scatter_pos())


func _build_river() -> void:
	# 南侧河面（占整张图高度约 30%，最窄 9m）；可走范围由 build() 统一收紧
	var water_h := maxf(9.0, _h * 0.30)
	var z_water_edge := half.y - water_h
	# 泥滩
	_add_box(Vector3(_w, 0.05, water_h + 2.0), Color(0.30, 0.25, 0.18), Vector3(0.0, 0.025, z_water_edge + water_h * 0.5 - 0.5))
	# 水面
	var wmi := MeshInstance3D.new()
	var wpm := PlaneMesh.new()
	wpm.size = Vector2(_w, water_h + 1.0)
	wmi.mesh = wpm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.10, 0.28, 0.38, 0.86)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.18
	wmat.metallic = 0.25
	wmi.material_override = wmat
	wmi.position = Vector3(0.0, 0.12, z_water_edge + water_h * 0.5)
	add_child(wmi)
	# 水边碰撞（挡住玩家不走进河里）
	_add_box_collider(Vector3(_w + 2.0, 2.0, 1.0), Vector3(0.0, 1.0, z_water_edge - 0.6))
	# 对岸远景
	_add_box(Vector3(_w, 2.2, 3.0), Color(0.20, 0.24, 0.20), Vector3(0.0, 1.1, half.y - 1.6))



func _build_riverbank() -> void:
	# 河岸：北侧内陆，南侧浅水；出口门在水岸北侧边缘
	var z_edge := walk_rect.position.y + walk_rect.size.y
	for i in 6:
		var p := Vector2(_rng.randf_range(walk_rect.position.x + 3.0, walk_rect.end.x - 3.0), _rng.randf_range(z_edge - 2.2, z_edge - 0.4))
		_add_box(Vector3(0.10, _rng.randf_range(0.8, 1.4), 0.10), Color(0.36, 0.40, 0.24), Vector3(p.x, 0.5, p.y), 0.0, false, null, Vector3(_rng.randf_range(-0.18, 0.18), 0.0, _rng.randf_range(-0.18, 0.18)))
	for i in 5:
		_rock(_scatter_pos(), _rng.randf_range(0.6, 1.05))
	for i in 6:
		_tree(_scatter_pos(), _rng.randf_range(0.8, 1.15))
	for i in 3:
		_crate(_scatter_pos())
	for i in 2:
		_barrel(_scatter_pos(), Color(0.30, 0.38, 0.44))
