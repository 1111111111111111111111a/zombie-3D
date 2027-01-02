extends Node3D
## v0.84 死亡掉落背包：玩家倒下时背包物品全部掉在原地，走近自动回收（参考 DayZ/腐蚀 死亡掉包口径）
## 不做游戏化高亮：只是地上一个旧帆布背包，靠近 1.5m 自动拾回。

var items: Dictionary = {}      # {item_id: count}
var picked := false
var bag_seed := 0


func setup(items_dict: Dictionary, seed_val: int = 0) -> void:
	items = {}
	for k in items_dict.keys():
		var n := int(items_dict[k])
		if n > 0:
			items[String(k)] = n
	bag_seed = seed_val
	rotation.y = float(seed_val % 7) * 0.42 - 1.1
	_build()


func _c(col: Color, k: float = 1.0) -> Color:
	return Color(clampf(col.r * k, 0.0, 1.0), clampf(col.g * k, 0.0, 1.0), clampf(col.b * k, 0.0, 1.0), col.a)


func _box(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, rot: Vector3 = Vector3.ZERO, rough: float = 0.94) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build() -> void:
	var wear := 0.86 + 0.14 * float(posmod(bag_seed * 29, 5)) / 4.0
	var cloth := _c(Color(0.48, 0.42, 0.27), wear)
	var cloth_dk := _c(Color(0.34, 0.30, 0.19), wear)
	var strap := _c(Color(0.38, 0.28, 0.16), wear)
	var metal := Color(0.44, 0.41, 0.30)
	var root := Node3D.new()
	root.name = "BagRoot"
	# 背包放倒在地上（略斜靠）：主体 + 上盖 + 两侧袋 + 肩带 + 扣具
	root.position = Vector3(0.0, 0.0, 0.0)
	root.rotation = Vector3(deg_to_rad(-8.0), 0.0, deg_to_rad(4.0))
	add_child(root)
	_box(root, Vector3(0.62, 0.34, 0.38), Vector3(0.0, 0.19, 0.0), cloth)
	_box(root, Vector3(0.64, 0.09, 0.40), Vector3(0.0, 0.37, 0.0), cloth_dk, Vector3(deg_to_rad(6.0), 0.0, 0.0))
	_box(root, Vector3(0.66, 0.04, 0.42), Vector3(0.0, 0.03, 0.0), cloth_dk)
	# 两侧袋
	_box(root, Vector3(0.10, 0.22, 0.26), Vector3(-0.36, 0.17, 0.0), cloth_dk)
	_box(root, Vector3(0.10, 0.22, 0.26), Vector3(0.36, 0.17, 0.0), cloth_dk)
	# 两条肩带（横跨包身）
	for sx in [-0.15, 0.15]:
		_box(root, Vector3(0.055, 0.37, 0.05), Vector3(sx, 0.20, -0.20), strap, Vector3.ZERO, 0.88)
	# 前扣带与金属扣
	_box(root, Vector3(0.72, 0.045, 0.035), Vector3(0.0, 0.30, -0.205), strap, Vector3.ZERO, 0.88)
	_box(root, Vector3(0.09, 0.07, 0.03), Vector3(0.0, 0.30, -0.225), metal, Vector3.ZERO, 0.5)
	# 顶提手
	_box(root, Vector3(0.16, 0.035, 0.05), Vector3(0.0, 0.435, 0.05), strap, Vector3.ZERO, 0.88)


func pickup() -> void:
	if picked:
		return
	picked = true
	queue_free()
