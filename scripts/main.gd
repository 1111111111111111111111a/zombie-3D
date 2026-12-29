extends Node3D
## 《废土孤影》3D 原型 · 第一章试验场
## 俯视 3D 镜头，程序化低模角色与场景。加 `-- --demo` 走自动演示（配 --write-movie 录屏）。

const WORLD_SIZE := 96.0
const CAM_OFFSET := Vector3(0.0, 9.8, 8.0)
const CAM_LOOK_Y := 1.1
# 移动时镜头滞后缓动（v0.14）：镜头目标点往速度反方向拖 CAM_LAG_TIME 秒·移速（跑满速约拖后 0.17m ≈ 镜头距离的 1.4%）
# 觉得影响操作把它改成 false 就完全关闭
const CAM_LAG_ENABLED := true
const CAM_LAG_TIME := 0.03

const ROAD_PTS := [
	Vector2(-48, 9), Vector2(-34, 6), Vector2(-22, 3.5), Vector2(-11, 2.2), Vector2(-3, 1.0), Vector2(4, -0.8),
	Vector2(9, -5), Vector2(13, -11), Vector2(20, -19), Vector2(30, -27), Vector2(48, -36),
]

var rng := RandomNumberGenerator.new()
var player: Player3D
var cam: Camera3D
var hud: Hud3D
var demo: DemoBot
var tree_demo: ResourceNode3D
var rock_demo: ResourceNode3D
var kills := 0
var demo_mode := false
var showcase_mode := false
var faceshot_mode := false
var hairshot_mode := false
var _hair_t := 0.0
var _face_t := 0.0
var topmove_mode := false   # v0.14 俯视角移动演示（--topmove）：走正式游戏镜头 + HUD，脚本驱动走/斜切/掉头/跑/停
var _topmove_t := 0.0
var topgather_mode := false # v0.15 俯视角采集演示（--topgather）：正式镜头 + HUD，砍树 → 挖矿（中断保留 50%）→ 重采崩裂
var topidle_mode := false   # v0.15 俯视角待机演示（--topidle）：正式镜头 + HUD，原地站 7.5s 看微动
var _topidle_t := 0.0
var topcrouch_mode := false  # v0.17 俯视角蹲伏演示（--topcrouch）：正式镜头 + HUD，站 → 下蹲 → 蹲姿待机 → 蹲走/蹲着转向 → 起身
var _topcrouch_t := 0.0
var topslash_mode := false    # v0.17 俯视角挥砍演示（--topslash）：正式镜头 + HUD，原地朝左前下方连挥 3 刀，看战斗挥砍的动作与刀光
var _topslash_t := 0.0
var _topslash_swung := 0
var zomdemo_mode := false   # v0.19 怪物建模展示（--zomdemo）：无 HUD，镜头绕走尸/冲撞者近景扫一圈 + 挥抓动作
var _zomdemo_t := 0.0
var _zom_w: Zombie3D = null
var _zom_b: Zombie3D = null
var _zom_atk := 0
var topkick_mode := false    # v0.18 俯视角踢击演示（--topkick）：正式镜头 + HUD，跑向丧尸 → 蹬踢 → 后空翻落地退两步 → 丧尸趔趄退两步
var _topkick_t := 0.0
var _topkick_z: Zombie3D = null
var _topkick_started := false
var _topg_t := 0.0
var _topg_stage := 0
var _sfx_pick: AudioStreamPlayer
var _showcase_t := 0.0
var _showcase_atk := 1.0
const GATHER_T := 18.9   # 砍树/挖矿段起点
var _gather_stage := 0
var _gather_atk := 0.0
var _gather_t := 0.0
var _gather_started := false
var is_tree_ok := true
var _cam_pos := Vector3.ZERO
var _shake := 0.0
var _time := 0.0
var _tree_positions: Array = []
var _rock_positions: Array = []
var _trees: Array = []


func _ready() -> void:
	rng.seed = 20261229
	demo_mode = "--demo" in OS.get_cmdline_user_args()
	showcase_mode = "--showcase" in OS.get_cmdline_user_args()
	faceshot_mode = "--faceshot" in OS.get_cmdline_user_args()
	hairshot_mode = "--hairshot" in OS.get_cmdline_user_args()
	if "--hairshot2" in OS.get_cmdline_user_args():
		hairshot_mode = true
		_hair_t = 1.999
	if "--hairshot3" in OS.get_cmdline_user_args():
		hairshot_mode = true
		_hair_t = 3.999
	topmove_mode = "--topmove" in OS.get_cmdline_user_args()
	topgather_mode = "--topgather" in OS.get_cmdline_user_args()
	topidle_mode = "--topidle" in OS.get_cmdline_user_args()
	topcrouch_mode = "--topcrouch" in OS.get_cmdline_user_args()
	topslash_mode = "--topslash" in OS.get_cmdline_user_args()
	topkick_mode = "--topkick" in OS.get_cmdline_user_args()
	zomdemo_mode = "--zomdemo" in OS.get_cmdline_user_args()
	_build_env()
	_build_ground()
	_build_grass()
	_build_props()
	_build_scatter()
	_spawn_player()
	if topkick_mode:
		# 沿土路往西 4.6m 处放一只普通游荡丧尸（不强制追击，玩家跑过去它才察觉）
		_topkick_z = spawn_zombie("walker", Vector3(-4.49, 0.0, -1.01), false)
	if zomdemo_mode:
		player.demo_control = true
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.global_position = Vector3(0.0, 0.0, 12.0)
		_zom_w = spawn_zombie("walker", Vector3(-0.78, 0.0, -1.55), false)
		_zom_b = spawn_zombie("brute", Vector3(1.05, 0.0, -2.10), false)
		if _zom_w != null:
			_zom_w.player = null
			_zom_w.yaw = PI + 0.12
			_zom_w.rotation.y = _zom_w.yaw
			if _zom_w._bar != null:
				_zom_w._bar.visible = false
		if _zom_b != null:
			_zom_b.player = null
			_zom_b.yaw = PI - 0.25
			_zom_b.rotation.y = _zom_b.yaw
			if _zom_b._bar != null:
				_zom_b._bar.visible = false
	_build_camera()
	_build_hud()
	if zomdemo_mode:
		hud.visible = false
	if not showcase_mode:
		_sfx_pick = AudioStreamPlayer.new()
		_sfx_pick.stream = load("res://assets/audio/pickup.wav")
		_sfx_pick.volume_db = -6.0
		add_child(_sfx_pick)
	if showcase_mode:
		hud.visible = false
		if "--gait" in OS.get_cmdline_user_args():
			_showcase_t = 8.0   # 预览用：直接跳到走/跑跟拍段
		if "--crouch" in OS.get_cmdline_user_args():
			_showcase_t = 12.0  # 预览用：直接跳到蹲伏段落
		if "--gather" in OS.get_cmdline_user_args():
			_showcase_t = 18.85  # 预览用：直接跳到砍树/挖矿段落
	if demo_mode:
		hud.title_alpha = 1.0
		var tw := create_tween()
		tw.tween_interval(1.5)
		tw.tween_property(hud, "title_alpha", 0.0, 0.9)
		demo = DemoBot.new()
		demo.name = "DemoBot"
		add_child(demo)
		demo.setup(self)


# —————————————————— 环境 ——————————————————

func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.15, 0.23, 0.42)
	sm.sky_horizon_color = Color(0.90, 0.62, 0.40)
	sm.sky_curve = 0.12
	sm.ground_bottom_color = Color(0.09, 0.09, 0.08)
	sm.ground_horizon_color = Color(0.50, 0.40, 0.30)
	sm.sun_angle_max = 8.0
	sm.sun_curve = 0.1
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.66
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.59, 0.52)
	env.fog_light_energy = 0.6
	env.fog_density = 0.004
	env.fog_sky_affect = 0.2
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.90, 0.76)
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-46.0, -40.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.6
	add_child(sun)


func _build_ground() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/tex/ground.png")
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(WORLD_SIZE, 2.0, WORLD_SIZE)
	cs.shape = bs
	cs.position = Vector3(0.0, -1.0, 0.0)
	body.add_child(cs)
	add_child(body)


func _dist_to_road(p: Vector2) -> float:
	var best := 1e9
	for i in range(ROAD_PTS.size() - 1):
		var a: Vector2 = ROAD_PTS[i]
		var b: Vector2 = ROAD_PTS[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _build_grass() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.06
	blade.height = 0.30
	blade.radial_segments = 3
	blade.rings = 1
	mm.mesh = blade
	mm.instance_count = 5600
	var i := 0
	var guard := 0
	while i < mm.instance_count and guard < 60000:
		guard += 1
		var x := rng.randf_range(-44.0, 44.0)
		var z := rng.randf_range(-44.0, 36.0)
		if _dist_to_road(Vector2(x, z)) < 2.6:
			continue
		if x > -16.5 and x < -7.5 and z > -14.0 and z < -8.0:
			continue
		var s := rng.randf_range(0.6, 1.5)
		var sy := rng.randf_range(0.7, 1.45) * s
		var b := Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, sy, s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.15 * sy, z)))
		var dry := rng.randf()
		var col: Color
		if dry < 0.14:
			col = Color(0.24, 0.20, 0.07).lerp(Color(0.32, 0.26, 0.10), rng.randf())
		else:
			col = Color(0.09, 0.17, 0.05).lerp(Color(0.20, 0.27, 0.09), rng.randf())
		mm.set_instance_color(i, col)
		i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Grass"
	mmi.multimesh = mm
	var gmat := StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.albedo_color = Color(1.0, 1.0, 1.0)
	gmat.roughness = 1.0
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = gmat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# —————————————————— 破屋与栅栏 ——————————————————

func _add_box(center: Vector3, size: Vector3, col: Color, collide: bool = true, rot: Vector3 = Vector3.ZERO, rough: float = 0.95) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	mi.material_override = m
	mi.position = center
	mi.rotation = rot
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		body.add_child(cs)
		body.position = center
		body.rotation = rot
		add_child(body)
	return mi


func _build_props() -> void:
	var wood := Color(0.36, 0.27, 0.18)
	var wood_dark := Color(0.27, 0.20, 0.14)
	var wood_light := Color(0.44, 0.34, 0.23)
	# —— 破屋：中心约 (-11.5, -11)，7×5 大小 ——
	# 南墙（朝镜头）：左段完整、右段塌了一截（留门洞 -12.7 ~ -10.9）
	_add_box(Vector3(-13.85, 1.25, -8.5), Vector3(2.3, 2.5, 0.22), wood)
	_add_box(Vector3(-9.45, 0.78, -8.5), Vector3(2.9, 1.56, 0.22), wood)
	# 北墙
	_add_box(Vector3(-13.3, 1.25, -13.5), Vector3(3.6, 2.5, 0.22), wood_dark)
	_add_box(Vector3(-10.6, 0.65, -13.5), Vector3(1.4, 1.3, 0.22), wood_dark)
	# 西墙 / 东墙
	_add_box(Vector3(-15.0, 1.25, -11.0), Vector3(0.22, 2.5, 5.0), wood_dark)
	_add_box(Vector3(-8.0, 1.05, -11.0), Vector3(0.22, 2.1, 5.0), wood)
	# 屋顶：只剩左半边三块歪木板
	_add_box(Vector3(-14.35, 2.72, -11.0), Vector3(1.55, 0.10, 5.6), wood_light, false, Vector3(0.0, 0.0, -0.14))
	_add_box(Vector3(-12.85, 2.80, -11.0), Vector3(1.55, 0.10, 5.3), wood_light, false, Vector3(0.02, 0.0, -0.10))
	_add_box(Vector3(-11.45, 2.66, -11.2), Vector3(1.4, 0.10, 4.4), wood, false, Vector3(-0.05, 0.06, 0.20))
	# 屋里：木箱 + 木桶
	_add_box(Vector3(-13.6, 0.45, -11.6), Vector3(0.95, 0.9, 0.95), wood_light, true, Vector3(0.0, 0.3, 0.0))
	var barrel := MeshInstance3D.new()
	var cym := CylinderMesh.new()
	cym.top_radius = 0.36
	cym.bottom_radius = 0.38
	cym.height = 1.0
	cym.radial_segments = 10
	barrel.mesh = cym
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.32, 0.24, 0.16)
	bmat.roughness = 0.95
	barrel.material_override = bmat
	barrel.position = Vector3(-12.2, 0.5, -12.4)
	add_child(barrel)

	# —— 栅栏：右侧一排（x=10.5，z 从 -12 到 -3）——
	var fx := 10.5
	for k in 7:
		var fz := -12.0 + k * 1.5
		_add_box(Vector3(fx, 0.6, fz), Vector3(0.14, 1.2, 0.14), wood_dark)
	_add_box(Vector3(fx, 0.88, -7.5), Vector3(0.08, 0.11, 9.2), wood, true)
	_add_box(Vector3(fx, 0.46, -7.5), Vector3(0.08, 0.11, 9.2), wood, true)


# —————————————————— 树 / 石 散布 ——————————————————

func _in_clearing(x: float, z: float) -> bool:
	return x > -2.5 and x < 11.5 and z > -12.5 and z < 4.5


func _in_shack_zone(x: float, z: float) -> bool:
	return x > -17.0 and x < -7.0 and z > -15.5 and z < -7.3


func _far_from(arr: Array, p: Vector3, min_d: float) -> bool:
	for q in arr:
		if Vector2(p.x - q.x, p.z - q.z).length() < min_d:
			return false
	return true


func _spawn_tree(pos: Vector3, seed_val: int, s: float = 1.0) -> ResourceNode3D:
	var t := ResourceNode3D.new()
	t.setup("tree", seed_val, s)
	t.position = pos
	add_child(t)
	t.collected.connect(_on_collected)
	t.impact.connect(_on_resource_impact)
	_tree_positions.append(pos)
	_trees.append(t)
	return t


func _spawn_rock(pos: Vector3, seed_val: int, s: float = 1.0) -> ResourceNode3D:
	var r := ResourceNode3D.new()
	r.setup("rock", seed_val, s)
	r.position = pos
	add_child(r)
	r.collected.connect(_on_collected)
	r.impact.connect(_on_resource_impact)
	_rock_positions.append(pos)
	return r


func _build_scatter() -> void:
	# 树丛
	var clusters := [
		[Vector3(-17.0, 0.0, -17.0), 10, 7.5],
		[Vector3(16.0, 0.0, -19.0), 9, 7.0],
		[Vector3(-22.0, 0.0, -2.0), 8, 6.5],
		[Vector3(21.0, 0.0, -5.0), 8, 6.5],
		[Vector3(-14.0, 0.0, 13.0), 7, 7.0],
		[Vector3(15.0, 0.0, 13.0), 8, 7.5],
		[Vector3(-2.0, 0.0, -26.0), 10, 9.0],
		[Vector3(26.0, 0.0, 17.0), 5, 6.0],
	]
	var seed_counter := 1
	for cl in clusters:
		var center: Vector3 = cl[0]
		var count: int = cl[1]
		var radius: float = cl[2]
		var placed := 0
		var tries := 0
		while placed < count and tries < 200:
			tries += 1
			var ang := rng.randf_range(0.0, TAU)
			var rr := sqrt(rng.randf()) * radius
			var x := center.x + cos(ang) * rr
			var z := center.z + sin(ang) * rr
			if absf(x) > 44.0 or absf(z) > 44.0 or _in_clearing(x, z) or _in_shack_zone(x, z):
				continue
			var p := Vector3(x, 0.0, z)
			if not _far_from(_tree_positions, p, 2.7):
				continue
			_spawn_tree(p, 100 + seed_counter, rng.randf_range(0.85, 1.28))
			seed_counter += 1
			placed += 1

	# 路边零散的树
	var extra := 0
	var tries2 := 0
	while extra < 10 and tries2 < 300:
		tries2 += 1
		var x2 := rng.randf_range(-40.0, 40.0)
		var z2 := rng.randf_range(-40.0, 30.0)
		if _in_clearing(x2, z2) or _in_shack_zone(x2, z2):
			continue
		var dr := _dist_to_road(Vector2(x2, z2))
		if dr < 3.2 or dr > 9.0:
			continue
		var p2 := Vector3(x2, 0.0, z2)
		if not _far_from(_tree_positions, p2, 3.0):
			continue
		_spawn_tree(p2, 100 + seed_counter, rng.randf_range(0.85, 1.25))
		seed_counter += 1
		extra += 1

	# 石头
	var rocks := 0
	var tries3 := 0
	while rocks < 22 and tries3 < 500:
		tries3 += 1
		var x3 := rng.randf_range(-38.0, 38.0)
		var z3 := rng.randf_range(-38.0, 30.0)
		if _in_clearing(x3, z3) or _in_shack_zone(x3, z3):
			continue
		var p3 := Vector3(x3, 0.0, z3)
		if not _far_from(_tree_positions, p3, 2.2) or not _far_from(_rock_positions, p3, 3.0):
			continue
		if _dist_to_road(Vector2(x3, z3)) < 3.0:
			continue
		_spawn_rock(p3, 500 + rocks, rng.randf_range(0.75, 1.35))
		rocks += 1

	# 演示用：正前方的树 + 右前方的石
	tree_demo = _spawn_tree(Vector3(1.6, 0.0, -7.6), 701, 1.0)
	rock_demo = _spawn_rock(Vector3(7.0, 0.0, -5.4), 702, 1.0)


# —————————————————— 玩家 / 镜头 / HUD ——————————————————

func _spawn_player() -> void:
	player = Player3D.new()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.rotation.y = 0.0
	player.yaw = 0.0
	_cam_pos = player.global_position + CAM_OFFSET
	if not demo_mode:
		player.demo_control = true   # 非演示时不接管控制，这里只是占位；下面改回 false
		player.demo_control = false


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = 40.0
	cam.near = 0.5
	cam.far = 140.0
	add_child(cam)
	cam.global_position = _cam_pos
	cam.look_at(player.global_position + Vector3(0.0, CAM_LOOK_Y, 0.0), Vector3.UP)
	cam.current = true


func _build_hud() -> void:
	hud = Hud3D.new()
	hud.name = "Hud"
	add_child(hud)
	player.hp_changed.connect(_on_hp_changed)
	player.inv_changed.connect(_on_inv_changed)
	player.hurt.connect(_on_player_hurt)
	hud.set_hp(player.hp, Player3D.MAX_HP)
	hud.set_inv(player.inv)


func _on_hp_changed(h: float, m: float) -> void:
	hud.set_hp(h, m)


func _on_inv_changed(inv: Dictionary) -> void:
	hud.set_inv(inv)


func _on_player_hurt() -> void:
	hud.flash_hurt()
	_shake = 1.0


func _on_resource_impact(_pos: Vector3, strength: float) -> void:
	_shake = maxf(_shake, strength)


func _res_label(kind: String, n: int) -> String:
	if kind == "wood":
		return "+%d 木材" % n
	if kind == "crystal":
		return "+%d 稀有矿" % n
	return "+%d 石头" % n


# 掉落生成 → 弹出落地 → 飞向角色拾取 → 入包 + 飘字“+资源×N”（v0.15）
func _on_collected(kind: String, amount: int, pos: Vector3) -> void:
	if player == null:
		return
	var landed := [0]
	for i in amount:
		var cb := func() -> void:
			player.add_item(kind, 1)
			if _sfx_pick != null:
				_sfx_pick.play()
			landed[0] += 1
			if landed[0] >= amount:
				var col := Color(0.86, 0.95, 0.66)
				if kind == "crystal":
					col = Color(0.66, 0.94, 1.0)
				elif kind == "stone":
					col = Color(0.86, 0.90, 0.96)
				FX3D.spawn_number(self, player.global_position + Vector3(0.0, 2.05, 0.0), _res_label(kind, amount), col, hud.font, 58)
		FX3D.spawn_pickup(self, pos, player, kind, 0.06 * float(i), cb)


func spawn_zombie(kind: String, pos: Vector3, force_chase: bool = false) -> Zombie3D:
	var z := Zombie3D.new()
	z.force_chase = force_chase
	z.setup(kind, pos, player)
	add_child(z)
	z.global_position = Vector3(pos.x, 0.0, pos.z)
	z.died.connect(_on_zombie_died)
	return z


func _on_zombie_died(_z: Zombie3D) -> void:
	kills += 1
	if hud != null:
		hud.set_kills(kills)
	_shake = maxf(_shake, 0.5)


func _update_occlusion() -> void:
	# 玩家走到树后面（树在屏幕上方、挡住角色）时，让树冠临时半透明
	for t in _trees:
		if t == null or not is_instance_valid(t):
			continue
		if t.dead:
			t.set_opacity(1.0)
			continue
		var dz: float = t.global_position.z - player.global_position.z
		var dx: float = absf(t.global_position.x - player.global_position.x)
		var occl: bool = dz < -0.6 and dz > -4.6 and dx < 2.3
		t.set_opacity(0.36 if occl else 1.0)


func _run_showcase(delta: float) -> void:
	# 主角展示：0-4.2s 脸部特写慢转 → 4.2-8.4s 全身环绕 + 挥砍 → 8.4s 起沿土路往西先走后跑（跟拍侧前方）
	# → 12.4s 缓步蹲下蹲走 → 16.3s 蹲定环绕收尾
	_showcase_t += delta
	var t := _showcase_t
	if t >= GATHER_T:
		_run_showcase_gather(t - GATHER_T, delta)
		return
	var bust := 1.0 - smoothstep(3.5, 4.2, t)
	var move_k := smoothstep(8.3, 8.9, t)
	var run_k := smoothstep(10.2, 10.5, t)
	var run_off := smoothstep(12.15, 12.4, t)
	var crouch_k := smoothstep(12.4, 12.95, t)
	var stop_k := smoothstep(16.0, 16.45, t)
	# 沿土路往西走（(-3,1)→(-11,2.2)→(-22,3.5) 这一段，空地+路面无遮挡）
	var dir_a := Vector3(-0.976, 0.0, 0.216).normalized()
	if move_k > 0.5:
		# 走/跑/蹲走/蹲定全程由演示接管（demo_control 一交回手动输入就会站起来）
		player.demo_control = true
		player.demo_move = dir_a if stop_k < 0.5 else Vector3.ZERO
		player.demo_crouch = crouch_k > 0.5
		player.demo_run = run_k > 0.5 and run_off < 0.5
	else:
		player.demo_control = false
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		player.demo_crouch = false
	# 镜头：站立展示阶段绕圈；移动阶段切到人物右前方侧拍并跟拍；蹲伏段压低拉近；收尾绕到正面看蹲姿
	var orbit_ang := PI - 0.75 + 0.38 * minf(t, 4.0) + 0.62 * clampf(t - 4.0, 0.0, 4.6)
	var yaw := player.yaw
	var move_ang := atan2(0.85 * cos(yaw) - 0.45 * sin(yaw), -0.85 * sin(yaw) - 0.45 * cos(yaw))
	var ang := lerp_angle(orbit_ang, move_ang, move_k)
	var end_k := smoothstep(16.3, 18.6, t)
	ang -= 0.28 * end_k   # 收尾保持 3/4 侧前方（正对脸看前倾会被透视压平，像站着）
	var dist := lerpf(lerpf(4.1, 0.80, bust), 3.4, move_k)
	dist = lerpf(dist, 3.1, crouch_k)
	dist = lerpf(dist, 2.7, end_k)
	var target_y := lerpf(lerpf(1.02, 1.70, bust), 0.95, move_k)
	target_y = lerpf(target_y, 0.62, crouch_k)
	target_y = lerpf(target_y, 0.58, end_k)
	var cam_y := lerpf(lerpf(1.15, 0.18, bust), 0.80, move_k)
	cam_y = lerpf(cam_y, 0.52, crouch_k)
	cam_y = lerpf(cam_y, 0.66, end_k)
	var target := player.global_position + Vector3(0.0, target_y, 0.0)
	cam.global_position = target + Vector3(sin(ang) * dist, cam_y, cos(ang) * dist)
	cam.look_at(target, Vector3.UP)
	if t > 4.3 and t < 8.1:
		_showcase_atk -= delta
		if _showcase_atk <= 0.0:
			_showcase_atk = 1.75
			player.try_attack()


# v0.19 怪物建模展示（--zomdemo）：0–4.5s 绕走尸近景 3/4 正面扫到侧面（中途挥抓一下）→ 4.5–9.0s 绕冲撞者仰拍式环绕
func _run_zomdemo(delta: float) -> void:
	_zomdemo_t += delta
	var t := _zomdemo_t
	var w_on := t < 4.5
	var target: Vector3
	var dist: float
	var cam_y: float
	var ang: float
	if w_on:
		target = _zom_w.global_position + Vector3(0.0, 1.02, 0.0)
		dist = 2.25
		cam_y = lerpf(0.30, 0.85, clampf((t - 1.5) / 3.0, 0.0, 1.0))
		ang = -0.60 + lerpf(0.0, 1.70, clampf(t / 4.5, 0.0, 1.0))
		if _zom_atk == 0 and t > 1.9:
			_zom_atk = 1
			_zom_w.model.play_attack(0.62)
		if _zom_atk == 1 and t > 3.2:
			_zom_atk = 2
			_zom_w.model.play_attack(0.62)
	else:
		target = _zom_b.global_position + Vector3(0.0, 1.45, 0.0)
		dist = 3.75
		cam_y = lerpf(0.35, 1.05, clampf((t - 5.5) / 3.5, 0.0, 1.0))
		ang = -0.60 + lerpf(0.0, 1.60, clampf((t - 4.5) / 4.5, 0.0, 1.0))
		if _zom_atk == 2 and t > 6.1:
			_zom_atk = 3
			_zom_b.model.play_attack(0.62)
	cam.global_position = target + Vector3(sin(ang) * dist * cos(cam_y * 0.35), cam_y, cos(ang) * dist * cos(cam_y * 0.35))
	cam.look_at(target, Vector3.UP)


func _run_faceshot(delta: float) -> void:
	# 调试用：正脸 3/4 近景慢扫（看脸部几何/布线）
	_face_t += delta
	hud.visible = false
	var ang := PI + lerpf(-0.85, 0.85, clampf(_face_t / 3.0, 0.0, 1.0))
	var target := player.global_position + Vector3(0.0, 1.70, 0.0)
	cam.global_position = target + Vector3(sin(ang) * 1.15, 0.03, cos(ang) * 1.15)
	cam.look_at(target, Vector3.UP)

func _run_hairshot(delta: float) -> void:
	# 调试用：头发三段镜头 —— 0-2.0s 俯视角看外轮廓参差 → 2.0-4.0s 侧后方看层次 → 4.0-6.0s 正脸 3/4 看刘海
	_hair_t += delta
	hud.visible = false
	var target := player.global_position + Vector3(0.0, 1.745, 0.0)
	var t := _hair_t
	if t < 2.0:
		var a := lerpf(-0.7, 0.7, clampf(t / 2.0, 0.0, 1.0))
		cam.global_position = target + Vector3(sin(a) * 0.14, 0.95, cos(a) * 0.14)
	elif t < 4.0:
		var k := clampf((t - 2.0) / 2.0, 0.0, 1.0)
		var ang := PI * 0.72 + lerpf(-0.55, 0.55, k)
		cam.global_position = target + Vector3(sin(ang) * 0.95, 0.20, cos(ang) * 0.95)
	else:
		var k := clampf((t - 4.0) / 2.0, 0.0, 1.0)
		var ang := PI + lerpf(-0.75, 0.75, k)
		cam.global_position = target + Vector3(sin(ang) * 1.02, 0.04, cos(ang) * 1.02)
	cam.look_at(target, Vector3.UP)


# 砍树 / 挖矿段（v0.12）：站到树前横砍 3 刀砍倒 → 站到石头前竖劈 3 下砸碎，镜头固定 3/4 右前方看刀路
# 俯视角移动演示（v0.14，--topmove）：不切展示镜头，用正式游戏镜头 + HUD 看动画状态
# 待机呼吸 → 起步/走 → 左右斜切 → 原地掉头（侧/后步混合）→ 跑 → 停步收脚 → 站定 → 再转向/跑/停
func _run_topmove(delta: float) -> void:
	_topmove_t += delta
	var t := _topmove_t
	var a0 := 1.7907   # 沿土路往西的朝向角（与展示段 dir_a 一致）
	var segs := [
		[0.0, 1.50, -1.0, false],
		[1.50, 3.30, a0, false],
		[3.30, 3.90, a0 + 0.8, false],
		[3.90, 4.50, a0 - 0.8, false],
		[4.50, 5.10, a0 + PI, false],
		[5.10, 6.90, a0 + PI, true],
		[6.90, 7.90, -1.0, false],
		[7.90, 8.80, -1.0, false],
		[8.80, 9.40, a0 + PI + 0.9, false],
		[9.40, 10.00, a0 + PI - 0.9, false],
		[10.00, 12.00, a0 + PI, true],
		[12.00, 13.20, -1.0, false],
	]
	var heading := -1.0
	var run_f := false
	for sg in segs:
		if t >= float(sg[0]) and t < float(sg[1]):
			heading = float(sg[2])
			run_f = bool(sg[3])
			break
	player.demo_control = true
	player.demo_crouch = false
	if heading < -0.5:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	else:
		player.demo_move = Vector3(-sin(heading), 0.0, -cos(heading))
		player.demo_run = run_f


# 俯视角待机演示（v0.15，--topidle）：正式游戏镜头 + HUD，原地站 7.5s（> 一个 5.4s 重心微晃周期 + 2 个呼吸周期）
func _run_topidle(delta: float) -> void:
	_topidle_t += delta
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false


# 俯视角挥砍演示（v0.17，--topslash）：正式游戏镜头 + HUD
# 朝左前下方站定 0.8s → 每 0.70s 挥一刀共 6 刀（单手：竖劈/横扫/反斜劈 → 双手：大砍刀/长刀/大锤；间隔 0.70s < 1.6s 触发连击轮换）→ 收尾站 0.5s
func _run_topslash(delta: float) -> void:
	_topslash_t += delta
	player.demo_control = true
	player.demo_crouch = false
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	# 面向屏幕左前下方（3/4 正面朝镜头，右臂拉弓/劈出的轮廓最清楚）
	player.face_pos(player.global_position + Vector3(-0.62, 0.0, 0.78))
	var t := _topslash_t
	if _topslash_swung < 6 and t >= 0.8 + _topslash_swung * 0.70:
		player.try_attack()
		_topslash_swung += 1


# 俯视角踢击演示（v0.18，--topkick）：正式镜头 + HUD
# 站 0.5s → 朝丧尸起跑 → 贴近到 1.85m 按 K 踢击（跑上去蹬在它身上）→ 后空翻往后退两步 → 站定看丧尸趔趄退两步
func _run_topkick(delta: float) -> void:
	_topkick_t += delta
	player.demo_control = true
	player.demo_crouch = false
	var z := _topkick_z
	if z == null or not is_instance_valid(z):
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		return
	var to: Vector3 = z.global_position - player.global_position
	to.y = 0.0
	var d := to.length()
	if _topkick_started:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		return
	if _topkick_t < 0.5:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	elif d > 1.85:
		player.demo_move = to.normalized()
		player.demo_run = true
	else:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		if player.try_kick():
			_topkick_started = true


# 俯视角蹲伏演示（v0.17，--topcrouch）：正式游戏镜头 + HUD
# 站 1.2s → 下蹲（0.2s 沉下去）+ 蹲姿待机 2.2s → 蹲走直行 2.6s → 蹲着斜切左 0.7s → 斜切右 0.7s → 直行 0.8s → 停步起身 1.4s
func _run_topcrouch(delta: float) -> void:
	_topcrouch_t += delta
	var t := _topcrouch_t
	var a0 := 1.7907   # 同 --topmove：沿土路往西
	var segs := [
		[0.0, 1.20, -1.0, false],
		[1.20, 3.60, -1.0, true],
		[3.60, 6.20, a0, true],
		[6.20, 6.90, a0 + 0.8, true],
		[6.90, 7.60, a0 - 0.8, true],
		[7.60, 8.40, a0, true],
		[8.40, 9.80, -1.0, false],
	]
	var heading := -1.0
	var crouch_f := false
	for sg in segs:
		if t >= float(sg[0]) and t < float(sg[1]):
			heading = float(sg[2])
			crouch_f = bool(sg[3])
			break
	player.demo_control = true
	player.demo_crouch = crouch_f
	if heading < -0.5:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
	else:
		player.demo_move = Vector3(-sin(heading), 0.0, -cos(heading))
		player.demo_run = false


# 俯视角采集演示（v0.15，--topgather）：正式镜头 + HUD，完整走一遍采集框架
# 靠近树（显示提示）→ 进入采集（双手横砍 ×3，0.8s 一刀）→ 倒树/碎裂/掉落拾取 → 走到石头（提示）→ 挖 2 下 → 走开打断（进度保留 50%）
# → 回采到崩裂（4 下，0.6s 一下）→ 掉落拾取
func _run_topgather(delta: float) -> void:
	_topg_t += delta
	player.demo_control = true
	player.demo_crouch = false
	match _topg_stage:
		0:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
			if _topg_t >= 0.8:
				_topg_next(1)
		1:
			if _topg_walk_to(tree_demo.global_position, 1.25, true):
				_topg_next(2)
				player.try_attack()
		2:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
			if _topg_t >= 4.9:
				_topg_next(3)
		3:
			if _topg_walk_to(rock_demo.global_position, 1.55, true):
				_topg_next(4)
				player.try_attack()
		4:
			if _topg_t >= 1.42:
				# 主动走开 → 打断采集（进度保留 50%）
				var away: Vector3 = player.global_position - rock_demo.global_position
				away.y = 0.0
				player.demo_move = away.normalized()
				player.demo_run = false
				if _topg_t >= 2.10:
					_topg_next(5)
			else:
				player.demo_move = Vector3.ZERO
				player.demo_run = false
		5:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
			if _topg_t >= 0.9:
				_topg_next(6)
		6:
			if _topg_walk_to(rock_demo.global_position, 1.55, true):
				_topg_next(7)
				player.try_attack()
		7:
			player.demo_move = Vector3.ZERO
			player.demo_run = false
		_:
			player.demo_move = Vector3.ZERO
			player.demo_run = false


func _topg_next(stage: int) -> void:
	_topg_stage = stage
	_topg_t = 0.0


func _topg_walk_to(target: Vector3, stop_dist: float, run_f: bool) -> bool:
	var to := target - player.global_position
	to.y = 0.0
	if to.length() <= stop_dist:
		player.demo_move = Vector3.ZERO
		player.demo_run = false
		return true
	player.demo_move = to.normalized()
	player.demo_run = run_f
	return false


func _gather_place(target_pos: Vector3, stand_dist: float) -> void:
	player.global_position = Vector3(target_pos.x, 0.0, target_pos.z + stand_dist)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.facing = Vector3(0.0, 0.0, -1.0)
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	player.demo_crouch = false
	player.crouched = false
	player.crouch_ratio = 0.0
	player.model.crouch_ratio = 0.0
	player.model.run_ratio = 0.0
	player.reset_motion()


func _run_showcase_gather(gt: float, delta: float) -> void:
	_gather_t += delta
	if _gather_stage == 0:
		_gather_stage = 1
		_gather_t = 0.0
		_gather_started = false
		_gather_place(tree_demo.global_position, 1.15)
	elif _gather_stage == 1:
		if not _gather_started and _gather_t >= 0.25:
			_gather_started = true
			player.look_at_pos(tree_demo.global_position)
			player.try_attack()
		# 砍树 3 下（0.8s 一次）→ 倒树 0.55s → 0.5s 后碎裂掉木材 → 扫完掉落再切到石头
		if is_instance_valid(tree_demo) and tree_demo.dead and _gather_t >= 4.8:
			_gather_stage = 2
			_gather_t = 0.0
			_gather_started = false
			_gather_place(rock_demo.global_position, 1.55)
	elif _gather_stage == 2:
		if not _gather_started and _gather_t >= 0.25:
			_gather_started = true
			player.look_at_pos(rock_demo.global_position)
			player.try_attack()
	is_tree_ok = _gather_stage <= 1
	# 镜头：人物右前侧 3/4 侧拍（侧着看刀路最清楚），目标方向略偏到画面左边
	var yaw := player.yaw
	var ang := atan2(0.90 * cos(yaw) - 0.42 * sin(yaw), -0.90 * sin(yaw) - 0.42 * cos(yaw))
	var is_tree := is_tree_ok
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var target := player.global_position + fwd * (0.46 if is_tree else 0.64) + Vector3(0.0, 0.95 if is_tree else 0.84, 0.0)
	var dist := 3.15 if is_tree else 3.40
	var cam_y := 0.80 if is_tree else 1.00
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.0)
		target.y += sin(_time * 53.0) * 0.05 * _shake
		cam_y += sin(_time * 61.0 + 0.7) * 0.04 * _shake
	cam.global_position = target + Vector3(sin(ang) * dist, cam_y, cos(ang) * dist)
	cam.look_at(target, Vector3.UP)
	# 展示段不让树变半透明（侧拍时树挡不住人，留着实心看得清）
	if is_instance_valid(tree_demo) and not tree_demo.dead:
		tree_demo.set_opacity(1.0)
func _process(delta: float) -> void:
	_time += delta
	if player != null:
		_update_occlusion()
	if showcase_mode and cam != null and player != null:
		_run_showcase(delta)
		return
	if faceshot_mode and cam != null and player != null:
		_run_faceshot(delta)
		return
	if hairshot_mode and cam != null and player != null:
		_run_hairshot(delta)
		return
	if zomdemo_mode and cam != null and _zom_w != null:
		_run_zomdemo(delta)
		return
	if topmove_mode and cam != null and player != null:
		_run_topmove(delta)
	if topgather_mode and cam != null and player != null:
		_run_topgather(delta)
	if topidle_mode and cam != null and player != null:
		_run_topidle(delta)
	if topcrouch_mode and cam != null and player != null:
		_run_topcrouch(delta)
	if topslash_mode and cam != null and player != null:
		_run_topslash(delta)
	if topkick_mode and cam != null and player != null:
		_run_topkick(delta)
	if hud != null and player != null and not showcase_mode:
		hud.prompt = player.gather_prompt
	if cam != null and player != null:
		var target := player.global_position + CAM_OFFSET
		if CAM_LAG_ENABLED:
			target -= player.velocity * CAM_LAG_TIME
		_cam_pos = _cam_pos.lerp(target, 1.0 - exp(-7.5 * delta))
		cam.global_position = _cam_pos
		cam.look_at(player.global_position + Vector3(0.0, CAM_LOOK_Y, 0.0), Vector3.UP)
		if _shake > 0.0:
			_shake = maxf(0.0, _shake - delta * 4.0)
			cam.h_offset = sin(_time * 61.0) * 0.18 * _shake
			cam.v_offset = sin(_time * 53.0 + 1.3) * 0.16 * _shake
		else:
			cam.h_offset = 0.0
			cam.v_offset = 0.0