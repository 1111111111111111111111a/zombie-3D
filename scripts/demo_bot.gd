class_name DemoBot
extends Node
## 录制用的自动演示：走到树旁砍树 → 走到石头旁挖矿 → 三只游荡丧尸靠近清掉 → 破障冲撞者（巨型） → 收尾。
## 由 main.gd 在 --demo 参数下创建。

var main
var player: Player3D
var state := "intro"
var st := 0.0
var _atk_timer := 0.0
var _brute_spawned := false
var _done := false
var _spawned_walkers: Array = []


func setup(m) -> void:
	main = m
	player = m.player
	player.demo_control = true
	player.demo_move = Vector3.ZERO
	player.demo_run = false
	state = "intro"
	st = 0.0


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _go(s: String) -> void:
	state = s
	st = 0.0


func _nearest_zombie() -> Zombie3D:
	var best: Zombie3D = null
	var best_d := 1e9
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.dead:
			continue
		var d: float = _flat(z.global_position - player.global_position).length()
		if d < best_d:
			best_d = d
			best = z
	return best


func _walk_to(target: Vector3, stop_dist: float) -> bool:
	var to := _flat(target - player.global_position)
	if to.length() <= stop_dist:
		player.demo_move = Vector3.ZERO
		return true
	player.demo_move = to.normalized()
	return false


func _process(delta: float) -> void:
	if _done or player == null:
		return
	st += delta
	match state:
		"intro":
			player.demo_move = Vector3.ZERO
			if st > 2.0:
				_go("to_tree")

		"to_tree":
			if main.tree_demo == null or not is_instance_valid(main.tree_demo):
				_go("to_rock")
				return
			if _walk_to(main.tree_demo.global_position, 1.20):
				_go("chop")
				_atk_timer = 0.0

		"chop":
			# v0.15：按一次就进采集状态，角色自动循环挥动（0.8s 一刀 × 3）
			player.demo_move = Vector3.ZERO
			if _atk_timer <= 0.0:
				player.look_at_pos(main.tree_demo.global_position)
				player.try_attack()
				_atk_timer = 99.0
			if main.tree_demo.dead:
				_go("after_chop")

		"after_chop":
			player.demo_move = Vector3.ZERO
			if st > 2.4:   # 等树倒下 + 0.5s 后碎裂 + 木材飞回角色
				_go("to_rock")

		"to_rock":
			if main.rock_demo == null or not is_instance_valid(main.rock_demo):
				_go("after_mine")
				return
			if _walk_to(main.rock_demo.global_position, 1.35):
				_go("mine")
				_atk_timer = 0.0

		"mine":
			# v0.15：按一次就进采集状态，自动循环（0.6s 一下 × 4）
			player.demo_move = Vector3.ZERO
			if _atk_timer <= 0.0:
				player.look_at_pos(main.rock_demo.global_position)
				player.try_attack()
				_atk_timer = 99.0
			if main.rock_demo.dead:
				_go("after_mine")

		"after_mine":
			player.demo_move = Vector3.ZERO
			if st > 1.5:
				# 游荡者从营地空地上沿刷出（空地内没有树，保证镜头里看得清）
				var pts := [Vector3(1.2, 0.0, -12.0), Vector3(4.6, 0.0, -12.2), Vector3(8.0, 0.0, -12.0)]
				for o in pts:
					_spawned_walkers.append(main.spawn_zombie("walker", o, true))
				_go("wait_zombies")

		"wait_zombies":
			player.demo_move = Vector3.ZERO
			var n := _nearest_zombie()
			if n != null:
				player.look_at_pos(n.global_position)
				var d := _flat(n.global_position - player.global_position).length()
				if d < 7.6:
					_go("fight")

		"fight":
			var n2 := _nearest_zombie()
			if n2 == null:
				if not _brute_spawned:
					_go("to_center")
				else:
					_go("outro")
			else:
				_engage(n2)

		"to_center":
			# 打完游荡者后先回到营地空地中央，再放破障冲撞者，避免打到树后面看不见
			if _walk_to(Vector3(4.5, 0.0, -2.2), 0.5):
				_brute_spawned = true
				main.spawn_zombie("brute", Vector3(4.5, 0.0, -11.8), true)
				_go("brute_wait")

		"brute_wait":
			player.demo_move = Vector3.ZERO
			var n3 := _nearest_zombie()
			if n3 != null:
				player.look_at_pos(n3.global_position)
				var d3 := _flat(n3.global_position - player.global_position).length()
				if d3 < 8.6:
					_go("fight")

		"outro":
			player.demo_move = Vector3.ZERO
			player.look_at_pos(player.global_position + Vector3(0.0, 0.0, 1.0))
			if st > 2.6:
				_done = true
				if "--demoquit" in OS.get_cmdline_user_args():
					get_tree().quit()


func _engage(z: Zombie3D) -> void:
	var to := _flat(z.global_position - player.global_position)
	var d := to.length()
	player.look_at_pos(z.global_position)
	if d > 2.1:
		player.demo_move = to.normalized()
	else:
		player.demo_move = Vector3.ZERO
		player.try_attack()