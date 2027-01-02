class_name Zombie3D
extends CharacterBody3D
## 3D 原型丧尸：蹒跚游荡 / 发现玩家后追击 / 近身前摇后挥抓 / 被打倒后倒地淡出。

signal died(z: Zombie3D)

const Pickup3DScript := preload("res://scripts/pickup3d.gd")

const ATK_DUR := 0.62
const ATK_HIT_AT := 0.30
const ATK_CD := 0.95

var kind := "walker"   # walker / brute
var hp := 100.0
var burn_t := 0.0
var burn_dps := 0.0
var _burn_tick := 0.0
var _burn_fx := 0.0
var max_hp := 100.0
var speed := 1.9
var dmg := 8.0
var scale_f := 1.0
var aggro_range := 12.0
var attack_range := 1.55

var dead := false
var state := "idle"
var yaw := 0.0
var facing := Vector3(0.0, 0.0, -1.0)
var home := Vector3.ZERO
var force_chase := false
# v0.85 噪音：听见动静后进入「循声查看」（investigate）——不直接扑人，走到声源附近看没人就晃回去
var investigating := false
var investigate_pos := Vector3.ZERO
var _investigate_t := 0.0
var _horde_speed := false      # 二/三档被叫来的：走得快一点（0.92×追击速度）
var player: Node3D = null
var model: Humanoid

var _swing_t := -1.0
var _swing_hit := false
var _atk_cd := 0.0
var feed_target: Node3D = null
var _feed_yaw := 0.0
var _feed_burst_t := 0.3
var _feed_ph_off := 0.0
var _dead_t := 0.0
# v0.86 搜尸（同步 2D 规范）：丧尸倒下后战利品收进尸体里，尸体滞留 45s 可搜；走近金圈 +「搜尸 · 种类名」标签
const CORPSE_LINGER := 90.0     # v0.86.2 尸体滞留放慢：45s → 90s 再淡出
const CORPSE_FADE := 1.2
var corpse_loot: Array = []      # [{id, n}] 由 main 在 died 回调里填入
var corpse_spilled := false      # 到期未搜完 → main 已把剩余战利品摊到地上
var corpse_keep := false         # v0.86.2：空尸（没东西搜）在正式/生存模式也滞留 90s，不再 3.4s 就消失
var corpse_highlighted := false
var _corpse_searchable := false
var _corpse_fade_started := false
var _corpse_ring: MeshInstance3D
var _corpse_ring_mat: StandardMaterial3D
var _corpse_label: Label3D
var _corpse_mark_t := 0.0
var _knock := Vector3.ZERO
var _stag_t := -1.0          # v0.18 被踢中后的趔趄后退计时
var _stag_dur := 0.72
var _stag_dist := 0.95
var _stag_dir := Vector3.ZERO
var _wander_t := 0.0
var _wander_target := Vector3.ZERO
var _bar: MeshInstance3D
var _bar_mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


var spike_slow_t := 0.0
var _wall_target: Node = null
var _wall_swing := false

# —— v0.57 命中爆浆 / 断肢 / 飞头 / 子弹穿身 状态 ——
var _gore_head_gone := false
var _gore_arm_l_gone := false
var _gore_arm_r_gone := false
var _gore_torso_holes := 0
var _gore_stumps: Array = []      # [{part, local, t, acc, power}] 断口持续喷血


func setup(k: String, pos: Vector3, player_ref: Node3D) -> void:
	kind = k
	player = player_ref
	home = pos
	_rng.seed = hash(k) + int(pos.x * 13.0) + int(pos.z * 7.0) + 99
	if k == "brute":
		max_hp = 320.0
		speed = 1.35
		dmg = 12.0
		scale_f = 1.32
		aggro_range = 14.0
		attack_range = 1.95
	else:
		max_hp = 100.0
		speed = 1.9
		dmg = 8.0
		scale_f = 1.0
		aggro_range = 12.0
		attack_range = 1.55
	hp = max_hp

	position = pos
	collision_layer = 4
	collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36 * scale_f
	cap.height = 1.7 * scale_f
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position = Vector3(0.0, 0.85 * scale_f, 0.0)
	add_child(cs)

	model = Humanoid.new()
	model.name = "Model"
	add_child(model)
	model.build(k)
	model.scale = Vector3.ONE * scale_f

	_bar = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.05, 0.12)
	_bar.mesh = q
	_bar_mat = ShaderMaterial.new()
	_bar_mat.shader = load("res://shaders/hp_bar3d.gdshader")
	_bar_mat.set_shader_parameter("ratio", 1.0)
	_bar.material_override = _bar_mat
	_bar.position = Vector3(0.0, 2.16 * scale_f, 0.0)
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bar)

	add_to_group("zombies")
	_wander_t = _rng.randf_range(1.5, 4.0)
	_wander_target = home
	rotation.y = _rng.randf_range(0.0, TAU)


func _physics_process(delta: float) -> void:
	_gore_update_stumps(delta)
	if dead:
		burn_t = 0.0
		_dead_t += delta
		# v0.86：尸体里有战利品（搜尸）→ 滞留 45s 再淡出；没有战利品（演示/测试模式）→ 保持旧版 3.4s 淡出
		if not _corpse_searchable and corpse_loot.size() > 0:
			_corpse_searchable = true
			_ensure_corpse_marks()
		if _corpse_searchable or corpse_keep:
			if _corpse_searchable:
				_update_corpse_marks(delta)
			if _dead_t > CORPSE_LINGER:
				if not _corpse_fade_started:
					_corpse_fade_started = true
					set_corpse_highlight(false)
				var a2 := 1.0 - clampf((_dead_t - CORPSE_LINGER) / CORPSE_FADE, 0.0, 1.0)
				model.set_alpha(a2)
				if _dead_t > CORPSE_LINGER + CORPSE_FADE + 0.05:
					queue_free()
		else:
			if _dead_t > 3.4:
				var a := 1.0 - clampf((_dead_t - 3.4) / 1.1, 0.0, 1.0)
				model.set_alpha(a)
				if _dead_t > 4.6:
					queue_free()
		return
	if burn_t > 0.0:
		burn_t = maxf(0.0, burn_t - delta)
		_burn_tick += delta
		_burn_fx += delta
		if _burn_fx >= 0.16:
			_burn_fx = 0.0
			FX3D.burst(get_parent(), global_position + Vector3(0.0, 1.05 + randf() * 0.5, 0.0), Color(1.0, 0.52, 0.14), 3, 1.1, 0.045, 0.32, 1.5, Vector3(0.0, 1.0, 0.0), 20.0)
		if _burn_tick >= 0.5:
			_burn_tick -= 0.5
			var bd := burn_dps * 0.5
			hp -= bd
			if _bar_mat != null:
				_bar_mat.set_shader_parameter("ratio", clampf(hp / max_hp, 0.0, 1.0))
			FX3D.spawn_number(get_parent(), global_position + Vector3(0.0, 2.15 * scale_f, 0.0), str(int(round(bd))), Color(1.0, 0.48, 0.16), null, 60)
			if hp <= 0.0:
				burn_t = 0.0
				_die(Vector3(0.0, 0.0, -1.0))
				return
	if player == null or not is_instance_valid(player):
		return

	_atk_cd = maxf(0.0, _atk_cd - delta)
	spike_slow_t = maxf(0.0, spike_slow_t - delta)

	# v0.53 蹲地吃尸体（LDoE 口径：吃东西分神，玩家靠近约 3.8m / 蹲伏 2.6m 内或被打才惊动它起身追击）
	if state == "feed":
		if model == null:
			return
		var disturb := force_chase or hp < max_hp - 0.01
		if player != null and is_instance_valid(player):
			var to_pf: Vector3 = player.global_position - global_position
			to_pf.y = 0.0
			var df := to_pf.length()
			var ad := 2.6 if (player.has_method("is_crouching") and player.is_crouching()) else 3.8
			if df < ad:
				disturb = true
		if disturb:
			state = "chase"
			model.z_feeding = false
		else:
			yaw = lerp_angle(yaw, _feed_yaw, 1.0 - exp(-10.0 * delta))
			rotation.y = yaw
			facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
			velocity = Vector3.ZERO
			_knock = Vector3.ZERO
			model.run_ratio = 0.0
			model.chase_target = 0.0
			model.ground_speed = 0.0
			model.z_feeding = true
			if feed_target != null and is_instance_valid(feed_target):
				model.feed_corpse = feed_target
			# 血点/肉屑与尸体被扯动的抖动严格对齐 model 的低头咬合/撕扯峰值帧（不再独立计时乱喷）
			if model._z_feed_event and feed_target != null and is_instance_valid(feed_target) and feed_target.has_method("chest_world"):
				var fp: Vector3 = feed_target.chest_world() + Vector3(0.0, 0.10, 0.0)
				var pull_dir := (-facing).normalized()
				FX3D.burst(get_parent(), fp, Color(0.36, 0.04, 0.05), 8, 1.6, 0.042, 0.50, -8.0, Vector3.UP, 38.0)
				FX3D.burst(get_parent(), fp, Color(0.52, 0.16, 0.13), 3, 1.2, 0.032, 0.42, -7.0, Vector3.UP, 35.0)
				if feed_target.has_method("jostle"):
					feed_target.jostle(1.0, pull_dir)
			return
	elif model != null and model.z_feeding:
		model.z_feeding = false
	# v0.18 被踢中：趔趄着往后退两步（两段步态速度峰，身体后仰乱抓由 model.play_stagger 演），期间不出手
	if _stag_t > 0.0:
		_stag_t -= delta
		var sq := 1.0 - clampf(_stag_t / _stag_dur, 0.0, 1.0)
		var w := 0.35 + 1.05 * absf(sin(TAU * sq))
		var sv := (_stag_dist / _stag_dur) * w / 1.018
		velocity = Vector3(_stag_dir.x * sv, 0.0, _stag_dir.z * sv)
		model.run_ratio = move_toward(model.run_ratio, 0.3, delta * 5.0)
		model.chase_target = 0.0
		model.ground_speed = 0.0
		move_and_slide()
		global_position.y = 0.0
		rotation.y = yaw
		facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
		if _stag_t <= 0.0:
			_stag_t = -1.0
			_knock = Vector3.ZERO
		return
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	var mv := Vector3.ZERO

	if _swing_t >= 0.0:
		_swing_t -= delta
		var wblk: Node = _wall_target if (_wall_swing and _wall_target != null and is_instance_valid(_wall_target) and not _wall_target.destroyed) else _wall_between_player()
		if wblk != null:
			_face_dir(wblk.get_closest_point(global_position) - global_position, delta, 20.0)
		else:
			_face_dir(to_p, delta, 20.0)
		if not _swing_hit and _swing_t <= ATK_DUR - ATK_HIT_AT:
			_swing_hit = true
			if wblk != null and Vector2(wblk.get_closest_point(global_position).x - global_position.x, wblk.get_closest_point(global_position).z - global_position.z).length() <= attack_range + 1.25:
				wblk.take_damage(32.0 if kind == "brute" else 18.0, global_position, self)
			elif wblk == null and dist <= attack_range + 0.6:
				player.take_damage(dmg)
		if _swing_t < 0.0:
			_swing_t = -1.0
			_atk_cd = ATK_CD
			_wall_swing = false
			_wall_target = null
	else:
		if state == "idle":
			# 玩家蹲着潜行时察觉半径打折（站立被追到一半不会因为蹲下就脱战）
			var detect_range := aggro_range
			if player.has_method("is_crouching") and player.is_crouching():
				detect_range *= Player3D.CROUCH_SENSE_MUL
			if dist < detect_range or force_chase:
				state = "chase"
				investigating = false
			elif investigating:
				state = "investigate"
			else:
				mv = _wander(delta)
		if state == "investigate":
			# v0.85 循声：朝声源走（0.72×追击速度；被叫来扑人的 0.92×），到了/超时就回自己家晃
			_investigate_t -= delta
			var det_i := aggro_range
			if player.has_method("is_crouching") and player.is_crouching():
				det_i *= Player3D.CROUCH_SENSE_MUL
			if dist < det_i or force_chase:
				state = "chase"
				investigating = false
			else:
				var to_i: Vector3 = investigate_pos - global_position
				to_i.y = 0.0
				if to_i.length() > 1.3 and _investigate_t > 0.0:
					mv = to_i.normalized() * (0.92 if _horde_speed else 0.72)
					_face_dir(to_i, delta, 8.0)
				else:
					state = "idle"
					investigating = false
		if state == "chase":
			if dist > aggro_range * 1.9 and not force_chase:
				state = "idle"
			else:
				# 有墙/关着的门挡在通往玩家的路径前 → 优先拆墙（已开着的门不算，直接走门洞）
				var blk: Node = _wall_between_player(1.15 if dist <= attack_range else 0.85 * scale_f + 0.22)
				if blk != null:
					mv = Vector3.ZERO
					_face_dir(blk.get_closest_point(global_position) - global_position, delta, 14.0)
					if _atk_cd <= 0.0 and _swing_t < 0.0:
						_swing_t = ATK_DUR
						_swing_hit = false
						_wall_swing = true
						_wall_target = blk
						model.play_attack(ATK_DUR)
				elif dist <= attack_range:
					# 到攻击距离就站住（冷却没好也不往玩家身上叠）
					_face_dir(to_p, delta, 16.0)
					if _atk_cd <= 0.0:
						_swing_t = ATK_DUR
						_swing_hit = false
						model.play_attack(ATK_DUR)
						_face_dir(to_p, delta, 30.0)
				else:
					mv = to_p.normalized()
					_face_dir(to_p, delta, 10.0)

	var want_run := 1.0 if mv.length() > 0.1 else 0.0
	model.run_ratio = move_toward(model.run_ratio, want_run, delta * 5.0)
	# v0.22 追击权重：闲逛拖步走（0）↔ 追人前扑（1）——只在真正追人且还在移动时为 1
	model.chase_target = 1.0 if (state == "chase" and mv.length() > 0.1) else 0.0
	model.ground_speed = Vector2(velocity.x, velocity.z).length()
	var eff_sp := speed * (0.55 if spike_slow_t > 0.0 else 1.0)
	velocity.x = mv.x * eff_sp + _knock.x
	velocity.z = mv.z * eff_sp + _knock.z
	velocity.y = 0.0
	_knock = _knock.move_toward(Vector3.ZERO, 16.0 * delta)
	move_and_slide()
	global_position.y = 0.0
	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))


func _wall_between_player(radius: float = -1.0) -> Node:
	# 只有场景里存在建造件时才查询；无建造件时立即返回 null，完全不影响既有战斗行为
	var bs := get_tree().get_first_node_in_group("build_system")
	if bs == null or bs.pieces.is_empty() or player == null:
		return null
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	if to_p.length() < 0.01:
		return null
	var r := radius
	if r < 0.0:
		r = minf(attack_range * 0.85, 1.35)
	return bs.find_blocking_wall(global_position, to_p.normalized(), r)


func start_feeding(target: Node3D, face_yaw: float, anchor_pos: Vector3, ph_off: float = 0.0) -> void:
	feed_target = target
	_feed_yaw = face_yaw
	_feed_ph_off = ph_off
	state = "feed"
	_swing_t = -1.0
	_swing_hit = false
	yaw = face_yaw
	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	global_position = Vector3(anchor_pos.x, 0.0, anchor_pos.z)
	if model != null:
		model.z_feeding = true
		model.feed_corpse = target
		model._z_feed_t = ph_off


func _face_dir(to: Vector3, delta: float, spd: float) -> void:
	if to.length() > 0.01:
		var tyaw := atan2(-to.x, -to.z)
		yaw = lerp_angle(yaw, tyaw, 1.0 - exp(-spd * delta))


func _wander(delta: float) -> Vector3:
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = _rng.randf_range(2.5, 5.0)
		var ang := _rng.randf_range(0.0, TAU)
		_wander_target = home + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(1.0, 3.5)
	var to := _wander_target - global_position
	to.y = 0.0
	if to.length() > 0.35:
		_face_dir(to, delta, 4.0)
		return to.normalized() * 0.42
	return Vector3.ZERO


## v0.85 听见噪音：正在出手/趔趄/吃尸时不理；否则记下声源去查看（horde=true 是被二/三档叫来的，走得更快）
func hear(pos: Vector3, horde: bool = false) -> void:
	if dead or state == "feed" or _swing_t >= 0.0 or _stag_t > 0.0:
		return
	investigate_pos = pos
	investigating = true
	_investigate_t = 14.0
	_horde_speed = horde
	if state != "chase":
		state = "investigate"


# v0.18 被踢中：打断出手/前冲，趔趄着沿 dir 方向后退两步（约 dist 米），带后仰踉跄动画
func kick_back(dir: Vector3, dist: float = 0.95, dur: float = 0.72) -> void:
	if dead:
		return
	_stag_dir = dir.normalized()
	_stag_dist = dist if kind != "brute" else dist * 0.45
	_stag_dur = dur if kind != "brute" else dur * 0.8
	_stag_t = _stag_dur
	_knock = Vector3.ZERO
	_swing_t = -1.0
	state = "chase"
	model.play_stagger(_stag_dur)


func take_damage(amount: float, dir: Vector3, _from: Node3D = null, ctx: Dictionary = {}) -> void:
	if dead:
		return
	# v0.57：ctx 可选（weapon/zone/ray_dir/origin/point/slash），不传则按来源节点推断，老调用照常工作
	var info: Dictionary = ctx
	var weapon_s := String(info.get("weapon", ""))
	if weapon_s == "":
		weapon_s = _infer_weapon(_from)
	if info.get("zone", null) == null and info.has("origin") and info.has("ray_dir"):
		var origin: Vector3 = info["origin"]
		var rd: Vector3 = info["ray_dir"]
		if rd.length() > 0.0001:
			rd = rd.normalized()
			var to_c: Vector3 = global_position + Vector3(0.0, 1.12 * scale_f, 0.0) - origin
			var cg: Dictionary = Gore3D.classify_gun_hit(self, origin, rd, maxf(to_c.dot(rd), 0.0))
			info["zone"] = String(cg["zone"])
			info["point"] = cg["point"]
	if (weapon_s == "machete" or weapon_s == "stone_axe" or weapon_s == "shovel" or weapon_s == "stone_pickaxe") and String(info.get("slash", "")) == "":
		info["slash"] = _infer_slash(_from)
	var lethal := hp - amount <= 0.0
	hp -= amount
	_knock += dir.normalized() * (3.6 if kind != "brute" else 1.1)
	model.play_hit()
	_bar_mat.set_shader_parameter("ratio", clampf(hp / max_hp, 0.0, 1.0))
	if state == "idle" or state == "investigate":
		state = "chase"
		investigating = false
	if model != null:
		model.z_feeding = false
	var d := dir.normalized()
	if d.length() < 0.0001:
		d = facing
	var hit_pos := global_position + Vector3(0.0, 1.3 * scale_f, 0.0) + d * 0.28
	FX3D.burst(get_parent(), hit_pos, Color(0.50, 0.05, 0.04), 13, 3.6, 0.048, 0.40, -16.0, Vector3(0.0, 0.8, 0.0) + d * 0.4, 65.0)
	FX3D.burst(get_parent(), hit_pos, Color(0.95, 0.78, 0.45), 5, 3.6, 0.04, 0.22, -14.0, Vector3(0.0, 0.8, 0.0) + d * 0.4, 72.0)
	FX3D.spawn_number(get_parent(), global_position + Vector3(0.0, 2.25 * scale_f, 0.0), str(int(round(amount))), Color(1.0, 0.93, 0.55), null, 72)
	_gore_on_hit(weapon_s, info, d, lethal, amount)
	if hp <= 0.0:
		_die(d)


func apply_burn(dps: float, dur: float) -> void:
	if dead:
		return
	burn_dps = maxf(burn_dps * 0.5, dps) if burn_t > 0.0 else dps
	burn_t = maxf(burn_t, dur)


func corpse_kind_title() -> String:
	return "大块头丧尸" if kind == "brute" else "丧尸"


func _ensure_corpse_marks() -> void:
	if _corpse_ring == null:
		_corpse_ring = MeshInstance3D.new()
		_corpse_ring.mesh = Pickup3DScript.build_ring_mesh(0.62 * scale_f, 0.085, 20, 0.52)
		_corpse_ring_mat = Pickup3DScript.make_ring_mat(Color(1.0, 0.80, 0.30, 0.92))
		_corpse_ring.material_override = _corpse_ring_mat
		_corpse_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_corpse_ring.position = Vector3(0.0, 0.045, 0.0)
		_corpse_ring.visible = false
		add_child(_corpse_ring)
	if _corpse_label == null:
		_corpse_label = Pickup3DScript.make_label("搜尸 · %s" % corpse_kind_title(), 1.55)
		add_child(_corpse_label)


## 走近尸体高亮：金色虚线提醒圈（脉动）+ 头顶「搜尸 · 种类名」；尸体空了/淡出/拉开距离即隐藏
func set_corpse_highlight(on: bool) -> void:
	if on and not _corpse_searchable:
		if corpse_loot.size() <= 0:
			return
		_corpse_searchable = true
		_ensure_corpse_marks()
	corpse_highlighted = on
	if _corpse_ring != null:
		_corpse_ring.visible = on and _dead_t <= CORPSE_LINGER
	if _corpse_label != null:
		_corpse_label.visible = on and _dead_t <= CORPSE_LINGER


func _update_corpse_marks(delta: float) -> void:
	if not corpse_highlighted:
		return
	_corpse_mark_t += delta
	if _corpse_ring != null:
		_corpse_ring.scale = Vector3.ONE * (1.0 + 0.05 * sin(_corpse_mark_t * 4.5))
	if _corpse_ring_mat != null:
		var a := 0.60 + 0.32 * (0.5 + 0.5 * sin(_corpse_mark_t * 5.0))
		_corpse_ring_mat.albedo_color = Color(1.0, 0.80, 0.30, a)


func _die(d: Vector3) -> void:
	burn_t = 0.0
	dead = true
	state = "dead"
	collision_layer = 0
	collision_mask = 0
	model.die()
	_bar.visible = false
	FX3D.burst(get_parent(), global_position + Vector3(0.0, 1.1, 0.0), Color(0.5, 0.06, 0.05), 26, 5.0, 0.08, 0.6, -14.0, Vector3.UP, 90.0)
	# 倒地处再漫开一摊血泊（断头/爆头已在断口处生成过就不重复）
	if not _gore_head_gone and get_parent() != null and is_instance_valid(get_parent()):
		Gore3D.ground_splatter(get_parent(), Vector3(global_position.x + d.x * 0.28, 0.0, global_position.z + d.z * 0.28), 0.46 * scale_f, _rng.randi_range(1, 9999), d, 0.95 * scale_f)
	died.emit(self)


# —————————————————————— v0.57 命中爆浆 / 断肢 / 飞头 ——————————————————————

func _is_gun_kind(w: String) -> bool:
	return w == "rifle" or w == "pistol" or w == "uzi" or w == "shotgun"


func _infer_weapon(from_node: Node3D) -> String:
	if from_node != null and is_instance_valid(from_node):
		var m = from_node.get("model")
		if m != null:
			var wk = m.get("weapon_kind")
			if wk != null:
				return String(wk)
	return "hit"


func _infer_slash(from_node: Node3D) -> String:
	if from_node != null and is_instance_valid(from_node):
		var m = from_node.get("model")
		if m != null and m.has_method("slash_kind"):
			return String(m.call("slash_kind"))
	return "V"


func _gore_on_hit(weapon_s: String, info: Dictionary, d: Vector3, lethal: bool, amount: float) -> void:
	if model == null or get_parent() == null or not is_instance_valid(get_parent()):
		return
	if _is_gun_kind(weapon_s):
		_gore_gun(weapon_s, info, d, lethal)
	elif weapon_s == "machete" or weapon_s == "stone_axe" or weapon_s == "shovel" or weapon_s == "stone_pickaxe" or weapon_s == "crowbar":
		_gore_melee(weapon_s, String(info.get("slash", "V")), d, lethal, amount)
	elif weapon_s == "torch":
		# 火把：胸口焦血沫 + 火星，不断肢
		var cp: Vector3 = _chest_world()
		Gore3D.blood_burst(get_parent(), cp, d, 0.75, false)
		FX3D.burst(get_parent(), cp, Color(1.0, 0.55, 0.16), 8, 2.6, 0.04, 0.35, -3.0, Vector3.UP, 70.0)
	elif weapon_s == "kick":
		Gore3D.blood_burst(get_parent(), _chest_world(), d, 0.7, false)
	elif weapon_s == "spike":
		# 地刺扎脚：脚边溅一摊
		var fp: Vector3 = global_position + Vector3(0.0, 0.08, 0.0) + facing * 0.15
		FX3D.burst(get_parent(), fp, Color(0.46, 0.035, 0.04), 10, 2.6, 0.04, 0.36, -14.0, Vector3.UP, 55.0)
		Gore3D.splat_dot(get_parent(), fp, 0.16, 14.0)


func _chest_world() -> Vector3:
	if model != null and model.torso != null:
		return model.torso.to_global(Vector3(0.0, 0.34, -0.19))
	return global_position + Vector3(0.0, 1.3 * scale_f, 0.0) + facing * 0.18


func _slash_tangent(slash: String) -> Vector3:
	# 躯干局部：V 右上→左下斜劈；L 横扫；R 左肩→右下反斜劈
	if slash == "L":
		return Vector3(1.0, 0.02, 0.0)
	if slash == "R":
		return Vector3(-0.70, 0.66, 0.0)
	return Vector3(0.72, -0.62, 0.0)


func _gore_melee(weapon_s: String, slash: String, d: Vector3, lethal: bool, _amount: float) -> void:
	var parent: Node3D = get_parent()
	var mats: Array = model.mats
	var hp_info: Dictionary = Gore3D.torso_hit_point(self, -d, 0.0)
	var tpos: Vector3 = hp_info["pos"]
	var tn: Vector3 = hp_info["normal"]
	var tangent := _slash_tangent(slash)
	var chest_w: Vector3 = model.torso.to_global(tpos)
	if weapon_s == "machete":
		Gore3D.add_wound(model.torso, mats, tpos, tn, tangent, 0.27, 0.075, "gash")
		if lethal:
			_gore_kill_slash(slash, d, 1.25)
			_gore_kill_extra_arm(slash, d, 1.15)   # v0.86.2 致死斩首后再甩断一条胳膊 + 爆浆碎肉，俯视角下看得出断肢
			Gore3D.blood_burst(parent, chest_w, d, 2.0, true)
		elif slash == "L" and _gore_pick_arm_side() != 0.0:
			# 横扫非致死：削掉靠挥砍方向那一侧的胳膊，丧尸掉一条胳膊继续扑
			_gore_detach_arm(_gore_pick_arm_side() < 0.0, d, 1.05)
		else:
			Gore3D.blood_burst(parent, chest_w, d, 0.95, false)
	elif weapon_s == "stone_axe":
		if lethal:
			Gore3D.add_wound(model.torso, mats, tpos, tn, tangent, 0.20, 0.10, "gash")
			_gore_kill_slash("V", d, 1.15)
			_gore_kill_extra_arm("V", d, 1.05)
			Gore3D.blood_burst(parent, chest_w, d, 2.0, true)
		elif _gore_pick_arm_side() != 0.0 and kind != "brute":
			_gore_detach_arm(_gore_pick_arm_side() < 0.0, d, 1.15)
		else:
			Gore3D.add_wound(model.torso, mats, tpos, tn, tangent, 0.18, 0.115, "gash")
			Gore3D.blood_burst(parent, chest_w, d, 1.0, false)
	elif weapon_s == "shovel":
		Gore3D.add_wound(model.torso, mats, tpos, tn, tangent, 0.30, 0.085, "gash")
		if lethal:
			_gore_kill_slash("V", d, 1.0)
			Gore3D.blood_burst(parent, chest_w, d, 1.5, true)
		elif _gore_pick_arm_side() != 0.0 and kind != "brute":
			_gore_detach_arm(_gore_pick_arm_side() < 0.0, d, 1.05)
		else:
			Gore3D.blood_burst(parent, chest_w, d, 1.05, false)
	elif weapon_s == "stone_pickaxe":
		# 镐尖凿穿：圆血洞，不斩首
		Gore3D.add_wound(model.torso, mats, tpos, tn, tangent, 0.10, 0.10, "hole")
		Gore3D.blood_burst(parent, chest_w, d, 1.15 if lethal else 0.9, lethal)
		if lethal and not _gore_head_gone and model.head != null:
			var hh: Dictionary = Gore3D.head_hit_point(self, -d, 0.35)
			Gore3D.add_wound(model.head, mats, hh["pos"], hh["normal"], Vector3(0.6, 0.8, 0.0), 0.095, 0.085, "hole")
			Gore3D.blood_burst(parent, model.head.to_global(hh["pos"]), d + Vector3(0.0, 0.4, 0.0), 1.4, true)
	else:
		# 撬棍：钝器砸开大片淤血裂口 + 颅骨敲裂，不断肢不斩首
		Gore3D.add_wound(model.torso, mats, tpos, tn, tangent, 0.17, 0.105, "gash")
		Gore3D.blood_burst(parent, chest_w, d, 1.05 if not lethal else 1.5, lethal)
		if lethal and not _gore_head_gone and model.head != null:
			var ch: Dictionary = Gore3D.head_hit_point(self, -d, 0.30)
			Gore3D.add_wound(model.head, mats, ch["pos"], ch["normal"], Vector3(0.7, 0.25, 0.65), 0.15, 0.075, "gash")
			Gore3D.blood_burst(parent, model.head.to_global(ch["pos"]), d + Vector3(0.0, 0.5, 0.0), 1.3, true)


func _gore_pick_arm_side() -> float:
	# 优先削左臂（-1），左臂已断再削右臂（+1）；都断了返回 0
	if not _gore_arm_l_gone and model != null and model.arm_l != null:
		return -1.0
	if not _gore_arm_r_gone and model != null and model.arm_r != null:
		return 1.0
	return 0.0


## v0.86.2 致死追加断肢：挑没断过的那条胳膊甩出去（已断一条就甩另一条），再崩几块碎肉
func _gore_kill_extra_arm(slash: String, d: Vector3, power: float) -> void:
	var left_v := Vector3(d.z, 0.0, -d.x)
	var prefer_left: bool = slash != "R"
	if prefer_left:
		if not _gore_detach_arm(true, d, power):
			_gore_detach_arm(false, d, power)
	else:
		if not _gore_detach_arm(false, d, power):
			_gore_detach_arm(true, d, power)
	var parent: Node3D = get_parent()
	if parent != null and is_instance_valid(parent):
		var base: Vector3 = global_position + Vector3(0.0, 0.95 * scale_f, 0.0)
		for i in 6:
			var v: Vector3 = Vector3(randf_range(-1.6, 1.6), randf_range(1.6, 3.6), randf_range(-1.6, 1.6)) + d * 1.4 + left_v * randf_range(-0.8, 0.8)
			Gore3D.make_chunk(parent, base + Vector3(randf_range(-0.12, 0.12), randf_range(-0.1, 0.2), randf_range(-0.12, 0.12)), v, randf_range(0.035, 0.06) * scale_f, Color(0.46, 0.05, 0.055), 5.0)


func _gore_kill_slash(slash: String, d: Vector3, power: float) -> void:
	if _gore_head_gone:
		return
	var left_v := Vector3(d.z, 0.0, -d.x)
	var right_v := Vector3(-d.z, 0.0, d.x)
	var lv: Vector3
	if slash == "L":
		lv = left_v * 3.1 + d * 0.7 + Vector3(0.0, 3.2, 0.0)
	elif slash == "R":
		lv = right_v * 2.7 + d * 1.1 + Vector3(0.0, 2.8, 0.0)
	else:
		lv = d * 1.6 + Vector3(0.0, 3.4, 0.0)
	_gore_detach_head(lv, 6.5 if slash != "V" else 4.8, power)


func _neck_local(brute: bool) -> Array:
	# [局部位置, 断口法线(躯干局部), 断口半径]
	if brute:
		return [Vector3(0.0, 0.672, -0.185), Vector3(0.0, 0.86, -0.42).normalized(), 0.112]
	return [Vector3(0.0, 0.648, -0.098), Vector3(0.0, 0.90, -0.30).normalized(), 0.066]


func _gore_detach_head(vel: Vector3, spin_amt: float, power: float = 1.0) -> void:
	if _gore_head_gone or model == null or model.head == null:
		return
	var parent: Node3D = get_parent()
	if parent == null or not is_instance_valid(parent):
		return
	_gore_head_gone = true
	var sf := scale_f
	var brute := kind == "brute"
	var head_node: Node3D = model.head
	var pivot_w: Vector3 = head_node.global_position
	var nk: Array = _neck_local(brute)
	var neck_local: Vector3 = nk[0]
	var neck_normal: Vector3 = nk[1]
	var neck_r: float = float(nk[2])
	var neck_w: Vector3 = model.torso.to_global(neck_local)
	# 1) 断头肉块（整颗头带头发独立飞出，绕断口翻滚）
	var spin := Vector3(randf_range(-spin_amt, spin_amt), randf_range(-spin_amt * 0.6, spin_amt * 0.6), randf_range(-spin_amt, spin_amt))
	Gore3D.make_gib_from_node(head_node, parent, vel, spin, 0.14 * sf, pivot_w)
	head_node.visible = false
	# 2) 脖子断口血桩
	Gore3D.add_stump(model.torso, model.mats, neck_local, neck_normal, neck_r, true)
	# 3) 断口血泉（向上冲起） + 血泊
	Gore3D.blood_burst(parent, neck_w, Vector3(0.0, 1.0, 0.0) + vel.normalized() * 0.30, 2.0 * power, true)
	FX3D.burst(parent, neck_w, Color(0.44, 0.032, 0.04), 32, 4.8 * sqrt(power), 0.068, 0.85, -15.0, Vector3(0.0, 1.0, 0.0), 36.0)
	Gore3D.ground_splatter(parent, Vector3(global_position.x + vel.x * 0.12, 0.0, global_position.z + vel.z * 0.12), 0.82 * sf, _rng.randi_range(1, 9999), Vector3(vel.x, 0.0, vel.z), 2.0 * sf, 40.0)
	for i in 4:
		var mv: Vector3 = Vector3(randf_range(-1.3, 1.3), randf_range(1.8, 3.2), randf_range(-1.3, 1.3)) + Vector3(vel.x, 0.0, vel.z) * 0.25
		Gore3D.make_chunk(parent, neck_w + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)), mv, randf_range(0.034, 0.052) * sf, Color(0.46, 0.05, 0.055), 5.0)
	_gore_add_stump(model.torso, neck_local, 2.2, 1.3)


func _gore_headshot(weapon_s: String, rdir: Vector3, hdir: Vector3) -> void:
	if _gore_head_gone or model == null or model.head == null:
		return
	var parent: Node3D = get_parent()
	if parent == null or not is_instance_valid(parent):
		return
	var sf := scale_f
	var brute := kind == "brute"
	var head_node: Node3D = model.head
	var hw: Vector3 = head_node.to_global(Vector3(0.0, 0.12, 0.0))
	var nk: Array = _neck_local(brute)
	var neck_local: Vector3 = nk[0]
	var neck_normal: Vector3 = nk[1]
	var neck_r: float = float(nk[2])
	var neck_w: Vector3 = model.torso.to_global(neck_local)
	_gore_head_gone = true
	if weapon_s == "shotgun":
		# 霰弹近距离爆头：整颗头颅炸碎（不出完整飞头，骨片+脑浆+碎肉横飞）
		head_node.visible = false
		Gore3D.burst_head_chunks(parent, hw, rdir, sf, 14)
		FX3D.burst(parent, hw, Color(0.50, 0.035, 0.04), 34, 6.2, 0.07, 0.55, -13.0, rdir + Vector3(0.0, 0.30, 0.0), 58.0)
		FX3D.burst(parent, hw, Color(0.64, 0.12, 0.10), 16, 4.2, 0.10, 0.34, -5.0, rdir + Vector3(0.0, 0.25, 0.0), 62.0)
		FX3D.burst(parent, hw, Color(0.68, 0.44, 0.44), 8, 3.0, 0.05, 0.34, -8.0, rdir + Vector3(0.0, 0.35, 0.0), 55.0)
	else:
		# 子弹爆头：整颗头被掀飞 + 颅腔炸出脑浆骨片
		var vel: Vector3 = rdir * 2.4 + Vector3(0.0, 2.3, 0.0)
		var spin := Vector3(randf_range(-11.0, 11.0), randf_range(-7.0, 7.0), randf_range(-11.0, 11.0))
		Gore3D.make_gib_from_node(head_node, parent, vel, spin, 0.14 * sf, head_node.global_position)
		head_node.visible = false
		Gore3D.burst_head_chunks(parent, hw, rdir, sf, 8)
		FX3D.burst(parent, hw, Color(0.50, 0.035, 0.04), 26, 5.2, 0.06, 0.48, -13.0, rdir + Vector3(0.0, 0.35, 0.0), 60.0)
		FX3D.burst(parent, hw, Color(0.68, 0.44, 0.44), 6, 2.6, 0.05, 0.34, -8.0, rdir + Vector3(0.0, 0.40, 0.0), 50.0)
		FX3D.burst(parent, hw, Color(0.64, 0.12, 0.10), 10, 3.4, 0.09, 0.26, -5.0, rdir, 72.0)
	Gore3D.add_stump(model.torso, model.mats, neck_local, neck_normal, neck_r, true)
	Gore3D.ground_splatter(parent, Vector3(global_position.x - hdir.x * 0.15, 0.0, global_position.z - hdir.z * 0.15), 0.66 * sf, _rng.randi_range(1, 9999), hdir, 1.5 * sf)
	_gore_add_stump(model.torso, neck_local, 2.0, 1.25)


func _gore_head_wound(weapon_s: String, rdir: Vector3, hdir: Vector3) -> void:
	# 子弹打到头但没打死：脸/颅侧被打穿一个洞，喷血 + 少量组织碎屑（头还在）
	if model == null or model.head == null or _gore_head_gone:
		return
	var parent: Node3D = get_parent()
	if parent == null or not is_instance_valid(parent):
		return
	var hh: Dictionary = Gore3D.head_hit_point(self, -hdir, 0.30)
	var hpos: Vector3 = hh["pos"]
	var hn: Vector3 = hh["normal"]
	var hw: Vector3 = model.head.to_global(hpos)
	if weapon_s == "shotgun":
		Gore3D.add_wound(model.head, model.mats, hpos, hn, _slash_tangent("V"), 0.16, 0.085, "gash")
		Gore3D.burst_head_chunks(parent, hw, rdir, scale_f, 3)
		FX3D.burst(parent, hw, Color(0.50, 0.035, 0.04), 18, 4.4, 0.055, 0.42, -12.0, rdir + Vector3(0.0, 0.25, 0.0), 55.0)
	else:
		var r: float = 0.036 if weapon_s == "rifle" else 0.030
		Gore3D.add_wound(model.head, model.mats, hpos, hn, Vector3(0.6, 0.8, 0.0), r * 2.0, r * 2.0, "hole")
		FX3D.burst(parent, hw, Color(0.50, 0.035, 0.04), 12, 3.6, 0.048, 0.38, -12.0, rdir + Vector3(0.0, 0.22, 0.0), 48.0)
		FX3D.burst(parent, hw, Color(0.64, 0.12, 0.10), 5, 2.4, 0.08, 0.24, -4.0, rdir, 60.0)
		if randf() < 0.5:
			Gore3D.make_chunk(parent, hw, rdir * 2.2 + Vector3(randf_range(-1.0, 1.0), 1.8, randf_range(-1.0, 1.0)), 0.034 * scale_f, Color(0.62, 0.10, 0.10), 4.0)
	Gore3D.blood_burst(parent, hw, rdir + Vector3(0.0, 0.15, 0.0), 1.1, true)


func _gore_gun(weapon_s: String, info: Dictionary, d: Vector3, lethal: bool) -> void:
	if model == null or get_parent() == null or not is_instance_valid(get_parent()):
		return
	var parent: Node3D = get_parent()
	var sf := scale_f
	var mats: Array = model.mats
	var zone := String(info.get("zone", "torso"))
	if zone == "":
		zone = "torso"
	var rdir: Vector3 = d
	if info.has("ray_dir"):
		var rd: Vector3 = info["ray_dir"]
		if rd.length() > 0.001:
			rdir = rd.normalized()
	var hdir := Vector3(rdir.x, 0.0, rdir.z)
	if hdir.length() > 0.001:
		hdir = hdir.normalized()
	else:
		hdir = d if d.length() > 0.001 else facing
	if zone == "head":
		if not _gore_head_gone:
			if lethal:
				_gore_headshot(weapon_s, rdir, hdir)
			else:
				_gore_head_wound(weapon_s, rdir, hdir)
		return
	if zone == "pelvis" or zone == "legs":
		var pz: Dictionary = Gore3D.pelvis_hit_point(self, -hdir)
		var ppos: Vector3 = pz["pos"]
		var pn: Vector3 = pz["normal"]
		if zone == "legs":
			ppos += Vector3(0.0, -0.07, 0.0)
		Gore3D.add_wound(model.pelvis, mats, ppos, pn, Vector3(1.0, 0.25, 0.0), 0.085, 0.085, "hole")
		Gore3D.blood_burst(parent, model.pelvis.to_global(ppos), d, 1.0, false)
		return
	# 躯干贯穿（射穿干瘪镂空的身子）：前面入口小洞 → 背面出口大洞 → 背后沿弹道喷出血雾/碎肉 → 背后地面拖溅
	var hp_info: Dictionary = Gore3D.torso_hit_point(self, -hdir, 0.0)
	var tpos: Vector3 = hp_info["pos"]
	var tn: Vector3 = hp_info["normal"]
	var hole_r: float = 0.040
	if weapon_s == "rifle":
		hole_r = 0.048
	elif weapon_s == "shotgun":
		hole_r = 0.060
	Gore3D.add_wound(model.torso, mats, tpos, tn, Vector3(1.0, 0.3, 0.0), hole_r * 2.0, hole_r * 2.0, "hole")
	var back_info: Dictionary = Gore3D.torso_hit_point(self, hdir, 0.0)
	var bpos: Vector3 = back_info["pos"]
	var bn: Vector3 = back_info["normal"]
	Gore3D.add_wound(model.torso, mats, bpos, bn, Vector3(1.0, 0.3, 0.0), hole_r * 3.0, hole_r * 3.0, "hole")
	var back_w: Vector3 = model.torso.to_global(bpos)
	var chest_w: Vector3 = model.torso.to_global(tpos)
	_gore_torso_holes += 1
	# 出口喷血：沿子弹方向从背后喷出（比入口大）
	FX3D.burst(parent, back_w, Color(0.50, 0.035, 0.04), 18, 5.2, 0.052, 0.40, -9.0, rdir + Vector3(0.0, 0.18, 0.0), 30.0)
	FX3D.burst(parent, back_w, Color(0.64, 0.10, 0.09), 7, 3.2, 0.09, 0.24, -3.5, rdir, 36.0)
	# 入口小血雾
	Gore3D.blood_burst(parent, chest_w, d, 0.7, false)
	# 背后地面喷溅（沿弹道方向拖出去）
	Gore3D.ground_splatter(parent, Vector3(back_w.x, 0.0, back_w.z) + Vector3(hdir.x, 0.0, hdir.z) * 0.55, 0.24 * sf, _rng.randi_range(1, 9999), hdir, 1.5 * sf)
	# 贯穿带出来的肉末碎块
	if weapon_s != "uzi" or randf() < 0.5:
		var n_ch: int = 3 if weapon_s == "shotgun" else 1
		for i in n_ch:
			var v: Vector3 = hdir * randf_range(2.0, 3.6) + Vector3(randf_range(-1.4, 1.4), randf_range(1.4, 2.8), randf_range(-1.4, 1.4))
			Gore3D.make_chunk(parent, back_w, v, 0.042 * sf, Color(0.44, 0.07, 0.075), 4.0)


func _gore_detach_arm(is_left: bool, d: Vector3, power: float) -> bool:
	if model == null or get_parent() == null or not is_instance_valid(get_parent()):
		return false
	if is_left and _gore_arm_l_gone:
		return false
	if not is_left and _gore_arm_r_gone:
		return false
	var arm_node: Node3D = model.arm_l if is_left else model.arm_r
	if arm_node == null:
		return false
	var parent: Node3D = get_parent()
	var sf := scale_f
	var side_f := -1.0 if is_left else 1.0
	var brute := kind == "brute"
	if is_left:
		_gore_arm_l_gone = true
	else:
		_gore_arm_r_gone = true
	var lpos := Vector3(side_f * 0.342, 0.465, -0.03) if brute else Vector3(side_f * 0.252, 0.498, -0.082)
	var lnorm := Vector3(side_f, 0.28, -0.18).normalized()
	var stump_w: Vector3 = model.torso.to_global(lpos)
	# 断臂飞散方向：攻击者视角的对应侧（left_v 为攻击者左手方向）
	var left_v := Vector3(d.z, 0.0, -d.x)
	var side_v: Vector3 = left_v * (1.0 if is_left else -1.0)
	var vel: Vector3 = side_v * 2.5 * power + d * 0.8 + Vector3(0.0, 3.3 * power, 0.0)
	var spin := Vector3(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0), randf_range(-9.0, 9.0))
	Gore3D.make_gib_from_node(arm_node, parent, vel, spin, 0.13 * sf, stump_w)
	arm_node.visible = false
	Gore3D.add_stump(model.torso, model.mats, lpos, lnorm, 0.135 if brute else 0.078, true)
	Gore3D.blood_burst(parent, stump_w, side_v * 0.8 + Vector3(0.0, 0.45, 0.0), 1.3 * power, true)
	FX3D.burst(parent, stump_w, Color(0.44, 0.032, 0.04), 14, 3.6, 0.05, 0.6, -14.0, Vector3(0.0, 0.8, 0.0) + side_v * 0.5, 42.0)
	Gore3D.ground_splatter(parent, Vector3(global_position.x + side_v.x * 0.55, 0.0, global_position.z + side_v.z * 0.55), 0.34 * sf, _rng.randi_range(1, 9999), side_v, 0.9 * sf)
	_gore_add_stump(model.torso, lpos, 1.9, 1.05)
	return true


func _gore_add_stump(part: Node3D, local_pos: Vector3, dur: float, power: float) -> void:
	_gore_stumps.append({"part": part, "local": local_pos, "t": dur, "acc": 0.0, "power": power})


func _gore_update_stumps(delta: float) -> void:
	if _gore_stumps.is_empty():
		return
	var parent: Node3D = get_parent()
	var i := _gore_stumps.size() - 1
	while i >= 0:
		var st: Dictionary = _gore_stumps[i]
		st["t"] = float(st["t"]) - delta
		if float(st["t"]) <= 0.0:
			_gore_stumps.remove_at(i)
		else:
			st["acc"] = float(st["acc"]) + delta
			if float(st["acc"]) >= 0.095:
				st["acc"] = 0.0
				var part = st["part"]
				if part != null and is_instance_valid(part) and parent != null and is_instance_valid(parent) and parent.is_inside_tree():
					var wp: Vector3 = (part as Node3D).to_global(st["local"])
					var k: float = clampf(float(st["t"]) / 0.55, 0.30, 1.0) * float(st["power"])
					FX3D.burst(parent, wp, Color(0.42, 0.03, 0.035), int(5.0 * k) + 2, 2.0 * k + 0.9, 0.036, 0.34, -9.5, Vector3(0.0, 1.0, 0.0) + facing * 0.22, 34.0)
					FX3D.burst(parent, wp, Color(0.52, 0.04, 0.05), int(3.0 * k) + 1, 1.5 * k + 0.5, 0.028, 0.30, -9.0, Vector3.UP, 40.0)
		i -= 1