class_name FogFx3D
extends Node3D
## v0.88.1 迷雾可见化（对标《僵尸毁灭工程》那种明显浓雾）：
##   ① 屏幕雾层（CanvasLayer 0，调色层之上、HUD 之下）：漂移雾团 + 四周雾墙，整屏发灰发白；
##   ② 世界空间雾席：5 大片水平贴地雾团，世界坐标锚定噪声缓慢漂移，跟焦点格子吸附、随镜头移动无缝铺满视野。
## 雾档：0 已驱雾家园（无雾）/ 2 雾线（明显）/ 3 浓雾（很浓）。

const SCREEN_DENSITY := [0.0, 0.0, 0.40, 0.54]
const SHEET_ALPHA := [0.0, 0.0, 0.34, 0.44]
const SHEET_CELL := 34.0
const SHEET_SIZE := 38.0

var _screen_layer: CanvasLayer = null
var _screen_mat: ShaderMaterial = null
var _sheets: Array[MeshInstance3D] = []
var _sheet_mats: Array[ShaderMaterial] = []
var _sheet_offsets: Array[Vector2] = [Vector2(0, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
var _sheet_heights: Array[float] = [1.0, 1.6, 2.1, 1.8, 1.3]
var _cur_screen := 0.0
var _cur_sheet := 0.0
var _target_level := 0
var _focus := Vector3.ZERO
var _active := false


func _ready() -> void:
	_build_screen()
	_build_sheets()
	_apply_visuals(0.0)
	set_process(true)


func _build_screen() -> void:
	var headless := DisplayServer.get_name() == "headless"
	_screen_layer = CanvasLayer.new()
	_screen_layer.name = "FogScreen"
	_screen_layer.layer = 0     # 与 PostFX 同层、在本节点（晚于 PostFX 加入）之后绘制 → 压在调色层上、HUD(layer 1) 之下
	add_child(_screen_layer)
	var rect := ColorRect.new()
	rect.name = "FogVeil"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1, 1, 1, 1)
	rect.anchor_left = 0.0
	rect.anchor_top = 0.0
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.offset_left = 0.0
	rect.offset_top = 0.0
	rect.offset_right = 0.0
	rect.offset_bottom = 0.0
	_screen_mat = ShaderMaterial.new()
	if not headless:
		_screen_mat.shader = load("res://shaders/fog_screen.gdshader")
	_screen_mat.set_shader_parameter("density", 0.0)
	rect.material = _screen_mat
	_screen_layer.add_child(rect)


func _build_sheets() -> void:
	var headless := DisplayServer.get_name() == "headless"
	var shader: Shader = null
	if not headless:
		shader = load("res://shaders/fog_sheet.gdshader")
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(SHEET_SIZE, SHEET_SIZE)
	for i in _sheet_offsets.size():
		var mi := MeshInstance3D.new()
		mi.name = "FogSheet%d" % i
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		if shader != null:
			mat.shader = shader
		mat.set_shader_parameter("alpha_scale", 0.0)
		mat.set_shader_parameter("seed", float(i) * 1.37 + 0.6)
		mat.set_shader_parameter("drift_speed", 0.050 + 0.012 * float(i))
		mi.material_override = mat
		mi.visible = false
		add_child(mi)
		_sheets.append(mi)
		_sheet_mats.append(mat)


func set_state(level: int, focus: Vector3, delta: float, active: bool = true) -> void:
	_target_level = clampi(level, 0, 3) if active else 0
	_active = active
	_focus = focus
	if _active:
		_update_sheet_positions()
	_apply_visuals(delta)


func _update_sheet_positions() -> void:
	# 按 34m 格子对齐，保证移动镜头时雾席无缝铺满且不抖动
	var cx: float = round(_focus.x / SHEET_CELL) * SHEET_CELL
	var cz: float = round(_focus.z / SHEET_CELL) * SHEET_CELL
	for i in _sheets.size():
		var off: Vector2 = _sheet_offsets[i]
		_sheets[i].global_position = Vector3(cx + off.x * SHEET_CELL + float(i) * 3.1, _sheet_heights[i], cz + off.y * SHEET_CELL - float(i) * 2.3)


func _apply_visuals(delta: float) -> void:
	var screen_t: float = SCREEN_DENSITY[_target_level] if _active else 0.0
	var sheet_t: float = SHEET_ALPHA[_target_level] if _active else 0.0
	if delta <= 0.0:
		_cur_screen = screen_t
		_cur_sheet = sheet_t
	else:
		var k: float = 1.0 - exp(-2.2 * delta)
		_cur_screen = lerpf(_cur_screen, screen_t, k)
		_cur_sheet = lerpf(_cur_sheet, sheet_t, k)
	if _screen_mat != null:
		_screen_mat.set_shader_parameter("density", _cur_screen)
		_screen_mat.set_shader_parameter("fog_color", fog_color_for_level(_target_level))
	var show_sheets: bool = _active and _cur_sheet > 0.015
	for i in _sheets.size():
		_sheet_mats[i].set_shader_parameter("alpha_scale", _cur_sheet)
		var want: bool = show_sheets and not mapoverview_active
		if _sheets[i].visible != want:
			_sheets[i].visible = want


var mapoverview_active := false


func screen_density() -> float:
	return _cur_screen


func sheet_alpha() -> float:
	return _cur_sheet


func fog_color_for_level(level: int) -> Color:
	match level:
		2:
			return Color(0.78, 0.82, 0.88)
		3:
			return Color(0.84, 0.87, 0.92)
	return Color(0.72, 0.76, 0.84)
