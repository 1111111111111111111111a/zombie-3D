class_name WorldBar3D
extends Node3D
## 世界空间头顶进度条（v0.87）：采集（树/矿/麻/铲）与恢复（包扎/吃罐头）共用同一套样式。
## 深色底 1.20×0.175 + 左对齐填充 1.10×0.105，始终朝向镜头、无光照、不走深度测试（不被树冠/人物挡住）。

var fill_mesh: MeshInstance3D
var bg_mesh: MeshInstance3D
var _bg_mat: StandardMaterial3D
var _fill_mat: StandardMaterial3D
var _color := Color(0.64, 0.94, 0.48)
var _ratio := 0.0

func build(color: Color = Color(0.64, 0.94, 0.48)) -> void:
	_color = color
	bg_mesh = MeshInstance3D.new()
	var qb := QuadMesh.new()
	qb.size = Vector2(1.20, 0.175)
	bg_mesh.mesh = qb
	_bg_mat = StandardMaterial3D.new()
	_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_bg_mat.billboard_keep_scale = true
	_bg_mat.albedo_color = Color(0.05, 0.05, 0.045, 0.80)
	_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bg_mat.no_depth_test = true
	_bg_mat.render_priority = 1
	_bg_mat.disable_receive_shadows = true
	bg_mesh.material_override = _bg_mat
	bg_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bg_mesh)

	fill_mesh = MeshInstance3D.new()
	var qf := QuadMesh.new()
	qf.size = Vector2(1.10, 0.105)
	qf.center_offset = Vector3(0.55, 0.0, 0.0)   # 左对齐缩放
	fill_mesh.mesh = qf
	_fill_mat = StandardMaterial3D.new()
	_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_fill_mat.billboard_keep_scale = true
	_fill_mat.albedo_color = _color
	_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fill_mat.no_depth_test = true
	_fill_mat.render_priority = 2
	_fill_mat.disable_receive_shadows = true
	fill_mesh.material_override = _fill_mat
	fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill_mesh.position = Vector3(-0.55, 0.0, 0.0)
	add_child(fill_mesh)
	visible = false

func set_bar_color(col: Color) -> void:
	if _fill_mat == null or _fill_mat.albedo_color == col:
		return
	_color = col
	_fill_mat.albedo_color = col

func set_bar_ratio(ratio: float) -> void:
	_ratio = clampf(ratio, 0.0, 1.0)
	if fill_mesh != null:
		fill_mesh.scale.x = maxf(0.001, _ratio)

func set_bar_shown(on: bool, ratio: float = -1.0) -> void:
	if ratio >= 0.0:
		set_bar_ratio(ratio)
	if visible != on:
		visible = on
