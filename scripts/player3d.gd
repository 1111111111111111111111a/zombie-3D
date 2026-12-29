class_name Player3D
extends CharacterBody3D
## 3D 原型主角：WASD 移动 / Shift 跑 / C 切换蹲伏潜行 / 左键或空格挥砍，自动面向最近目标并劈向面前的丧尸、树或石头。

signal hp_changed(hp: float, max_hp: float)
signal inv_changed(inv: Dictionary)
signal hurt()
signal hit_landed()

const WALK_SPEED := 3.4
const RUN_SPEED := 5.8
const CROUCH_SPEED := 1.8        # 蹲走约为走路的一半，潜行更慢
const CROUCH_SENSE_MUL := 0.60   # 蹲着时丧尸的察觉半径打六折
const MAX_HP := 100.0
const ATTACK_RANGE := 2.45
const ATTACK_HALF_ARC := 1.15
const ATTACK_DUR := 0.42
const ATTACK_HIT_DELAY := 0.16
const ATTACK_RECOVER := 0.10
# 采集动作（v0.12）：砍树横砍 0.60s（0.30s 命中）、挖矿竖劈 0.72s（0.36s 命中）
const CHOP_DUR := 0.60
const CHOP_HIT_DELAY := 0.30
const MINE_DUR := 0.72
const MINE_HIT_DELAY := 0.36
const DMG := 34.0
const ARENA_LIMIT := 40.0

var hp := MAX_HP
var yaw := 0.0
var facing := Vector3(0.0, 0.0, -1.0)
var attack_cd := 0.0
var _swing_t := -1.0
var _swing_dur := ATTACK_DUR
var _swing_delay := ATTACK_HIT_DELAY
var _swing_mode := "slash"
var _hit_done := true
var _hurt_cd := 0.0

var model: Humanoid
var inv := {"wood": 0, "stone": 0}

# 演示机器人接管
var demo_control := false
var demo_move := Vector3.ZERO
var demo_run := false
var demo_crouch := false

# 蹲伏潜行
var crouched := false
var crouch_ratio := 0.0
var _crouch_key_was_down := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position = Vector3(0.0, 0.85, 0.0)
	add_child(cs)
	model = Humanoid.new()
	model.name = "Model"
	add_child(model)
	model.build("player")
	add_to_group("player")


func _physics_process(delta: float) -> void:
	attack_cd = maxf(0.0, attack_cd - delta)
	_hurt_cd = maxf(0.0, _hurt_cd - delta)

	var mv := Vector3.ZERO
	var running := false
	var want_crouch := false
	var want_attack := false
	if demo_control:
		mv = demo_move
		want_crouch = demo_crouch
		running = demo_run and not want_crouch
	else:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			mv.z -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			mv.z += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			mv.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			mv.x += 1.0
		# C 键切换蹲伏（按一下蹲、再按一下起）
		var c_down := Input.is_key_pressed(KEY_C)
		if c_down and not _crouch_key_was_down:
			crouched = not crouched
		_crouch_key_was_down = c_down
		want_crouch = crouched
		running = Input.is_key_pressed(KEY_SHIFT) and not want_crouch
		want_attack = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_J)

	crouch_ratio = move_toward(crouch_ratio, 1.0 if want_crouch else 0.0, delta * 5.0)
	model.crouch_ratio = crouch_ratio

	if want_attack:
		try_attack()

	if mv.length() > 0.05:
		mv = mv.normalized()
		# 挥砍前摇里站稳不动
		var sp := RUN_SPEED if running else WALK_SPEED
		if want_crouch:
			sp = CROUCH_SPEED
		if _swing_t > 0.0:
			sp *= 0.35
		velocity.x = mv.x * sp
		velocity.z = mv.z * sp
		if _swing_t <= 0.0:
			var tyaw := atan2(-mv.x, -mv.z)
			yaw = lerp_angle(yaw, tyaw, 1.0 - exp(-16.0 * delta))
		model.run_ratio = move_toward(model.run_ratio, 1.0 if (running and not want_crouch) else 0.45, delta * 4.5)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
		model.run_ratio = move_toward(model.run_ratio, 0.0, delta * 4.5)

	velocity.y = 0.0
	move_and_slide()
	global_position.x = clampf(global_position.x, -ARENA_LIMIT, ARENA_LIMIT)
	global_position.z = clampf(global_position.z, -ARENA_LIMIT, ARENA_LIMIT)
	global_position.y = 0.0
	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))

	if _swing_t > 0.0:
		_swing_t -= delta
		if not _hit_done and _swing_t <= _swing_dur - _swing_delay:
			_hit_done = true
			_do_hit()
		if _swing_t <= 0.0:
			_swing_t = -1.0


func is_crouching() -> bool:
	return crouch_ratio > 0.5


func face_pos(p: Vector3) -> void:
	var to := p - global_position
	to.y = 0.0
	if to.length() > 0.01:
		yaw = atan2(-to.x, -to.z)


# 这次出手该用哪套动作：身边有丧尸 → 战斗挥砍；面前是树 → 横砍；面前是石头 → 竖挖
func _scan_action() -> String:
	var tree := get_tree()
	if tree == null:
		return "slash"
	for z in tree.get_nodes_in_group("zombies"):
		if z.dead:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		if to.length() < 3.6:
			return "slash"
	var best_kind := "slash"
	var best_d := 2.45
	for r in tree.get_nodes_in_group("resources"):
		if r.dead:
			continue
		var to: Vector3 = r.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d <= 2.45:
			var ang := facing.angle_to(to.normalized()) if d > 0.05 else 0.0
			if ang <= 1.2 and d < best_d:
				best_d = d
				best_kind = "chop" if r.kind == "tree" else "mine"
	return best_kind


func try_attack() -> void:
	if attack_cd > 0.0:
		return
	var mode := _scan_action()
	var dur := ATTACK_DUR
	var delay := ATTACK_HIT_DELAY
	if mode == "chop":
		dur = CHOP_DUR
		delay = CHOP_HIT_DELAY
	elif mode == "mine":
		dur = MINE_DUR
		delay = MINE_HIT_DELAY
	_swing_mode = mode
	_swing_dur = dur
	_swing_delay = delay
	attack_cd = dur + ATTACK_RECOVER
	_swing_t = dur
	_hit_done = false
	model.play_attack(dur, mode)


func _do_hit() -> void:
	var tree := get_tree()
	if tree == null:
		return
	# 自动面向最近的丧尸
	var zs := tree.get_nodes_in_group("zombies")
	var best: Node3D = null
	var best_d := 3.6
	for z in zs:
		if z.dead:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d:
			best_d = d
			best = z
	if best != null:
		face_pos(best.global_position)
		rotation.y = yaw
		facing = Vector3(-sin(yaw), 0.0, -cos(yaw))

	if _swing_mode == "mine":
		# 竖劈：竖直面的弧形刀光（从上往下砸向石面）
		FX3D.spawn_smash(get_parent(), global_position + Vector3(0.0, 0.95, 0.0), yaw, 1.75)
	elif _swing_mode == "chop":
		# 横砍：水平弧形刀光，半径按刀身够得到的距离收窄
		FX3D.spawn_slash(get_parent(), global_position + Vector3(0.0, 1.10, 0.0), yaw, 1.75, 115.0)
	else:
		FX3D.spawn_slash(get_parent(), global_position + Vector3(0.0, 1.0, 0.0), yaw, ATTACK_RANGE + 0.35, 130.0)

	var hit_any := false
	var hit_pos := global_position + facing * 1.5 + Vector3(0.0, 1.2, 0.0)
	for z in zs:
		if z.dead:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d <= ATTACK_RANGE + 0.40:
			var ang := facing.angle_to(to.normalized()) if d > 0.05 else 0.0
			if ang <= ATTACK_HALF_ARC or d < 1.15:
				z.take_damage(DMG, facing, self)
				hit_any = true
				hit_pos = z.global_position + Vector3(0.0, 0.0, 0.0)
	if not hit_any:
		for r in tree.get_nodes_in_group("resources"):
			if r.dead:
				continue
			var to: Vector3 = r.global_position - global_position
			to.y = 0.0
			var d := to.length()
			if d <= 2.45:
				var ang := facing.angle_to(to.normalized()) if d > 0.05 else 0.0
				if ang <= 1.2:
					r.hit(facing)
					hit_any = true
					hit_pos = r.global_position + Vector3(0.0, 1.0, 0.0)
					face_pos(r.global_position)
					rotation.y = yaw
					break

	if hit_any:
		hit_landed.emit()


func take_damage(dmg: float) -> void:
	if _hurt_cd > 0.0 or hp <= 0.0:
		return
	_hurt_cd = 0.18
	hp = maxf(0.0, hp - dmg)
	model.play_hit()
	hp_changed.emit(hp, MAX_HP)
	hurt.emit()


func add_item(kind: String, n: int) -> void:
	inv[kind] = int(inv.get(kind, 0)) + n
	inv_changed.emit(inv)