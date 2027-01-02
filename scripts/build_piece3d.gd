class_name BuildPiece3D
extends Node3D

# 《废土孤影》建造单件（LDoE × 明日之后 口径）
# kind: floor(木地板) / wall(木墙→石墙→铁墙) / halfwall(半身墙) / lowwall(矮墙) / door(木门墙→加固铁门) / window(窗墙) / stair(木楼梯) / slab(木楼板) / spike(地刺陷阱)
# v0.81 楼层：piece 有 level（0=1F），节点 y = level * 2.4；碰撞层 = 1<<level（玩家按所在层换 mask，丧尸只撞 1 层）
# 碰撞层：墙/门/窗 = StaticBody3D layer 1（玩家 layer 2 mask 1 与丧尸 layer 4 mask 1 都会被挡住）；
# 木地板、地刺不加挡路碰撞体（角色 y=0 贴地移动直接踩上去，地刺靠脚本区域判定只扎丧尸不伤自己人）。

signal destroyed_piece(piece: Node)
signal piece_damaged(piece: Node, amount: float)

const FX3D = preload("res://scripts/fx3d.gd")
const CampfireScript = preload("res://scripts/campfire3d.gd")

const WALL_H := 2.2
const HALF_H := 1.1
const LOW_H := 0.55
const FLOOR_H := 2.40

static var _mat_cache: Dictionary = {}
static var _ghost_mats: Array = []

const STATS := {
	"floor": {
		"name": "木地板",
		"hp": 99999.0,
		"cost": {"wood": 6},
	},
	"wall": {
		"name": "木墙",
		"hp": 300.0,
		"cost": {"wood": 8},
		"tiers": [
			{"name": "木墙", "hp": 300.0, "up_cost": {"stone": 10, "wood": 2}},
			{"name": "石墙", "hp": 800.0, "up_cost": {"stone": 8, "parts": 4}},
			{"name": "铁墙", "hp": 1800.0, "up_cost": {}},
		],
	},
	"door": {
		"name": "木门墙",
		"hp": 260.0,
		"cost": {"wood": 8, "parts": 1},
		"tiers": [
			{"name": "木门墙", "hp": 260.0, "up_cost": {"wood": 4, "parts": 3}},
			{"name": "加固铁门", "hp": 700.0, "up_cost": {}},
		],
	},
	"halfwall": {
		"name": "半身墙",
		"hp": 150.0,
		"cost": {"wood": 5},
		"tiers": [
			{"name": "木半身墙", "hp": 150.0, "up_cost": {"stone": 10, "wood": 2}},
			{"name": "石半身墙", "hp": 420.0, "up_cost": {"stone": 8, "parts": 4}},
			{"name": "铁半身墙", "hp": 900.0, "up_cost": {}},
		],
	},
	"lowwall": {
		"name": "矮墙",
		"hp": 80.0,
		"cost": {"wood": 3},
		"tiers": [
			{"name": "木矮墙", "hp": 80.0, "up_cost": {"stone": 6, "wood": 1}},
			{"name": "石矮墙", "hp": 230.0, "up_cost": {"stone": 6, "parts": 3}},
			{"name": "铁矮墙", "hp": 520.0, "up_cost": {}},
		],
	},
	"window": {
		"name": "窗墙",
		"hp": 280.0,
		"cost": {"wood": 7, "cloth": 1},
	},
	"stair": {
		"name": "木楼梯",
		"hp": 99999.0,
		"cost": {"wood": 10},
	},
	"slab": {
		"name": "木楼板",
		"hp": 99999.0,
		"cost": {"wood": 8},
	},
	"spike": {
		"name": "地刺陷阱",
		"hp": 120.0,
		"cost": {"wood": 6, "stone": 2},
	},
	"campfire": {
		"name": "篝火",
		"hp": 99999.0,
		"cost": {"wood": 5},
	},
}

const WALL_CLASS := ["wall", "halfwall", "lowwall"]
const RES_NAMES := {"wood": "木材", "stone": "石头", "cloth": "布料", "parts": "零件", "bandage": "绷带", "food": "罐头", "crystal": "稀有矿"}
const RES_SHORT := {"wood": "木", "stone": "石", "cloth": "布", "parts": "件", "crystal": "晶"}

var piece_kind := "wall"
var campfire: Node3D = null
var campfire_lit := false
var level := 0
var tier := 1
var hp := 300.0
var max_hp := 300.0
var piece_key := ""
var seg_a := Vector3.ZERO
var seg_b := Vector3.ZERO
var is_open := false
var destroyed := false
var is_ghost := false
var ghost_state := 0        # 0 可建绿 / 1 不可建红 / 2 位置可建但缺材料橙
var door_col: CollisionShape3D = null

var _body: StaticBody3D = null
var _vis: Node3D = null
var _door_pivot: Node3D = null
var _door_angle := 0.0
var _door_target := 0.0
var _jolt := 0.0
var _hp_root: Node3D = null
var _hp_fill: MeshInstance3D = null
var _ghost_mi_list: Array = []


static func tier_info(k: String, t: int) -> Dictionary:
	var s: Dictionary = STATS[k]
	if s.has("tiers"):
		var arr: Array = s["tiers"]
		return arr[clampi(t - 1, 0, arr.size() - 1)]
	return s


static func tier_name(k: String, t: int) -> String:
	return String(tier_info(k, t)["name"])


static func tier_hp(k: String, t: int) -> float:
	return float(tier_info(k, t)["hp"])


static func upgrade_cost(k: String, t: int) -> Dictionary:
	if k in WALL_CLASS or k == "door":
		return (tier_info(k, t)["up_cost"] as Dictionary).duplicate()
	return {}


static func max_tier(k: String) -> int:
	if k in WALL_CLASS:
		return 3
	if k == "door":
		return 2
	return 1


static func height_of(k: String) -> float:
	if k == "halfwall":
		return HALF_H
	if k == "lowwall":
		return LOW_H
	if k == "wall" or k == "door" or k == "window":
		return WALL_H
	return 0.0


static func repair_cost(k: String, t: int) -> Dictionary:
	if k == "spike" or t == 1:
		return {"wood": 2}
	if t == 2:
		return {"stone": 2}
	return {"parts": 1}


static func demolish_return(k: String, t: int) -> Dictionary:
	# 拆除返还基础投入的 50%（向上取整按 50% 向下取整，固定写清）
	var base: Dictionary = STATS[k]["cost"]
	var out := {}
	for ck in base.keys():
		out[ck] = int(floor(float(base[ck]) * 0.5))
	if k in WALL_CLASS and t >= 2:
		out["stone"] = 5 if t == 2 else 9
	return out


static func cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for ck in ["wood", "stone", "cloth", "parts"]:
		if cost.has(ck) and int(cost[ck]) > 0:
			parts.append("%s×%d" % [String(RES_SHORT[ck]), int(cost[ck])])
	return " ".join(parts) if parts.size() > 0 else "满级"


static func cost_lack_text(cost: Dictionary, inv: Dictionary) -> String:
	var parts: Array = []
	for ck in cost.keys():
		var lack := int(cost[ck]) - int(inv.get(ck, 0))
		if lack > 0:
			parts.append("%s×%d" % [String(RES_NAMES.get(ck, ck)), lack])
	return "、".join(parts)


static func _mat(col: Color, rough: float = 0.92, metal: float = 0.0) -> StandardMaterial3D:
	var key := "%.3f,%.3f,%.3f,%.3f,%.2f,%.2f" % [col.r, col.g, col.b, col.a, rough, metal]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if col.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if col.a < 0.6 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_mat_cache[key] = m
	return m


func setup(k: String, t: int, a: Vector3, b: Vector3, key: String, ghost: bool = false) -> void:
	piece_kind = k
	tier = t
	piece_key = key
	is_ghost = ghost
	seg_a = Vector3(a.x, 0.0, a.z)
	seg_b = Vector3(b.x, 0.0, b.z)
	var info := tier_info(k, t)
	max_hp = float(info["hp"])
	hp = max_hp
	_build_all()


func _build_all() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_body = null
	campfire = null
	door_col = null
	_door_pivot = null
	_hp_root = null
	_hp_fill = null
	_vis = Node3D.new()
	_vis.name = "Visuals"
	add_child(_vis)
	if piece_kind in ["wall", "halfwall", "lowwall", "door", "window"]:
		_body = StaticBody3D.new()
		_body.name = "Body"
		_body.collision_layer = 1 << clampi(level, 0, 5)
		_body.collision_mask = 0
		add_child(_body)
	match piece_kind:
		"floor":
			_build_floor()
		"wall":
			_build_wall()
		"door":
			_build_door()
		"halfwall":
			_build_low(Vector2(1.10, 0.0), "half")
		"lowwall":
			_build_low(Vector2(0.55, 0.0), "low")
		"window":
			_build_window()
		"stair":
			_build_stair()
		"slab":
			_build_slab()
		"spike":
			_build_spike()
		"campfire":
			_build_campfire()
	if is_ghost:
		_ghost_mi_list.clear()
		for mi in _vis.find_children("*", "MeshInstance3D", true, false):
			_ghost_mi_list.append(mi)
		_apply_ghost_mat(ghost_state)
	else:
		_build_hp_bar()
	_update_hp_bar()


func _build_campfire() -> void:
	campfire = CampfireScript.new()
	campfire.name = "Campfire"
	_vis.add_child(campfire)
	campfire.set_lit(false if is_ghost else campfire_lit)


func set_campfire_lit(on: bool) -> void:
	campfire_lit = on
	if campfire != null and is_instance_valid(campfire):
		campfire.set_lit(on)


func _box(parent: Node3D, size: Vector3, col: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, rough: float = 0.92, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = _mat(col, rough, metal)
	parent.add_child(mi)
	return mi


func _cone(parent: Node3D, r_bot: float, r_top: float, h: float, col: Color, pos: Vector3, tilt_axis: Vector3, tilt: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = 7
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	if tilt_axis.length() > 0.001 and absf(tilt) > 0.001:
		mi.transform = Transform3D(Basis(tilt_axis.normalized(), tilt), pos)
	mi.material_override = _mat(col)
	parent.add_child(mi)
	return mi


func _col_box(size: Vector3, local_pos: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = local_pos
	_body.add_child(cs)
	return cs


func _build_floor() -> void:
	var base_cols := [Color(0.50, 0.37, 0.22), Color(0.54, 0.40, 0.24), Color(0.47, 0.34, 0.20), Color(0.55, 0.41, 0.25), Color(0.51, 0.38, 0.23)]
	for i in 5:
		_box(_vis, Vector3(1.96, 0.045, 0.375), base_cols[i], Vector3(0.0, 0.0225, -0.80 + float(i) * 0.40))
		# 木板端头钉痕暗点
		_box(_vis, Vector3(0.035, 0.012, 0.035), Color(0.25, 0.19, 0.12), Vector3(-0.88, 0.046, -0.80 + float(i) * 0.40))
		_box(_vis, Vector3(0.035, 0.012, 0.035), Color(0.25, 0.19, 0.12), Vector3(0.88, 0.046, -0.80 + float(i) * 0.40))
	_box(_vis, Vector3(1.99, 0.048, 0.065), Color(0.35, 0.25, 0.15), Vector3(0.0, 0.024, -0.967))
	_box(_vis, Vector3(1.99, 0.048, 0.065), Color(0.35, 0.25, 0.15), Vector3(0.0, 0.024, 0.967))


func _build_wall() -> void:
	if tier == 1:
		# 原木拼板木墙：5 道木板 + 两端立柱 + 正面横档与斜撑（LDoE 木墙特征）
		var cols := [Color(0.50, 0.35, 0.20), Color(0.55, 0.39, 0.23), Color(0.46, 0.32, 0.19), Color(0.53, 0.37, 0.21), Color(0.48, 0.34, 0.20)]
		for i in 5:
			var y := 0.24 + float(i) * 0.44
			_box(_vis, Vector3(2.0, 0.40, 0.13), cols[i], Vector3(0.0, y, 0.0))
			# 木纹深浅细条，俯视角能看见板材拼缝
			_box(_vis, Vector3(1.94, 0.025, 0.012), Color(0.38, 0.26, 0.15), Vector3(0.0, y + 0.11, 0.068))
		for sx in [-0.92, 0.92]:
			_box(_vis, Vector3(0.16, 2.24, 0.22), Color(0.36, 0.25, 0.14), Vector3(sx, 1.12, 0.0))
		_box(_vis, Vector3(2.06, 0.10, 0.22), Color(0.38, 0.27, 0.16), Vector3(0.0, 2.22, 0.0))
		_box(_vis, Vector3(1.96, 0.11, 0.06), Color(0.38, 0.27, 0.16), Vector3(0.0, 1.12, 0.095))
		_box(_vis, Vector3(2.18, 0.10, 0.055), Color(0.39, 0.28, 0.16), Vector3(0.0, 1.12, 0.125), Vector3(0.0, 0.0, 0.68))
		_col_box(Vector3(2.0, 2.2, 0.22), Vector3(0.0, 1.1, 0.0))
	elif tier == 2:
		# 石墙：错缝灰砖 + 砂浆缝 + 压顶石
		_box(_vis, Vector3(1.98, 2.18, 0.24), Color(0.27, 0.28, 0.28), Vector3(0.0, 1.09, 0.0))
		for r in 5:
			var y := 0.22 + float(r) * 0.435
			for c in 6:
				var x0 := -1.0 + float(c) * 0.40 + (0.20 if r % 2 == 1 else 0.0)
				var xa := maxf(x0, -1.0)
				var xb := minf(x0 + 0.38, 1.0)
				if xb - xa < 0.05:
					continue
				var t := sin(float(r) * 7.1 + float(c) * 13.3) * 0.5 + 0.5
				var col := Color(0.49, 0.50, 0.48).lerp(Color(0.62, 0.62, 0.59), t)
				_box(_vis, Vector3(xb - xa, 0.395, 0.30), col, Vector3((xa + xb) * 0.5, y, 0.0))
		for c in 5:
			_box(_vis, Vector3(0.385, 0.11, 0.34), Color(0.56, 0.57, 0.55), Vector3(-0.80 + float(c) * 0.40, 2.22, 0.0))
		_col_box(Vector3(2.0, 2.2, 0.28), Vector3(0.0, 1.1, 0.0))
	else:
		# 铁墙：竖肋钢板 + 三道工字钢横梁 + 铆钉 + 锈迹 + 警示黄条
		_box(_vis, Vector3(2.0, 2.2, 0.12), Color(0.29, 0.32, 0.36), Vector3(0.0, 1.1, 0.0), Vector3.ZERO, 0.55, 0.35)
		for i in 8:
			_box(_vis, Vector3(0.05, 2.16, 0.17), Color(0.39, 0.43, 0.47), Vector3(-0.875 + float(i) * 0.25, 1.1, 0.0), Vector3.ZERO, 0.52, 0.35)
		for by in [0.14, 1.12, 2.12]:
			_box(_vis, Vector3(2.04, 0.12, 0.24), Color(0.23, 0.26, 0.30), Vector3(0.0, by, 0.0), Vector3.ZERO, 0.5, 0.4)
			for k in 8:
				_box(_vis, Vector3(0.035, 0.035, 0.03), Color(0.55, 0.58, 0.62), Vector3(-0.875 + float(k) * 0.25, by, 0.13), Vector3.ZERO, 0.4, 0.5)
		_box(_vis, Vector3(0.72, 0.12, 0.19), Color(0.85, 0.68, 0.16), Vector3(0.42, 1.88, 0.0))
		_box(_vis, Vector3(0.06, 0.12, 0.20), Color(0.16, 0.17, 0.18), Vector3(0.20, 1.88, 0.0), Vector3(0.0, 0.0, 0.4))
		_box(_vis, Vector3(0.06, 0.12, 0.20), Color(0.16, 0.17, 0.18), Vector3(0.52, 1.88, 0.0), Vector3(0.0, 0.0, 0.4))
		_box(_vis, Vector3(0.30, 0.22, 0.02), Color(0.49, 0.25, 0.13), Vector3(-0.52, 0.62, 0.085), Vector3(0.0, 0.0, 0.25))
		_box(_vis, Vector3(0.22, 0.16, 0.02), Color(0.45, 0.22, 0.12), Vector3(0.62, 1.48, 0.085), Vector3(0.0, 0.0, -0.3))
		_col_box(Vector3(2.0, 2.2, 0.24), Vector3(0.0, 1.1, 0.0))


func _build_door() -> void:
	var frame_col := Color(0.36, 0.25, 0.15) if tier == 1 else Color(0.26, 0.29, 0.32)
	# 左右门垛（门洞净宽 1.40m，玩家与冲撞者都能顺畅穿过）
	for sx in [-0.85, 0.85]:
		_box(_vis, Vector3(0.30, 2.22, 0.24), frame_col, Vector3(sx, 1.11, 0.0))
		_col_box(Vector3(0.30, 2.2, 0.24), Vector3(sx, 1.1, 0.0))
	# 门楣只做视觉不设碰撞（高 1.95m 起，远高于角色胶囊高度）
	_box(_vis, Vector3(1.42, 0.28, 0.24), frame_col, Vector3(0.0, 2.08, 0.0))
	_box(_vis, Vector3(2.04, 0.09, 0.26), frame_col.darkened(0.12), Vector3(0.0, 2.25, 0.0))
	_door_pivot = Node3D.new()
	_door_pivot.name = "DoorPivot"
	_door_pivot.position = Vector3(-0.70, 0.0, 0.0)
	_vis.add_child(_door_pivot)
	_door_angle = _door_target
	_door_pivot.rotation.y = _door_angle if not is_open else -PI * 0.53
	if is_open:
		_door_angle = -PI * 0.53
		_door_target = _door_angle
	_door_pivot.rotation.y = _door_angle
	if tier == 1:
		for i in 5:
			_box(_door_pivot, Vector3(0.262, 1.92, 0.08), Color(0.53, 0.37, 0.21) if i % 2 == 0 else Color(0.49, 0.34, 0.19), Vector3(0.14 + float(i) * 0.276, 0.96, 0.0))
		_box(_door_pivot, Vector3(1.34, 0.11, 0.05), Color(0.35, 0.24, 0.13), Vector3(0.70, 0.32, 0.06))
		_box(_door_pivot, Vector3(1.34, 0.11, 0.05), Color(0.35, 0.24, 0.13), Vector3(0.70, 1.62, 0.06))
		_box(_door_pivot, Vector3(1.52, 0.10, 0.05), Color(0.36, 0.25, 0.14), Vector3(0.70, 0.97, 0.06), Vector3(0.0, 0.0, 0.82))
		_box(_door_pivot, Vector3(0.05, 0.12, 0.17), Color(0.14, 0.14, 0.15), Vector3(1.23, 0.98, 0.0))
	else:
		_box(_door_pivot, Vector3(1.38, 1.92, 0.09), Color(0.33, 0.36, 0.40), Vector3(0.69, 0.96, 0.0), Vector3.ZERO, 0.52, 0.35)
		_box(_door_pivot, Vector3(1.30, 0.11, 0.13), Color(0.23, 0.26, 0.29), Vector3(0.69, 0.40, 0.0), Vector3.ZERO, 0.5, 0.4)
		_box(_door_pivot, Vector3(1.30, 0.11, 0.13), Color(0.23, 0.26, 0.29), Vector3(0.69, 1.52, 0.0), Vector3.ZERO, 0.5, 0.4)
		_box(_door_pivot, Vector3(0.68, 0.10, 0.12), Color(0.84, 0.67, 0.16), Vector3(0.69, 1.28, 0.0))
		_box(_door_pivot, Vector3(0.07, 0.18, 0.16), Color(0.16, 0.17, 0.18), Vector3(1.22, 0.98, 0.0))
	door_col = _col_box(Vector3(1.40, 1.92, 0.13), Vector3(0.0, 0.96, 0.0))
	if not is_ghost and is_open:
		door_col.disabled = true


func set_open(open_flag: bool) -> void:
	if piece_kind != "door" or is_ghost:
		return
	if is_open == open_flag:
		return
	is_open = open_flag
	_door_target = -PI * 0.53 if is_open else 0.0
	if is_open and door_col != null and is_instance_valid(door_col):
		door_col.set_deferred("disabled", true)
	if not is_ghost and hp < max_hp:
		pass


func toggle_open() -> void:
	set_open(not is_open)


func _build_window() -> void:
	# 窗墙：下半 1.05m 实心板墙 + 木窗台 + 十字窗格（明日之后木窗雏形）
	var wc := [Color(0.49, 0.35, 0.20), Color(0.54, 0.38, 0.22), Color(0.47, 0.33, 0.19)]
	for i in 3:
		_box(_vis, Vector3(2.0, 0.31, 0.14), wc[i], Vector3(0.0, 0.18 + float(i) * 0.34, 0.0))
	for sx in [-0.92, 0.92]:
		_box(_vis, Vector3(0.16, 2.24, 0.22), Color(0.36, 0.25, 0.14), Vector3(sx, 1.12, 0.0))
	_box(_vis, Vector3(2.0, 0.09, 0.27), Color(0.38, 0.27, 0.16), Vector3(0.0, 1.08, 0.0))
	_box(_vis, Vector3(2.04, 0.16, 0.22), Color(0.36, 0.25, 0.14), Vector3(0.0, 2.14, 0.0))
	_box(_vis, Vector3(1.3, 0.09, 0.14), Color(0.36, 0.25, 0.14), Vector3(0.0, 2.0, 0.0))
	for sx in [-0.60, 0.60]:
		_box(_vis, Vector3(0.08, 0.92, 0.10), Color(0.40, 0.28, 0.17), Vector3(sx, 1.56, 0.0))
	_box(_vis, Vector3(0.055, 0.90, 0.05), Color(0.44, 0.31, 0.18), Vector3(0.0, 1.56, 0.0))
	_box(_vis, Vector3(1.20, 0.055, 0.05), Color(0.44, 0.31, 0.18), Vector3(0.0, 1.56, 0.0))
	_col_box(Vector3(2.0, 2.2, 0.20), Vector3(0.0, 1.1, 0.0))


# 半身墙（高 1.10m，"half"）/ 矮墙（高 0.55m，"low"）：木→石→铁三阶，挡路碰撞与整墙同层
func _build_low(sz: Vector2, mode: String) -> void:
	var h := sz.x
	var wood := Color(0.50, 0.35, 0.20)
	if mode == "half":
		wood = Color(0.50, 0.35, 0.20)
	if tier == 1:
		# 木板拼条 + 两端短柱 + 压顶木条
		var rows := 3 if mode == "half" else 2
		var plank_h := (h - 0.14) / float(rows) - 0.03
		for i in rows:
			var y0 := 0.10 + (float(i) + 0.5) * (h - 0.14) / float(rows)
			var col := Color(0.52, 0.36, 0.21).lerp(Color(0.47, 0.33, 0.19), float(i) / maxf(1.0, float(rows - 1)))
			_box(_vis, Vector3(1.98, plank_h, 0.12), col, Vector3(0.0, y0, 0.0))
			_box(_vis, Vector3(1.94, 0.022, 0.012), Color(0.38, 0.26, 0.15), Vector3(0.0, y0 + plank_h * 0.30, 0.066))
		for sx in [-0.92, 0.92]:
			_box(_vis, Vector3(0.15, h + 0.05, 0.20), Color(0.36, 0.25, 0.14), Vector3(sx, (h + 0.05) * 0.5, 0.0))
		_box(_vis, Vector3(2.04, 0.085, 0.20), Color(0.38, 0.27, 0.16), Vector3(0.0, h + 0.02, 0.0))
	elif tier == 2:
		# 石砌矮墙：错缝灰砖 + 压顶石
		_box(_vis, Vector3(1.98, h - 0.02, 0.24), Color(0.27, 0.28, 0.28), Vector3(0.0, (h - 0.02) * 0.5, 0.0))
		var br := 2 if mode == "half" else 1
		for r in br:
			var y := (float(r) + 0.5) * (h - 0.12) / float(br)
			for c in 6:
				var x0 := -1.0 + float(c) * 0.40 + (0.20 if r % 2 == 1 else 0.0)
				var xa := maxf(x0, -1.0)
				var xb := minf(x0 + 0.38, 1.0)
				if xb - xa < 0.05:
					continue
				var tt := sin(float(r) * 7.1 + float(c) * 13.3) * 0.5 + 0.5
				var col2 := Color(0.49, 0.50, 0.48).lerp(Color(0.62, 0.62, 0.59), tt)
				_box(_vis, Vector3(xb - xa, (h - 0.12) / float(br) - 0.03, 0.30), col2, Vector3((xa + xb) * 0.5, y, 0.0))
		_box(_vis, Vector3(2.04, 0.09, 0.32), Color(0.56, 0.57, 0.55), Vector3(0.0, h - 0.045, 0.0))
	else:
		# 钢制矮墙：钢板 + 竖肋 + 工字钢压顶 + 警示条
		_box(_vis, Vector3(2.0, h, 0.12), Color(0.29, 0.32, 0.36), Vector3(0.0, h * 0.5, 0.0), Vector3.ZERO, 0.55, 0.35)
		for i in 8:
			_box(_vis, Vector3(0.05, h - 0.04, 0.17), Color(0.39, 0.43, 0.47), Vector3(-0.875 + float(i) * 0.25, h * 0.5, 0.0), Vector3.ZERO, 0.52, 0.35)
		_box(_vis, Vector3(2.04, 0.11, 0.24), Color(0.23, 0.26, 0.30), Vector3(0.0, h - 0.05, 0.0), Vector3.ZERO, 0.5, 0.4)
		_box(_vis, Vector3(0.72, 0.10, 0.19), Color(0.85, 0.68, 0.16), Vector3(0.42, h - 0.14, 0.0))
	_col_box(Vector3(2.0, h, 0.22), Vector3(0.0, h * 0.5, 0.0))


# 木楼梯（v0.81）：占一格 2m×2m，从本层（local z=-1 低端 y=0）沿 local +Z 斜上到上一层（local z=+1 高端 y=FLOOR_H）
# 走上去靠 BuildSystem.surface_height() 的斜坡插值，不加挡路碰撞
func _build_stair() -> void:
	var steps := 8
	var run := 1.9 / float(steps)
	var rise := FLOOR_H / float(steps)
	for i in steps:
		var z := -0.95 + (float(i) + 0.5) * run
		var y := float(i + 1) * rise
		var col := Color(0.55, 0.39, 0.23) if i % 2 == 0 else Color(0.50, 0.35, 0.20)
		_box(_vis, Vector3(1.72, 0.075, run + 0.03), col, Vector3(0.0, y - 0.0375, z))
		_box(_vis, Vector3(1.62, rise - 0.075, 0.045), col.darkened(0.22), Vector3(0.0, y - rise * 0.5 - 0.03, z + run * 0.5 - 0.02))
		_box(_vis, Vector3(0.03, 0.02, run + 0.02), Color(0.34, 0.23, 0.13), Vector3(-0.82, y + 0.008, z))
		_box(_vis, Vector3(0.03, 0.02, run + 0.02), Color(0.34, 0.23, 0.13), Vector3(0.82, y + 0.008, z))
	# 两侧斜梁
	var slope := atan2(FLOOR_H, 1.9)
	var slen := sqrt(FLOOR_H * FLOOR_H + 1.9 * 1.9) + 0.12
	for sx in [-0.88, 0.88]:
		_box(_vis, Vector3(0.12, 0.20, slen), Color(0.36, 0.25, 0.14), Vector3(sx, FLOOR_H * 0.5 - 0.10, 0.0), Vector3(-slope, 0.0, 0.0))
		_box(_vis, Vector3(0.09, 0.09, slen), Color(0.42, 0.29, 0.16), Vector3(sx, FLOOR_H * 0.5 + 0.06, 0.0), Vector3(-slope, 0.0, 0.0))
	# 顶端小平台收口（与上层楼板平齐）
	_box(_vis, Vector3(1.72, 0.07, 0.12), Color(0.36, 0.25, 0.14), Vector3(0.0, FLOOR_H - 0.035, 0.94))


# 木楼板（v0.81）：local y=0 为踩踏面（楼上地面），板厚与横梁在下面
func _build_slab() -> void:
	var base_cols := [Color(0.50, 0.37, 0.22), Color(0.54, 0.40, 0.24), Color(0.47, 0.34, 0.20), Color(0.55, 0.41, 0.25), Color(0.51, 0.38, 0.23)]
	for i in 5:
		var z := -0.80 + float(i) * 0.40
		_box(_vis, Vector3(1.96, 0.06, 0.395), base_cols[i], Vector3(0.0, -0.03, z))
		_box(_vis, Vector3(0.035, 0.014, 0.035), Color(0.25, 0.19, 0.12), Vector3(-0.88, 0.004, z))
		_box(_vis, Vector3(0.035, 0.014, 0.035), Color(0.25, 0.19, 0.12), Vector3(0.88, 0.004, z))
	# 边框梁 + 两根主搁栅（从下面能看到木梁）
	_box(_vis, Vector3(1.99, 0.09, 0.08), Color(0.35, 0.25, 0.15), Vector3(0.0, -0.085, -0.96))
	_box(_vis, Vector3(1.99, 0.09, 0.08), Color(0.35, 0.25, 0.15), Vector3(0.0, -0.085, 0.96))
	for gx in [-0.62, 0.62]:
		_box(_vis, Vector3(0.11, 0.13, 1.92), Color(0.33, 0.23, 0.14), Vector3(gx, -0.115, 0.0))
	# 边缘檐口白线提示（区别于 1F 地板的纯平）
	_box(_vis, Vector3(1.99, 0.035, 0.05), Color(0.46, 0.34, 0.20), Vector3(0.0, -0.01, -0.975))
	_box(_vis, Vector3(1.99, 0.035, 0.05), Color(0.46, 0.34, 0.20), Vector3(0.0, -0.01, 0.975))


func _build_spike() -> void:
	# 地刺陷阱：贴地木框 + 4×4 削尖木桩，不挡行走（角色 y=0 踩在上面）
	for z in [-0.80, 0.80]:
		_box(_vis, Vector3(1.72, 0.065, 0.11), Color(0.35, 0.25, 0.15), Vector3(0.0, 0.075, z))
	for x in [-0.80, 0.80]:
		_box(_vis, Vector3(0.11, 0.065, 1.72), Color(0.35, 0.25, 0.15), Vector3(x, 0.075, 0.0))
	for z in [-0.42, 0.0, 0.42]:
		_box(_vis, Vector3(1.56, 0.045, 0.09), Color(0.40, 0.29, 0.17), Vector3(0.0, 0.068, z))
	for gx in 4:
		for gz in 4:
			var px := -0.58 + float(gx) * 0.387
			var pz := -0.58 + float(gz) * 0.387
			var j1 := sin(float(gx) * 12.9 + float(gz) * 4.7) * 0.025
			var j2 := cos(float(gx) * 5.3 + float(gz) * 9.1) * 0.025
			px += j1
			pz += j2
			var out_d := Vector3(px, 0.0, pz)
			_cone(_vis, 0.068, 0.016, 0.46, Color(0.58, 0.42, 0.24), Vector3(px, 0.28, pz), Vector3(-out_d.z, 0.0, out_d.x), 0.10)
			_cone(_vis, 0.019, 0.003, 0.12, Color(0.74, 0.62, 0.44), Vector3(px * 1.05, 0.53, pz * 1.05), Vector3(-out_d.z, 0.0, out_d.x), 0.10)


func _build_hp_bar() -> void:
	_hp_root = Node3D.new()
	var hb_y := 2.42
	if piece_kind == "spike":
		hb_y = 0.86
	elif piece_kind == "halfwall":
		hb_y = 1.36
	elif piece_kind == "lowwall":
		hb_y = 0.82
	_hp_root.position = Vector3(0.0, hb_y, 0.0)
	_vis.add_child(_hp_root)
	_box(_hp_root, Vector3(1.02, 0.11, 0.03), Color(0.08, 0.09, 0.08), Vector3.ZERO)
	_hp_fill = _box(_hp_root, Vector3(0.96, 0.075, 0.035), Color(0.35, 0.92, 0.40), Vector3(0.0, 0.0, 0.0), Vector3.ZERO)
	for mi in _hp_root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _update_hp_bar() -> void:
	if _hp_root == null or not is_instance_valid(_hp_root) or _hp_fill == null:
		return
	if is_ghost or piece_kind in ["floor", "slab", "stair"]:
		_hp_root.visible = false
		return
	var ratio := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_root.visible = ratio < 0.995 and not destroyed
	_hp_fill.scale = Vector3(maxf(ratio, 0.001), 1.0, 1.0)
	_hp_fill.position.x = -0.48 * (1.0 - ratio)
	var c := Color(0.36, 0.92, 0.40) if ratio > 0.6 else (Color(0.95, 0.75, 0.22) if ratio > 0.3 else Color(0.95, 0.28, 0.22))
	var m := _hp_fill.material_override as StandardMaterial3D
	if m != null and m.albedo_color != c:
		_hp_fill.material_override = m.duplicate()
		(_hp_fill.material_override as StandardMaterial3D).albedo_color = c
		(_hp_fill.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _process(delta: float) -> void:
	if _door_pivot != null and is_instance_valid(_door_pivot) and not is_ghost:
		if absf(_door_angle - _door_target) > 0.002:
			_door_angle = move_toward(_door_angle, _door_target, delta * 11.5)
			_door_pivot.rotation.y = _door_angle
			if absf(_door_angle - _door_target) <= 0.01 and not is_open and door_col != null and is_instance_valid(door_col):
				door_col.set_deferred("disabled", false)
	if _jolt > 0.0 and _vis != null:
		_jolt = maxf(0.0, _jolt - delta * 5.5)
		_vis.position = Vector3(sin(_jolt * 58.0) * 0.045 * _jolt, 0.0, cos(_jolt * 47.0) * 0.035 * _jolt)


func _apply_ghost_mat(state: int) -> void:
	ghost_state = state
	while _ghost_mats.size() < 3:
		var idx := _ghost_mats.size()
		var c := Color(0.24, 1.0, 0.42, 0.36) if idx == 0 else (Color(1.0, 0.24, 0.20, 0.38) if idx == 1 else Color(1.0, 0.72, 0.18, 0.38))
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ghost_mats.append(m)
	var mat: Material = _ghost_mats[clampi(state, 0, 2)]
	for mi in _ghost_mi_list:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_override = mat
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_ghost_state(state: int) -> void:
	if state != ghost_state or _ghost_mi_list.is_empty():
		_apply_ghost_mat(state)


func get_closest_point(p: Vector3) -> Vector3:
	var a := Vector2(seg_a.x, seg_a.z)
	var b := Vector2(seg_b.x, seg_b.z)
	var q := Vector2(p.x, p.z)
	var ab := b - a
	var denom := maxf(ab.length_squared(), 0.0001)
	var t := clampf((q - a).dot(ab) / denom, 0.0, 1.0)
	var r := a + ab * t
	return Vector3(r.x, global_position.y, r.y)


func upgrade_to(new_tier: int) -> void:
	if is_ghost:
		return
	tier = new_tier
	max_hp = tier_hp(piece_kind, tier)
	hp = max_hp
	var was_open := is_open
	is_open = false
	_build_all()
	is_open = was_open
	_door_target = -PI * 0.53 if is_open else 0.0
	_door_angle = _door_target
	if _door_pivot != null:
		_door_pivot.rotation.y = _door_angle
	if door_col != null and is_open:
		door_col.disabled = true


func repair_full() -> void:
	hp = max_hp
	_jolt = 0.0
	_update_hp_bar()


func center_world() -> Vector3:
	return global_position + Vector3(0.0, 0.0, 0.0)


func take_silent_wear(amount: float) -> void:
	if destroyed or is_ghost or piece_kind in ["floor", "slab", "stair"]:
		return
	hp = maxf(0.0, hp - amount)
	_update_hp_bar()
	if hp <= 0.0:
		destroy()


func take_damage(amount: float, from_pos: Vector3, _attacker: Node = null) -> void:
	if destroyed or is_ghost or piece_kind == "floor":
		return
	hp = maxf(0.0, hp - amount)
	_jolt = 1.0
	piece_damaged.emit(self, amount)
	_update_hp_bar()
	var hit_pos := center_world() + Vector3(0.0, 1.1, 0.0)
	var dir := Vector3(hit_pos.x - from_pos.x, 0.0, hit_pos.z - from_pos.z)
	if dir.length() < 0.01:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	var chip_col := Color(0.58, 0.41, 0.23) if tier == 1 else (Color(0.58, 0.59, 0.56) if tier == 2 else Color(0.46, 0.49, 0.53))
	if piece_kind == "spike":
		hit_pos = center_world() + Vector3(0.0, 0.35, 0.0)
	FX3D.burst(get_parent(), hit_pos, chip_col, 12, 3.8, 0.055, 0.42, -16.0, Vector3(0.0, 1.6, 0.0) + dir * 1.2, 65.0)
	if hp <= 0.0:
		destroy()
	else:
		FX3D.spawn_number(get_parent(), center_world() + Vector3(0.0, 2.35 if piece_kind != "spike" else 0.95, 0.0), "-%d" % int(round(amount)), Color(1.0, 0.66, 0.42), null, 44)


func destroy() -> void:
	if destroyed:
		return
	destroyed = true
	hp = 0.0
	if _body != null:
		_body.collision_layer = 0
		for ch in _body.get_children():
			if ch is CollisionShape3D:
				(ch as CollisionShape3D).set_deferred("disabled", true)
	var pos := center_world() + Vector3(0.0, 0.6 if piece_kind == "spike" else 1.0, 0.0)
	var col := Color(0.52, 0.37, 0.21) if tier == 1 else (Color(0.54, 0.55, 0.53) if tier == 2 else Color(0.40, 0.43, 0.47))
	FX3D.burst(get_parent(), pos, col, 28, 5.2, 0.09, 0.65, -15.0, Vector3.UP, 80.0)
	FX3D.spawn_debris(get_parent(), pos, col, 8, 0.16, 3.6)
	destroyed_piece.emit(self)
	queue_free()
