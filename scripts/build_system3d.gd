class_name BuildSystem3D
extends Node3D

# 《废土孤影》建造系统主控（对标 LDoE 锤子四模式 + 明日之后 2m 网格蓝图）
# 网格 2.0m：地板/地刺按格 (ix,iz)，墙/门/窗吸附到格边（横边 h:ix,iz 或竖边 v:ix,iz），同位置去重。

const BP = preload("res://scripts/build_piece3d.gd")
const FX3D = preload("res://scripts/fx3d.gd")

const GRID := 2.0
const WALL_H := 2.2
const BUILD_REACH := 7.5
const SPIKE_RANGE := 0.88
const SPIKE_DMG := 18.0
const SPIKE_PERIOD := 1.2

# 楼层（v0.81）：层高 FLOOR_H=2.4m；楼板/楼梯/墙都带 level（0=1F）；key 0 层不带后缀，高层加 "@L"
const FLOOR_H := 2.40
const MAX_FLOORS := 5
const SLAB_STEP := 0.55
const STAIR_LIFT := 0.9
const WALL_CLASS := ["wall", "halfwall", "lowwall"]
const CELL_KINDS := ["floor", "spike", "slab", "stair", "campfire"]

const MODE_NAMES := {"build": "建造", "upgrade": "升级", "repair": "修理", "demolish": "拆除"}
const PIECE_ORDER := ["floor", "wall", "halfwall", "lowwall", "door", "window", "stair", "slab", "spike", "campfire"]
const PIECE_NAMES := {"floor": "木地板", "wall": "木墙", "halfwall": "半身墙", "lowwall": "矮墙", "door": "木门墙", "window": "窗墙", "stair": "木楼梯", "slab": "木楼板", "spike": "地刺", "campfire": "篝火"}

var player: Node3D = null
var cam: Camera3D = null
var hud: Node = null
var main_ref: Node = null
var demo_control_build := false       # 演示/无头测试时接管幽灵光标，不跟随鼠标
var unlocked_floors := 2              # 营地等级解锁的可建层数（软上限 5，留给营地经营系统调）
var view_level := -1                  # 当前渲染可见到的楼层（按玩家所在层，楼上构件隐藏防俯视遮挡）

var active := false
var mode := "build"
var cur_piece := "wall"
var edge_dir := 0                     # 旋转按钮偏移（0..3），把最近边顺次换到下一条边
var preview_world := Vector3.ZERO
var target_key := ""                  # 升级/修理/拆除当前指向的已有建筑 key
var target_hint := ""
var manual_timer := 0.0

var pieces: Dictionary = {}           # key -> BuildPiece3D
var _ghost: Node3D = null
var _ghost_kind := ""
var _ghost_tier := -1
var _ghost_state := -1
var _spike_cd: Dictionary = {}
var _grid_overlay: MeshInstance3D = null
var _grid_center := Vector2i(99999, 99999)
var _grid_level := -1
var _outline_root: Node3D = null
var _outline_bars: Array = []
var _outline_col := Color(0.4, 1.0, 0.5)
var _stats := {"built": 0, "upgraded": 0, "repaired": 0, "demolished": 0, "wall_dmg_events": 0, "spike_hits": 0, "z_destroyed": 0}


func setup(p: Node3D, c: Camera3D, h: Node, mref: Node) -> void:
	player = p
	cam = c
	hud = h
	main_ref = mref
	add_to_group("build_system")
	_build_overlays()


func stats() -> Dictionary:
	return _stats.duplicate()


func piece_count() -> int:
	return pieces.size()


# —————————————————— 网格几何工具 ——————————————————

static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.z / GRID))


static func cell_center(c: Vector2i) -> Vector3:
	return Vector3((float(c.x) + 0.5) * GRID, 0.0, (float(c.y) + 0.5) * GRID)


static func edge_key(etype: String, ex: int, ez: int) -> String:
	return "e:%s:%d,%d" % [etype, ex, ez]


static func _kv(base: String, lv: int) -> String:
	return base if lv <= 0 else "%s@%d" % [base, lv]


static func _tier_label(t: int) -> String:
	if t <= 1:
		return "木墙（一级）"
	if t == 2:
		return "石墙（二级）"
	return "铁墙（三级）"


static func edge_segment(etype: String, ex: int, ez: int) -> Array:
	if etype == "h":
		var a := Vector3(float(ex) * GRID, 0.0, float(ez) * GRID)
		var b := Vector3(float(ex + 1) * GRID, 0.0, float(ez) * GRID)
		return [a, b, (a + b) * 0.5]
	var a2 := Vector3(float(ex) * GRID, 0.0, float(ez) * GRID)
	var b2 := Vector3(float(ex) * GRID, 0.0, float(ez + 1) * GRID)
	return [a2, b2, (a2 + b2) * 0.5]


static func _seg_closest_2d(p: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var pa := Vector2(p.x - a.x, p.z - a.z)
	var ba := Vector2(b.x - a.x, b.z - a.z)
	var t := clampf(pa.dot(ba) / maxf(ba.length_squared(), 0.0001), 0.0, 1.0)
	var r := Vector2(a.x, a.z) + ba * t
	return r


static func seg_dist_2d(p: Vector3, a: Vector3, b: Vector3) -> float:
	var r := _seg_closest_2d(p, a, b)
	return Vector2(p.x, p.z).distance_to(r)


# 围绕格 (ix,iz) 的 4 条边：0 北边(h:ix,iz)、1 东边(v:ix+1,iz)、2 南边(h:ix,iz+1)、3 西边(v:ix,iz)
static func _cell_edge(c: Vector2i, idx: int) -> Array:
	var k := posmod(idx, 4)
	match k:
		0:
			return ["h", c.x, c.y]
		1:
			return ["v", c.x + 1, c.y]
		2:
			return ["h", c.x, c.y + 1]
		_:
			return ["v", c.x, c.y]


func _can_afford(cost: Dictionary) -> bool:
	if player == null:
		return false
	for ck in cost.keys():
		if int(player.inv.get(ck, 0)) < int(cost[ck]):
			return false
	return true


func _pay(cost: Dictionary) -> void:
	for ck in cost.keys():
		player.add_item(ck, -int(cost[ck]))


func _refund(cost: Dictionary) -> void:
	for ck in cost.keys():
		if int(cost[ck]) > 0:
			player.add_item(ck, int(cost[ck]))


func _res_near(p: Vector3, rad: float) -> bool:
	for r in get_tree().get_nodes_in_group("resources"):
		if r == null or not is_instance_valid(r) or r.is_queued_for_deletion():
			continue
		var d := Vector2(r.global_position.x - p.x, r.global_position.z - p.z).length()
		if d < rad:
			return true
	return false


func _res_near_segment(a: Vector3, b: Vector3, rad: float) -> bool:
	for r in get_tree().get_nodes_in_group("resources"):
		if r == null or not is_instance_valid(r) or r.is_queued_for_deletion():
			continue
		if seg_dist_2d(r.global_position, a, b) < rad:
			return true
	return false


func _actors_on_segment(a: Vector3, b: Vector3, rad: float, lv: int = 0) -> bool:
	var ly := float(lv) * FLOOR_H
	if player != null and absf(player.global_position.y - ly) < 1.25 and seg_dist_2d(player.global_position, a, b) < rad:
		return true
	if lv == 0:
		for z in get_tree().get_nodes_in_group("zombies"):
			if z != null and is_instance_valid(z) and not z.dead and seg_dist_2d(z.global_position, a, b) < rad:
				return true
	return false


# —————————————————— 楼层工具（v0.81） ——————————————————

func set_unlocked_floors(n: int) -> void:
	unlocked_floors = clampi(n, 1, MAX_FLOORS)


func player_level() -> int:
	if player == null:
		return 0
	return clampi(int(floor((player.global_position.y + 0.34) / FLOOR_H)), 0, MAX_FLOORS - 1)


# 建造光标所在平面高度：楼板建在头顶（当前层 +1），其余在当前层
func cursor_plane_y() -> float:
	if cur_piece == "slab" and mode == "build" and active:
		return float(player_level() + 1) * FLOOR_H
	return float(player_level()) * FLOOR_H


func set_view_level(lv: int) -> void:
	if lv == view_level:
		return
	view_level = lv
	for k in pieces.keys():
		var p: Node = pieces[k]
		if p != null and is_instance_valid(p):
			p.visible = int(p.level) <= lv


# 玩家脚下支撑高度：1F 地面 0；楼板（只算不高于 cur_y+可踏台阶的最高那层）；楼梯斜坡面
func surface_height(pos: Vector3, cur_y: float) -> float:
	if pieces.is_empty():
		return 0.0
	var c := cell_of(pos)
	var best := 0.0
	for lv in range(1, MAX_FLOORS):
		if pieces.has(_kv("b:%d,%d" % [c.x, c.y], lv)):
			var h := float(lv) * FLOOR_H
			if h <= cur_y + SLAB_STEP and h > best:
				best = h
	for lv in range(0, MAX_FLOORS - 1):
		var k := _kv("t:%d,%d" % [c.x, c.y], lv)
		if not pieces.has(k):
			continue
		var st: Node = pieces[k]
		if st == null or not is_instance_valid(st):
			continue
		var rel := Vector3(pos.x - st.global_position.x, 0.0, pos.z - st.global_position.z)
		rel = rel.rotated(Vector3.UP, -st.rotation.y)
		var t := clampf((rel.z + 1.0) * 0.5, 0.0, 1.0)
		var hh := float(lv) * FLOOR_H + t * FLOOR_H
		if hh <= cur_y + STAIR_LIFT and hh > best:
			best = hh
	return best


func _has_stair(lv: int) -> bool:
	for k in pieces.keys():
		var p: Node = pieces[k]
		if p != null and is_instance_valid(p) and not p.destroyed and p.piece_kind == "stair" and int(p.level) == lv:
			return true
	return false


func _count_walls(c: Vector2i, lv: int) -> int:
	var cnt := 0
	for ei in 4:
		var ed := _cell_edge(c, ei)
		var ek := _kv(edge_key(String(ed[0]), int(ed[1]), int(ed[2])), lv)
		if not pieces.has(ek):
			continue
		var pc: Node = pieces[ek]
		if pc != null and is_instance_valid(pc) and not pc.destroyed and pc.piece_kind in WALL_CLASS:
			cnt += 1
	return cnt


# 盖 slv+1 层（slv = 楼板 level）的结构检查（明日之后口径：3 层起下面各层承重墙必须全升到石/铁）
# 1F 无要求；2F 只要正下方(1F)该格有一面承重墙托着（木即可）；3F 下面 1、2F 全 ≥Lv2；4F 起下面各层全 ≥Lv3
func _structure_check(c: Vector2i, slv: int) -> Dictionary:
	var fno := slv + 1
	if slv <= 0:
		return {"ok": true, "reason": ""}
	if slv == 1:
		if _count_walls(c, 0) < 1:
			return {"ok": false, "reason": "2 层楼板下面要有一面承重墙托着（先在这格四周砌墙）"}
		return {"ok": true, "reason": ""}
	var need := mini(fno - 1, 3)
	for lv in range(0, slv):
		var cnt := 0
		var low_tier := 99
		for ei in 4:
			var ed := _cell_edge(c, ei)
			var ek := _kv(edge_key(String(ed[0]), int(ed[1]), int(ed[2])), lv)
			if not pieces.has(ek):
				continue
			var pc: Node = pieces[ek]
			if pc == null or not is_instance_valid(pc) or pc.destroyed or not (pc.piece_kind in WALL_CLASS):
				continue
			cnt += 1
			low_tier = mini(low_tier, int(pc.tier))
		if cnt == 0:
			return {"ok": false, "reason": "%d 层楼板下面每层都要有承重墙托着（%dF 这格缺墙）" % [fno, lv + 1]}
		if low_tier < need:
			return {"ok": false, "reason": "%d 层需要下面 %d 层承重墙全部升到%s" % [fno, slv, _tier_label(need)]}
	return {"ok": true, "reason": ""}


# —————————————————— 预览解算与合法性检查 ——————————————————

func resolve_preview(world_pt: Vector3) -> Dictionary:
	if mode != "build":
		var p := find_piece_near(world_pt, 1.45)
		if p == null:
			return {"ok": false, "state": 1, "reason": "光标处没有已建好的建筑", "pos": world_pt}
		var sub := _mode_target_sub(p)
		return {"ok": true, "state": 0, "reason": "", "pos": p.global_position, "target": p, "sub": sub}
	var player_p: Vector3 = player.global_position if player != null else Vector3.ZERO
	var plv := player_level()
	if cur_piece == "floor" or cur_piece == "spike" or cur_piece == "campfire":
		var c := cell_of(world_pt)
		var center := cell_center(c)
		var key := ("f:%d,%d" if cur_piece == "floor" else ("s:%d,%d" if cur_piece == "spike" else "c:%d,%d")) % [c.x, c.y]
		var ok := true
		var reason := ""
		var camp_d := Vector2(center.x, center.z).distance_to(WorldMap3D.CAMP_C)
		if cur_piece == "spike" and plv > 0:
			ok = false
			reason = "地刺只能铺在一楼地面"
		elif cur_piece == "campfire" and plv > 0:
			ok = false
			reason = "篝火只能建在一楼地面"
		elif cur_piece == "campfire" and camp_d > WorldMap3D.CAMP_R - 1.0:
			ok = false
			reason = "篝火只能建在家园里（营地圈内）"
		elif pieces.has(key):
			ok = false
			reason = "这格已经铺了木地板" if cur_piece == "floor" else ("这格已经有地刺了" if cur_piece == "spike" else "这格已经有一座篝火了")
		elif Vector2(center.x - player_p.x, center.z - player_p.z).length() > BUILD_REACH:
			ok = false
			reason = "离太远（走近到 7.5m 内再建）"
		elif (cur_piece == "spike" or cur_piece == "campfire") and Vector2(center.x - player_p.x, center.z - player_p.z).length() < 0.85:
			ok = false
			reason = "别放在自己脚下"
		elif plv == 0 and _res_near(center, 0.85):
			ok = false
			reason = "先砍掉/挖掉这里的树或矿再建"
		var cost: Dictionary = BP.STATS[cur_piece]["cost"]
		var st := (0 if _can_afford(cost) else 2) if ok else 1
		return {"ok": ok, "state": st, "reason": reason, "pos": center, "key": key, "yaw": 0.0, "cost": cost, "afford": _can_afford(cost)}
	if cur_piece == "slab":
		# 楼板：铺在当前所在层头顶（slv = 当前层+1），楼上是第 slv+1 层
		var slv := plv + 1
		var c3 := cell_of(world_pt)
		var cc3 := cell_center(c3)
		var center3 := Vector3(cc3.x, float(slv) * FLOOR_H, cc3.z)
		var key3 := _kv("b:%d,%d" % [c3.x, c3.y], slv)
		var ok3 := true
		var r3 := ""
		var cost3: Dictionary = BP.STATS[cur_piece]["cost"]
		if slv >= MAX_FLOORS:
			ok3 = false
			r3 = "已到最高 %d 层（软上限）" % MAX_FLOORS
		elif pieces.has(key3):
			ok3 = false
			r3 = "这格上面已经有楼板了"
		elif slv + 1 > unlocked_floors:
			ok3 = false
			r3 = "第 %d 层还没解锁（当前最多可建 %d 层）" % [slv + 1, unlocked_floors]
		elif Vector2(center3.x - player_p.x, center3.z - player_p.z).length() > BUILD_REACH:
			ok3 = false
			r3 = "离太远（走近到 7.5m 内再建）"
		elif not _has_stair(slv - 1):
			ok3 = false
			r3 = "先造一段从 %d 层上 %d 层的木楼梯（放在 %d 层地面）" % [slv, slv + 1, slv]
		else:
			var sc := _structure_check(c3, slv)
			ok3 = bool(sc["ok"])
			r3 = String(sc["reason"])
		var st3 := (0 if _can_afford(cost3) else 2) if ok3 else 1
		return {"ok": ok3, "state": st3, "reason": r3, "pos": center3, "key": key3, "yaw": float(edge_dir) * PI * 0.5, "cost": cost3, "afford": _can_afford(cost3), "square": true}
	if cur_piece == "stair":
		# 楼梯：放在当前层（plv），从 plv 斜上到 plv+1；需要目标层已解锁
		var c4 := cell_of(world_pt)
		var cc4 := cell_center(c4)
		var pz := Vector3(cc4.x, float(plv) * FLOOR_H, cc4.z)
		var key4 := _kv("t:%d,%d" % [c4.x, c4.y], plv)
		var ok4 := true
		var r4 := ""
		var cost4: Dictionary = BP.STATS[cur_piece]["cost"]
		if plv >= MAX_FLOORS - 1:
			ok4 = false
			r4 = "已到最高 %d 层（软上限）" % MAX_FLOORS
		elif pieces.has(key4):
			ok4 = false
			r4 = "这格已经有楼梯了"
		elif plv + 2 > unlocked_floors:
			ok4 = false
			r4 = "第 %d 层还没解锁（当前最多可建 %d 层）" % [plv + 2, unlocked_floors]
		elif Vector2(pz.x - player_p.x, pz.z - player_p.z).length() > BUILD_REACH:
			ok4 = false
			r4 = "离太远（走近到 7.5m 内再建）"
		elif plv == 0 and _res_near(pz, 0.85):
			ok4 = false
			r4 = "先砍掉/挖掉这里的树或矿再建"
		var st4 := (0 if _can_afford(cost4) else 2) if ok4 else 1
		return {"ok": ok4, "state": st4, "reason": r4, "pos": pz, "key": key4, "yaw": float(edge_dir) * PI * 0.5, "cost": cost4, "afford": _can_afford(cost4), "square": true}
	# 墙/半身墙/矮墙/门/窗：吸附当前层最近格边
	var c2 := cell_of(world_pt)
	var lx := world_pt.x - float(c2.x) * GRID
	var lz := world_pt.z - float(c2.y) * GRID
	var best_i := 0
	var best_d := lz
	if 2.0 - lz < best_d:
		best_d = 2.0 - lz
		best_i = 2
	if lx < best_d:
		best_d = lx
		best_i = 3
	if 2.0 - lx < best_d:
		best_d = 2.0 - lx
		best_i = 1
	var ed := _cell_edge(c2, best_i + edge_dir)
	var etype: String = ed[0]
	var ex: int = ed[1]
	var ez: int = ed[2]
	var seg := edge_segment(etype, ex, ez)
	var a: Vector3 = seg[0]
	var b: Vector3 = seg[1]
	var mid: Vector3 = seg[2]
	var yaw := atan2(-(b.z - a.z), b.x - a.x)
	var key2 := _kv(edge_key(etype, ex, ez), plv)
	var ok2 := true
	var reason2 := ""
	if pieces.has(key2):
		ok2 = false
		reason2 = "这条边已经有墙/门窗了，可切升级或拆除"
	elif seg_dist_2d(player_p, a, b) > BUILD_REACH:
		ok2 = false
		reason2 = "离太远（走近到 7.5m 内再建）"
	elif _actors_on_segment(a, b, 0.52, plv):
		ok2 = false
		reason2 = "有角色挡在墙位上，走开一点再放"
	elif plv == 0 and _res_near_segment(a, b, 0.32):
		ok2 = false
		reason2 = "先砍掉/挖掉墙位上的树或矿"
	var cost2: Dictionary = BP.STATS[cur_piece]["cost"]
	var st2 := (0 if _can_afford(cost2) else 2) if ok2 else 1
	var pos2 := Vector3(mid.x, float(plv) * FLOOR_H, mid.z)
	return {"ok": ok2, "state": st2, "reason": reason2, "pos": pos2, "a": a, "b": b, "key": key2, "yaw": yaw, "cost": cost2, "afford": _can_afford(cost2)}


func find_piece_near(world_pt: Vector3, rad: float, lv: int = -1) -> Node:
	var tl := player_level() if lv < 0 else lv
	var best: Node = null
	var best_d := rad
	for k in pieces.keys():
		var p: Node = pieces[k]
		if p == null or not is_instance_valid(p) or p.destroyed:
			continue
		if int(p.level) != tl:
			continue
		var d := 0.0
		if p.piece_kind in CELL_KINDS:
			d = Vector2(p.global_position.x - world_pt.x, p.global_position.z - world_pt.z).length()
		else:
			d = seg_dist_2d(world_pt, p.seg_a, p.seg_b)
		if d < best_d:
			best_d = d
			best = p
	return best


func _mode_target_sub(p: Node) -> String:
	var hp_label := "耐久" if p.piece_kind == "spike" else "HP"
	if mode == "upgrade":
		if p.max_tier(p.piece_kind) <= 1:
			return "%s · 不支持升阶（可切拆除重建）" % p.tier_name(p.piece_kind, p.tier)
		var mt: int = p.max_tier(p.piece_kind)
		if p.tier >= mt:
			return "%s · 已满级 %s %d/%d" % [p.tier_name(p.piece_kind, p.tier), hp_label, int(p.hp), int(p.max_hp)]
		var uc: Dictionary = p.upgrade_cost(p.piece_kind, p.tier)
		return "升级为「%s」 HP %d · 需 %s" % [p.tier_name(p.piece_kind, p.tier + 1), int(p.tier_hp(p.piece_kind, p.tier + 1)), p.cost_text(uc)]
	if p.piece_kind == "campfire":
		if mode == "upgrade":
			return "篝火不支持升阶（营地升级以后再说）"
		if mode == "repair":
			return "篝火不需要修理"
		if bool(p.campfire_lit):
			return "篝火 · 已点燃（家园无雾） · 拆除返还 %s" % p.cost_text(p.demolish_return("campfire", 1))
		return "篝火 · 未点燃（走近按「点燃篝火」） · 拆除返还 %s" % p.cost_text(p.demolish_return("campfire", 1))
	if p.piece_kind == "floor":
		if mode == "repair":
			return "木地板 · 地基无需修理"
		return "木地板（地基） · 拆除返还 %s" % p.cost_text(p.demolish_return(p.piece_kind, p.tier))
	if p.piece_kind == "slab":
		if mode == "repair":
			return "木楼板（%dF 地面） · 无需修理" % (int(p.level) + 1)
		return "木楼板（%dF 地面） · 拆除返还 %s" % [int(p.level) + 1, p.cost_text(p.demolish_return(p.piece_kind, p.tier))]
	if p.piece_kind == "stair":
		if mode == "repair":
			return "木楼梯（%dF→%dF） · 无需修理" % [int(p.level) + 1, int(p.level) + 2]
		return "木楼梯（%dF→%dF） · 拆除返还 %s" % [int(p.level) + 1, int(p.level) + 2, p.cost_text(p.demolish_return(p.piece_kind, p.tier))]
	if mode == "repair":
		return "%s · %s %d/%d" % [p.tier_name(p.piece_kind, p.tier), hp_label, int(ceil(p.hp)), int(p.max_hp)]
	return "%s · %s %d/%d · 拆除返还 %s" % [p.tier_name(p.piece_kind, p.tier), hp_label, int(ceil(p.hp)), int(p.max_hp), p.cost_text(p.demolish_return(p.piece_kind, p.tier))]


# —————————————————— 开关建造模式 ——————————————————

func open_build() -> void:
	active = true
	if hud != null:
		hud.bag_open = false
		hud.build_open = true
		hud.build_mode = mode
		hud.build_piece = cur_piece
	if player != null:
		player.build_mode = true
		if player.has_method("cancel_gather"):
			player.call("cancel_gather", "打开建造模式")
		# 不让正在进行的采集循环卡住建造（直接调 interrupt_gather 或复位标志）
		player.gathering = false
	_sync_grid_overlay()


func close_build() -> void:
	active = false
	if hud != null:
		hud.build_open = false
		hud.build_target_sub = ""
		hud.flash_button("toggle_build", 0.2)
	if player != null:
		player.build_mode = false
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.visible = false
	if _outline_root != null:
		_outline_root.visible = false
	if _grid_overlay != null:
		_grid_overlay.visible = false


func toggle_build() -> void:
	if active:
		close_build()
	else:
		open_build()


func set_mode(m: String) -> void:
	if not MODE_NAMES.has(m):
		return
	mode = m
	if hud != null:
		hud.build_mode = m
	if active:
		_update_preview_transform()


func select_piece(k: String) -> void:
	if not PIECE_NAMES.has(k):
		return
	cur_piece = k
	if mode != "build":
		mode = "build"
	if hud != null:
		hud.build_piece = cur_piece
		hud.build_mode = mode
	if active:
		_update_preview_transform()


func rotate_piece() -> void:
	edge_dir = (edge_dir + 1) % 4
	_update_preview_transform()


func set_preview_at(world_pt: Vector3) -> void:
	preview_world = Vector3(world_pt.x, 0.0, world_pt.z)
	manual_timer = 30.0


# —————————————————— 执行四种操作（可被 UI / 键盘 / 测试脚本直接调用） ——————————————————

func confirm_current() -> bool:
	_update_preview_transform()
	if mode == "build":
		return do_build(cur_piece, preview_world)
	var p := find_piece_near(preview_world, 1.45)
	if p == null:
		if hud != null:
			hud.show_toast("把光标移到要「%s」的建筑上再确认" % String(MODE_NAMES[mode]))
		return false
	if mode == "upgrade":
		return do_upgrade(p)
	if mode == "repair":
		return do_repair(p)
	return do_demolish(p)


func do_build(kind: String, world_pt: Vector3, ignore_cost: bool = false) -> bool:
	if not PIECE_NAMES.has(kind):
		return false
	var old_piece := cur_piece
	cur_piece = kind
	var info := resolve_preview(world_pt)
	cur_piece = old_piece
	if not bool(info["ok"]):
		if hud != null:
			hud.show_toast("无法建造：" + String(info["reason"]))
		return false
	var cost: Dictionary = BP.STATS[kind]["cost"]
	if not ignore_cost:
		if not _can_afford(cost):
			if hud != null:
				hud.show_toast("材料不足，还缺：" + BP.cost_lack_text(cost, player.inv))
			return false
		_pay(cost)
	var lv := player_level()
	if kind == "slab":
		lv = player_level() + 1
	elif kind == "floor" or kind == "spike" or kind == "campfire":
		lv = 0
	var p: Node = BP.new()
	p.name = "BP_%s" % String(info["key"]).replace(":", "_").replace(",", "_").replace("@", "_L")
	p.level = lv
	add_child(p)
	p.global_position = info["pos"]
	if kind == "floor" or kind == "spike" or kind == "campfire":
		p.rotation.y = 0.0
	elif kind == "slab" or kind == "stair":
		p.rotation.y = float(info["yaw"])
	else:
		p.rotation.y = float(info["yaw"])
	p.setup(kind, 1, info.get("a", Vector3.ZERO), info.get("b", Vector3.ZERO), String(info["key"]), false)
	p.piece_key = String(info["key"])
	p.destroyed_piece.connect(_on_piece_destroyed)
	p.piece_damaged.connect(_on_piece_damaged)
	p.add_to_group("build_pieces")
	pieces[String(info["key"])] = p
	if view_level >= 0:
		p.visible = lv <= view_level
	_stats["built"] = int(_stats["built"]) + 1
	var nm: String = BP.STATS[kind]["name"]
	FX3D.spawn_number(self, info["pos"] + Vector3(0.0, 2.3 if not (kind in CELL_KINDS) else 0.6, 0.0), "建造 " + nm, Color(0.55, 1.0, 0.64), null, 40)
	if hud != null:
		if kind == "campfire":
			hud.show_toast("建造完成：篝火（-%s）— 走近按「点燃篝火」驱散家园迷雾" % BP.cost_text(cost))
		else:
			hud.show_toast("建造完成：%s（-%s）" % [nm, BP.cost_text(cost)])
	if player != null and player.has_method("add_noise"):
		player.add_noise(8.0)   # v0.85 噪音：施工出声
	return true


func do_upgrade(p: Node) -> bool:
	if p == null or not is_instance_valid(p) or p.destroyed:
		return false
	var mt: int = p.max_tier(p.piece_kind)
	if p.tier >= mt:
		if hud != null:
			hud.show_toast("「%s」已是最高级" % BP.tier_name(p.piece_kind, p.tier))
		return false
	if not (p.piece_kind in WALL_CLASS) and p.piece_kind != "door":
		if hud != null:
			hud.show_toast("「%s」暂不支持升阶（可拆旧建新）" % BP.tier_name(p.piece_kind, p.tier))
		return false
	var uc: Dictionary = p.upgrade_cost(p.piece_kind, p.tier)
	if not _can_afford(uc):
		if hud != null:
			hud.show_toast("升级材料不足，还缺：" + BP.cost_lack_text(uc, player.inv))
		return false
	_pay(uc)
	var old_nm: String = BP.tier_name(p.piece_kind, p.tier)
	p.upgrade_to(p.tier + 1)
	var new_nm: String = BP.tier_name(p.piece_kind, p.tier)
	_stats["upgraded"] = int(_stats["upgraded"]) + 1
	FX3D.burst(self, p.global_position + Vector3(0.0, 1.0, 0.0), Color(0.62, 0.95, 1.0), 20, 3.5, 0.06, 0.5, -10.0, Vector3.UP, 70.0)
	FX3D.spawn_number(self, p.global_position + Vector3(0.0, 2.55, 0.0), "升级 " + new_nm, Color(0.58, 0.95, 1.0), null, 46)
	if hud != null:
		hud.show_toast("升级成功：%s → %s（HP %d）" % [old_nm, new_nm, int(p.max_hp)])
	if player != null and player.has_method("add_noise"):
		player.add_noise(4.0)   # v0.85 噪音：施工出声
	return true


func do_repair(p: Node) -> bool:
	if p == null or not is_instance_valid(p) or p.destroyed or p.piece_kind in ["floor", "slab", "stair", "campfire"]:
		if hud != null:
			hud.show_toast("请选择要修理的墙/门/地刺")
		return false
	if p.hp >= p.max_hp - 0.5:
		if hud != null:
			hud.show_toast("「%s」完好无损，无需修理" % BP.tier_name(p.piece_kind, p.tier))
		return false
	var rc: Dictionary = p.repair_cost(p.piece_kind, p.tier)
	if not _can_afford(rc):
		if hud != null:
			hud.show_toast("修理材料不足，还缺：" + BP.cost_lack_text(rc, player.inv))
		return false
	_pay(rc)
	p.repair_full()
	_stats["repaired"] = int(_stats["repaired"]) + 1
	FX3D.burst(self, p.global_position + Vector3(0.0, 1.0, 0.0), Color(0.45, 1.0, 0.58), 16, 3.0, 0.055, 0.45, -8.0, Vector3.UP, 60.0)
	FX3D.spawn_number(self, p.global_position + Vector3(0.0, 2.5 if p.piece_kind != "spike" else 1.0, 0.0), "修理回满", Color(0.52, 1.0, 0.60), null, 44)
	if hud != null:
		hud.show_toast("修理完成：%s HP 已回满（-%s）" % [BP.tier_name(p.piece_kind, p.tier), BP.cost_text(rc)])
	if player != null and player.has_method("add_noise"):
		player.add_noise(6.0)   # v0.85 噪音：施工出声
	return true


func do_demolish(p: Node) -> bool:
	if p == null or not is_instance_valid(p) or p.destroyed:
		return false
	var refund: Dictionary = p.demolish_return(p.piece_kind, p.tier)
	var nm: String = BP.tier_name(p.piece_kind, p.tier)
	_refund(refund)
	_remove_piece_node(p)
	_stats["demolished"] = int(_stats["demolished"]) + 1
	if hud != null:
		hud.show_toast("拆除 %s，返还 %s" % [nm, BP.cost_text(refund)])
	return true


# ———————————————— v0.84 存档读档：家园建筑快照（构件类型 / 楼层 / 阶 / 耐久 / 位置 / 门开关） ————————————————
func get_save_data() -> Array:
	var out: Array = []
	for k in pieces.keys():
		var p = pieces[k]
		if p == null or not is_instance_valid(p) or bool(p.get("destroyed")):
			continue
		out.append({
			"kind": String(p.piece_kind),
			"key": String(p.piece_key),
			"level": int(p.level),
			"tier": int(p.tier),
			"hp": float(p.hp),
			"pos": [p.global_position.x, p.global_position.y, p.global_position.z],
			"rot_y": float(p.rotation.y),
			"a": [p.seg_a.x, p.seg_a.z],
			"b": [p.seg_b.x, p.seg_b.z],
			"open": bool(p.is_open),
			"lit": bool(p.get("campfire_lit")),
		})
	return out


func apply_save_data(arr: Array) -> int:
	for k in pieces.keys():
		var oldp = pieces[k]
		if oldp != null and is_instance_valid(oldp):
			oldp.queue_free()
	pieces.clear()
	for g in get_tree().get_nodes_in_group("build_pieces"):
		if g != null and is_instance_valid(g) and not bool(g.get("is_ghost")):
			g.queue_free()
	var n := 0
	for e in arr:
		if not (e is Dictionary):
			continue
		var kind := String(e.get("kind", ""))
		if not PIECE_NAMES.has(kind):
			continue
		var key := String(e.get("key", ""))
		var p: Node = BP.new()
		p.name = "BP_%s" % key.replace(":", "_").replace(",", "_").replace("@", "_L")
		p.level = int(e.get("level", 0))
		add_child(p)
		var pos: Array = e.get("pos", [0.0, 0.0, 0.0])
		p.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		p.rotation.y = float(e.get("rot_y", 0.0))
		var a: Array = e.get("a", [0.0, 0.0])
		var b: Array = e.get("b", [0.0, 0.0])
		p.setup(kind, int(e.get("tier", 1)), Vector3(float(a[0]), 0.0, float(a[1])), Vector3(float(b[0]), 0.0, float(b[1])), key, false)
		p.piece_key = key
		p.destroyed_piece.connect(_on_piece_destroyed)
		p.piece_damaged.connect(_on_piece_damaged)
		p.add_to_group("build_pieces")
		pieces[key] = p
		p.hp = clampf(float(e.get("hp", p.max_hp)), 1.0, p.max_hp)
		if bool(e.get("open", false)) and kind == "door":
			p.set_open(true)
		if kind == "campfire":
			p.set_campfire_lit(bool(e.get("lit", false)))
		if view_level >= 0:
			p.visible = int(p.level) <= view_level
		n += 1
	return n


func lit_campfires() -> Array:
	var out: Array = []
	for k in pieces.keys():
		var p = pieces[k]
		if p != null and is_instance_valid(p) and not bool(p.get("destroyed")) and p.piece_kind == "campfire" and bool(p.get("campfire_lit")):
			out.append(p)
	return out


func nearest_unlit_campfire(pos: Vector3, max_d: float = 2.9) -> Node:
	var best: Node = null
	var best_d := max_d
	for k in pieces.keys():
		var p = pieces[k]
		if p == null or is_instance_valid(p) == false or bool(p.get("destroyed")) or p.piece_kind != "campfire" or bool(p.get("campfire_lit")):
			continue
		var d := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = p
	return best


func _remove_piece_node(p: Node) -> void:
	pieces.erase(p.piece_key)
	for k in pieces.keys():
		if pieces[k] == p:
			pieces.erase(k)
	if p._body != null and is_instance_valid(p._body):
		p._body.collision_layer = 0
		for ch in p._body.get_children():
			if ch is CollisionShape3D:
				(ch as CollisionShape3D).set_deferred("disabled", true)
	FX3D.burst(self, p.global_position + Vector3(0.0, 0.5, 0.0), Color(0.55, 0.40, 0.23), 16, 3.5, 0.06, 0.45, -12.0, Vector3.UP, 70.0)
	if p.get_parent() != null:
		p.get_parent().remove_child(p)
	p.queue_free()


func _on_piece_damaged(_p: Node, _amount: float) -> void:
	_stats["wall_dmg_events"] = int(_stats["wall_dmg_events"]) + 1
	if player != null and _p != null and is_instance_valid(_p):
		if _p.global_position.distance_to(player.global_position) < 10.0 and main_ref != null:
			main_ref._shake = maxf(main_ref._shake, 0.16)


func _on_piece_destroyed(p: Node) -> void:
	pieces.erase(p.piece_key)
	for k in pieces.keys():
		if pieces[k] == p:
			pieces.erase(k)
	_stats["z_destroyed"] = int(_stats.get("z_destroyed", 0)) + 1
	if hud != null:
		hud.show_toast("警告：你的「%s」被丧尸拆毁了！" % BP.tier_name(p.piece_kind, p.tier))


# —————————————————— 门开关 ——————————————————

func nearest_door(pos: Vector3, max_d: float = 2.7) -> Node:
	var best: Node = null
	var best_d := max_d
	for k in pieces.keys():
		var p: Node = pieces[k]
		if p == null or not is_instance_valid(p) or p.destroyed or p.piece_kind != "door":
			continue
		if absf(p.global_position.y - pos.y) > 1.5:
			continue
		var d := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = p
	return best


func toggle_door_near(pos: Vector3) -> bool:
	var d: Node = nearest_door(pos, 2.9)
	if d == null:
		return false
	d.toggle_open()
	if hud != null:
		hud.show_toast("门已打开，可通行" if d.is_open else "门已关上，挡住去路")
	return true


# —————————————————— 给丧尸的挡路墙查询 ——————————————————

func find_blocking_wall(zpos: Vector3, to_player_dir: Vector3, radius: float) -> Node:
	var best: Node = null
	var best_d := radius
	for k in pieces.keys():
		var p: Node = pieces[k]
		if p == null or not is_instance_valid(p) or p.destroyed:
			continue
		if int(p.level) != 0:
			continue
		if p.piece_kind != "wall" and p.piece_kind != "door" and p.piece_kind != "window":
			continue
		if p.piece_kind == "door" and p.is_open:
			continue
		var cp: Vector3 = p.get_closest_point(zpos)
		var v := Vector3(cp.x - zpos.x, 0.0, cp.z - zpos.z)
		var d := v.length()
		if d > best_d:
			continue
		if d > 0.04 and v.normalized().dot(to_player_dir) < 0.12:
			continue
		best_d = d
		best = p
	return best


# —————————————————— 每帧更新（幽灵 / HUD 信息 / 地刺） ——————————————————

func _process(delta: float) -> void:
	manual_timer = maxf(0.0, manual_timer - delta)
	if player != null:
		set_view_level(player_level())
	if hud != null:
		hud.set("build_unlocked_floors", unlocked_floors)
		hud.set("build_cur_level", player_level() + 1)
	if active and player != null:
		# 鼠标悬停驱动幽灵（非演示接管时）
		if not demo_control_build and hud != null and cam != null and manual_timer <= 0.0:
			preview_world = player.global_position + player.facing.normalized() * 2.4
			preview_world.y = 0.0
			if hud.mouse_has_pos:
				var wp := screen_to_ground(hud.mouse_canvas_pos)
				if wp != Vector3.INF:
					preview_world = wp
		_update_preview_transform()
		_sync_grid_overlay()
	# 开关门头顶提示（非建造模式也显示，方便交战时开关门）
	if hud != null and player != null:
		var nd: Node = nearest_door(player.global_position, 2.8)
		if nd != null and player.hp > 0.0:
			hud.door_prompt = "关门" if nd.is_open else "开门"
		else:
			hud.door_prompt = ""


func screen_to_ground(screen_pos: Vector2, plane_y: float = 1e9) -> Vector3:
	if cam == null:
		return Vector3.INF
	if plane_y > 1e8:
		plane_y = cursor_plane_y() if active else 0.0
	# hud 逻辑画布为 1280×720，实际视口可能不同尺寸，先按画布比例换算到视口坐标
	var vp_size := cam.get_viewport().get_visible_rect().size
	var px := screen_pos.x * (vp_size.x / 1280.0)
	var py := screen_pos.y * (vp_size.y / 720.0)
	var orig := cam.project_ray_origin(Vector2(px, py))
	var dir := cam.project_ray_normal(Vector2(px, py))
	if absf(dir.y) < 0.0001:
		return Vector3.INF
	var t := (plane_y - orig.y) / dir.y
	if t < 0.0:
		return Vector3.INF
	return orig + dir * t


func _update_preview_transform() -> void:
	if _ghost != null and not is_instance_valid(_ghost):
		_ghost = null
	if mode == "build":
		var info := resolve_preview(preview_world)
		target_key = String(info.get("key", ""))
		target_hint = String(info.get("reason", ""))
		if hud != null:
			hud.build_target_sub = ""
			hud.build_cost_hint = BP.cost_text(info.get("cost", {})) + ("（材料不足）" if not bool(info.get("afford", true)) and info.get("cost", {}).size() > 0 else "")
		var is_cell := cur_piece in CELL_KINDS
		if _ghost == null or _ghost_kind != cur_piece:
			_make_ghost(cur_piece, 1)
		_ghost.visible = active
		_ghost.global_position = info["pos"]
		if cur_piece == "floor" or cur_piece == "spike" or cur_piece == "campfire":
			_ghost.rotation.y = 0.0
		else:
			_ghost.rotation.y = float(info.get("yaw", 0.0))
		if _ghost != null and is_instance_valid(_ghost):
			_ghost.set_ghost_state(int(info["state"]))
		_outline_root.visible = active
		_layout_outline(info["pos"], float(info.get("yaw", 0.0)) if is_cell else 0.0, is_cell, Color(0.35, 1.0, 0.45) if bool(info["ok"]) else Color(1.0, 0.28, 0.22))
	else:
		if _ghost != null and is_instance_valid(_ghost):
			_ghost.visible = false
		var tp: Node = find_piece_near(preview_world, 1.45)
		if tp != null:
			target_key = tp.piece_key
			target_hint = _mode_target_sub(tp)
			_outline_root.visible = active
			_layout_outline(tp.global_position, 0.0 if tp.piece_kind == "floor" or tp.piece_kind == "spike" else tp.rotation.y, tp.piece_kind in CELL_KINDS, Color(0.35, 0.92, 1.0) if mode != "demolish" else Color(1.0, 0.35, 0.25))
		else:
			target_key = ""
			target_hint = "把光标移到要「%s」的建筑上" % String(MODE_NAMES[mode])
			_outline_root.visible = active
			_layout_outline(preview_world, 0.0, false, Color(0.7, 0.75, 0.8, 0.5))
		if hud != null:
			hud.build_target_sub = target_hint
			hud.build_cost_hint = ""


func _make_ghost(kind: String, t: int) -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.get_parent().remove_child(_ghost)
		_ghost.queue_free()
	_ghost = BP.new()
	_ghost.name = "BuildGhost"
	add_child(_ghost)
	_ghost.global_position = Vector3.ZERO
	var a := Vector3(-1, 0, 0)
	var b := Vector3(1, 0, 0)
	_ghost.setup(kind, t, a, b, "ghost", true)
	_ghost_kind = kind
	_ghost_tier = t
	_ghost_state = -1


func _build_overlays() -> void:
	_grid_overlay = MeshInstance3D.new()
	_grid_overlay.name = "GridOverlay"
	var im := ImmediateMesh.new()
	_grid_overlay.mesh = im
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.72, 0.94, 1.0, 0.27)
	_grid_overlay.material_override = gm
	_grid_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid_overlay.visible = false
	add_child(_grid_overlay)

	_outline_root = Node3D.new()
	_outline_root.name = "TargetOutline"
	_outline_root.visible = false
	add_child(_outline_root)
	for i in 4:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.06, 0.05, 0.075)
		mi.mesh = bm
		mi.material_override = _solid_outline_mat(Color(0.4, 1.0, 0.5))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_outline_root.add_child(mi)
		_outline_bars.append(mi)


func _solid_outline_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _layout_outline(pos: Vector3, yaw: float, square: bool, col: Color) -> void:
	_outline_root.global_position = Vector3(pos.x, pos.y + 0.075, pos.z)
	_outline_root.rotation.y = yaw
	_outline_root.visible = active
	if absf(col.a - _outline_col.a) > 0.01 or col.r != _outline_col.r or col.g != _outline_col.g:
		_outline_col = col
		var m := _solid_outline_mat(col)
		for b in _outline_bars:
			(b as MeshInstance3D).material_override = m
	if square:
		# 2m×2m 方格外框
		var half := 1.03
		for bi in 4:
			var bn := _outline_bars[bi] as Node3D
			bn.visible = true
			bn.scale = Vector3(1.0, 1.0, 1.0)
		(_outline_bars[0] as Node3D).position = Vector3(0.0, 0.0, -half)
		(_outline_bars[0] as Node3D).rotation = Vector3.ZERO
		(_outline_bars[1] as Node3D).position = Vector3(0.0, 0.0, half)
		(_outline_bars[1] as Node3D).rotation = Vector3.ZERO
		(_outline_bars[2] as Node3D).position = Vector3(-half, 0.0, 0.0)
		(_outline_bars[2] as Node3D).rotation = Vector3(0.0, PI * 0.5, 0.0)
		(_outline_bars[3] as Node3D).position = Vector3(half, 0.0, 0.0)
		(_outline_bars[3] as Node3D).rotation = Vector3(0.0, PI * 0.5, 0.0)
	else:
		# 墙段条带外框（沿墙方向两条平行线）
		(_outline_bars[0] as Node3D).position = Vector3(0.0, 0.0, -0.18)
		(_outline_bars[0] as Node3D).rotation = Vector3.ZERO
		(_outline_bars[0] as Node3D).visible = true
		(_outline_bars[1] as Node3D).position = Vector3(0.0, 0.0, 0.18)
		(_outline_bars[1] as Node3D).rotation = Vector3.ZERO
		(_outline_bars[1] as Node3D).visible = true
		(_outline_bars[2] as Node3D).visible = false
		(_outline_bars[3] as Node3D).visible = false


func _sync_grid_overlay() -> void:
	if _grid_overlay == null or not active or player == null:
		if _grid_overlay != null:
			_grid_overlay.visible = false
		return
	_grid_overlay.visible = true
	var cc := Vector2i(floori(player.global_position.x / GRID), floori(player.global_position.z / GRID))
	var plv := player_level()
	if cc == _grid_center and plv == _grid_level:
		return
	_grid_center = cc
	_grid_level = plv
	var gy := float(plv) * FLOOR_H + 0.058
	var im := _grid_overlay.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var ox := float(cc.x) * GRID
	var oz := float(cc.y) * GRID
	for i in range(-5, 6):
		var gx := ox + float(i) * GRID
		var gz := oz + float(i) * GRID
		im.surface_add_vertex(Vector3(gx, gy, oz - 10.0))
		im.surface_add_vertex(Vector3(gx, gy, oz + 10.0))
		im.surface_add_vertex(Vector3(ox - 10.0, gy, gz))
		im.surface_add_vertex(Vector3(ox + 10.0, gy, gz))
	im.surface_end()


func _physics_process(delta: float) -> void:
	# 地刺陷阱：踩中的丧尸减速 45% 并每 1.2s 受 18 伤，每次触发扣陷阱 2 点耐久（只扎丧尸不伤主角）
	for k in _spike_cd.keys():
		_spike_cd[k] = float(_spike_cd[k]) - delta
	if pieces.is_empty():
		return
	var zombies := get_tree().get_nodes_in_group("zombies")
	if zombies.is_empty():
		return
	for k in pieces.keys():
		var p: Node = pieces[k]
		if p == null or not is_instance_valid(p) or p.destroyed or p.piece_kind != "spike" or int(p.level) != 0:
			continue
		for z in zombies:
			if z == null or not is_instance_valid(z) or z.dead:
				continue
			var dx: float = z.global_position.x - p.global_position.x
			var dz: float = z.global_position.z - p.global_position.z
			if absf(dx) > SPIKE_RANGE or absf(dz) > SPIKE_RANGE:
				continue
			z.spike_slow_t = 0.65
			var cdk := "%d:%s" % [z.get_instance_id(), String(k)]
			if not _spike_cd.has(cdk) or float(_spike_cd[cdk]) <= 0.0:
				_spike_cd[cdk] = SPIKE_PERIOD
				p.take_silent_wear(2.0)
				if is_instance_valid(p) and not p.destroyed:
					FX3D.burst(get_parent(), p.global_position + Vector3(0.0, 0.35, 0.0), Color(0.65, 0.16, 0.12), 6, 2.6, 0.04, 0.32, -12.0, Vector3.UP, 55.0)
				z.take_damage(SPIKE_DMG, Vector3.ZERO, null, {"weapon": "spike"})
				_stats["spike_hits"] = int(_stats["spike_hits"]) + 1
