class_name SkinRig
extends Node3D
## v0.39 蒙皮骨架层（骨骼镜像）：把 Humanoid 的刚体关节节点镜像成 Skeleton3D 骨骼。
##
## 背景：角色的全部动作由 humanoid.gd 直接写关节节点（pelvis / torso / head / arm_* / fore_* /
## leg_* / shin_* / foot_*）的 transform 驱动，没有 Skeleton3D。所以服装只能做成刚体分件挂在节点上，
## 弯肘、屈膝、拧腰时不贴合或互相穿插。
##
## 本节点不替换动作系统，只是每帧把这些节点的世界变换抄到蒙皮件自带的 Skeleton3D 上：
##   · 服装 GLB = 自带 Skeleton3D（骨骼名与 BONES 一致）+ Skin（inverseBindMatrices）+ JOINTS_0/WEIGHTS_0 网格
##   · 骨骼静止姿态 = 角色静止姿态（各关节 rotation 为 0 时的位置，生成器 build_skinned_v035.py 里有同一张表）
##   · 蒙皮网格由 Godot 的 Skeleton3D 按权重做线性混合，肘 / 膝 / 腰 / 肩处平滑过渡
##   · 现有姿态写入与两套 IK 完全不用改，零回归风险
##
## 用法：
##   skin_rig = SkinRig.new()
##   add_child(skin_rig)
##   skin_rig.bind_humanoid(self)
##   skin_rig.attach_garment("res://assets/models/rain_poncho_v035.glb")

## 要镜像的关节节点名（Humanoid 上的属性名 / 节点名），也是服装骨骼允许使用的骨骼名
const BONES := ["pelvis", "torso", "head", "arm_l", "fore_l", "arm_r", "fore_r",
	"leg_l", "shin_l", "foot_l", "leg_r", "shin_r", "foot_r"]

var _humanoid: Node3D
var _root_visual: Node3D
var _joints: Dictionary = {}   # String(骨骼名) -> Node3D(角色关节节点)
# 每项：{ "root": Node3D, "skeleton": Skeleton3D, "bones": {int: Node3D}, "rest_global": {int: Transform3D} }
var _garments: Array = []


func _init() -> void:
	# 排到本帧姿态/IK 算完之后再抄骨骼
	process_priority = 100


## 绑定角色：抓取 root_visual 与各关节节点。角色建好（_build_player）之后调用。
func bind_humanoid(h: Node3D) -> void:
	_humanoid = h
	_root_visual = null
	_joints.clear()
	if h == null:
		return
	var rv: Variant = h.get("root_visual")
	if rv != null and rv is Node3D:
		_root_visual = rv
	for bn in BONES:
		var n: Variant = h.get(bn)
		if n == null:
			n = h.find_child(bn, false, false)
		if n != null and n is Node3D:
			_joints[bn] = n
	if _root_visual == null:
		push_warning("SkinRig: 绑定时找不到 root_visual（角色还没构建完成？）")
	if _joints.is_empty():
		push_warning("SkinRig: 没找到任何关节节点，蒙皮骨架无法驱动")


## 挂接一件蒙皮服装 GLB。成功返回实例根节点，失败返回 null 并输出警告。
## 挂进来的 GLB 若自带 Skeleton3D（Godot 的 .glb.import 会自动生成）就直接驱动它的骨骼。
func attach_garment(path: String) -> Node3D:
	if _root_visual == null or _joints.is_empty():
		push_warning("SkinRig: 尚未 bind_humanoid()，跳过蒙皮件 %s" % path)
		return null
	var res: Resource = load(path)
	if res == null:
		push_warning("SkinRig: 读取失败 %s" % path)
		return null
	var inst: Node = res.instantiate() if res is PackedScene else res
	if not (inst is Node3D):
		push_warning("SkinRig: %s 根节点不是 Node3D" % path)
		if inst != null:
			inst.queue_free()
		return null
	add_child(inst)
	var skel: Skeleton3D = _find_skeleton(inst)
	if skel == null:
		push_warning("SkinRig: %s 里没有 Skeleton3D，不是蒙皮件" % path)
		inst.queue_free()
		return null
	var bones: Dictionary = {}
	var rest_global: Dictionary = {}
	for i in skel.get_bone_count():
		var rest: Transform3D = skel.get_bone_rest(i)
		var p: int = skel.get_bone_parent(i)
		rest_global[i] = rest_global[p] * rest if p >= 0 else rest
		var bname: String = String(skel.get_bone_name(i))
		if _joints.has(bname):
			bones[i] = _joints[bname]
	if bones.is_empty():
		push_warning("SkinRig: %s 的骨骼名与角色骨架不匹配（需要 %s）" % [path, ", ".join(BONES)])
		inst.queue_free()
		return null
	var entry: Dictionary = {
		"root": inst, "skeleton": skel, "bones": bones, "rest_global": rest_global,
	}
	_garments.append(entry)
	_sync_one(entry)
	return inst


## 卸下一件蒙皮服装（传 attach_garment 的返回值）。
func detach_garment(inst: Node3D) -> void:
	for i in range(_garments.size() - 1, -1, -1):
		if _garments[i]["root"] == inst:
			_garments.remove_at(i)
	if inst != null and is_instance_valid(inst):
		inst.queue_free()


func garment_count() -> int:
	return _garments.size()


func _process(_delta: float) -> void:
	if _garments.is_empty():
		return
	for g in _garments:
		_sync_one(g)


func _sync_one(g: Dictionary) -> void:
	if _root_visual == null or not is_instance_valid(_root_visual):
		return
	var skel: Skeleton3D = g["skeleton"]
	if skel == null or not is_instance_valid(skel):
		return
	var inv_root: Transform3D = _root_visual.global_transform.affine_inverse()
	var skel_to_local: Transform3D = (inv_root * skel.global_transform).affine_inverse()
	var bones: Dictionary = g["bones"]
	var rest_global: Dictionary = g["rest_global"]
	# 1) 每根骨骼在「骨架本地空间」里的全局姿态：映射到的用角色节点，没映射的（纯层级骨）留在 rest
	var pose: Dictionary = {}
	for i in rest_global:
		var n: Variant = bones.get(i)
		if n != null and is_instance_valid(n):
			pose[i] = skel_to_local * (inv_root * (n as Node3D).global_transform)
		else:
			pose[i] = rest_global[i]
	# 2) 换算成相对父骨的本地姿态写进 Skeleton3D
	for i in bones:
		var local: Transform3D = pose[i]
		var parent: int = skel.get_bone_parent(i)
		if parent >= 0 and pose.has(parent):
			local = (pose[parent] as Transform3D).affine_inverse() * local
		skel.set_bone_pose(i, local)


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s: Skeleton3D = _find_skeleton(c)
		if s != null:
			return s
	return null
