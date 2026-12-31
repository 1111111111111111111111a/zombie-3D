class_name Zombie3D
extends CharacterBody3D
## 3D 原型丧尸：蹒跚游荡 / 发现玩家后追击 / 近身前摇后挥抓 / 被打倒后倒地淡出。

signal died(z: Zombie3D)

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
	if dead:
		burn_t = 0.0
		_dead_t += delta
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
			else:
				mv = _wander(delta)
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


func take_damage(amount: float, dir: Vector3, _from: Node3D = null) -> void:
	if dead:
		return
	hp -= amount
	_knock += dir.normalized() * (3.6 if kind != "brute" else 1.1)
	model.play_hit()
	_bar_mat.set_shader_parameter("ratio", clampf(hp / max_hp, 0.0, 1.0))
	if state == "idle":
		state = "chase"
	if model != null:
		model.z_feeding = false
	var d := dir.normalized()
	var hit_pos := global_position + Vector3(0.0, 1.3 * scale_f, 0.0) + d * 0.28
	FX3D.burst(get_parent(), hit_pos, Color(0.50, 0.05, 0.04), 13, 3.6, 0.048, 0.40, -16.0, Vector3(0.0, 0.8, 0.0) + d * 0.4, 65.0)
	FX3D.burst(get_parent(), hit_pos, Color(0.95, 0.78, 0.45), 5, 3.6, 0.04, 0.22, -14.0, Vector3(0.0, 0.8, 0.0) + d * 0.4, 72.0)
	FX3D.spawn_number(get_parent(), global_position + Vector3(0.0, 2.25 * scale_f, 0.0), str(int(round(amount))), Color(1.0, 0.93, 0.55), null, 72)
	if hp <= 0.0:
		_die(d)


func apply_burn(dps: float, dur: float) -> void:
	if dead:
		return
	burn_dps = maxf(burn_dps * 0.5, dps) if burn_t > 0.0 else dps
	burn_t = maxf(burn_t, dur)


func _die(d: Vector3) -> void:
	burn_t = 0.0
	dead = true
	state = "dead"
	collision_layer = 0
	collision_mask = 0
	model.die()
	_bar.visible = false
	FX3D.burst(get_parent(), global_position + Vector3(0.0, 1.1, 0.0), Color(0.5, 0.06, 0.05), 26, 5.0, 0.08, 0.6, -14.0, Vector3.UP, 90.0)
	died.emit(self)