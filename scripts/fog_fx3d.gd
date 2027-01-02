class_name FogFx3D
extends Node3D
## v0.88.3 迷雾可见化（雾团 + 篝火照亮圆圈）：
##   · 3 层世界空间贴地雾场平面（y=0.7/1.6/2.6，depth_test_disabled 压在场景之上、HUD 之下），
##     世界坐标噪声生成冷灰蓝的雾（不是整屏 2D 白罩，雾色已压灰不过白）；
##   · 篝火照亮的圆圈：每座已点燃篝火把半径 7m 内清空（软边 2m），圈内无雾、圈外是雾；
##     多座篝火各自照一圈；一座都没点时家园里也是一片雾；拆掉篝火后圈内重新起雾。
##   · 雾线（2 档）雾较薄、浓雾（3 档）更厚。

const LAYER_Y := [0.70, 1.60, 2.60]
const LAYER_W := [0.68, 0.58, 0.48]
const ALPHA_FOGLINE := 0.50
const ALPHA_DENSE := 0.66
const FIRE_CLEAR_R := 7.0
const FIRE_SOFT := 2.0
const MAX_FIRES := 8

var _planes: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _cur_alpha := 0.0
var _target_alpha := 0.0
var _fire_count := 0
var _densify := 0.0
var _active := false
var mapoverview_active := false
var _focus := Vector3.ZERO


func _ready() -> void:
	_build_planes()
	_apply_visuals(0.0)
	set_process(true)


func _build_planes() -> void:
	var headless := DisplayServer.get_name() == "headless"
	var shader: Shader = null
	if not headless:
		shader = load("res://shaders/fog_field.gdshader")
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(260.0, 260.0)
	for i in LAYER_Y.size():
		var mi := MeshInstance3D.new()
		mi.name = "FogField%d" % i
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, LAYER_Y[i], 0.0)
		var mat := ShaderMaterial.new()
		if shader != null:
			mat.shader = shader
		mat.set_shader_parameter("layer", float(i))
		mat.set_shader_parameter("seed", float(i) * 1.37 + 0.6)
		mat.set_shader_parameter("drift_speed", 0.022 + 0.007 * float(i))
		mat.set_shader_parameter("alpha_scale", 0.0)
		mat.set_shader_parameter("fire_clear_r", FIRE_CLEAR_R)
		mat.set_shader_parameter("fire_soft", FIRE_SOFT)
		mat.set_shader_parameter("fire_count", 0.0)
		mat.set_shader_parameter("densify", 0.0)
		mat.set_shader_parameter("fire_pos", PackedVector2Array())
		mi.material_override = mat
		mi.visible = false
		add_child(mi)
		_planes.append(mi)
		_mats.append(mat)


func set_state(level: int, fire_positions_xz: Array, focus: Vector3, delta: float, active: bool = true) -> void:
	_active = active
	_focus = focus
	_densify = 1.0 if (active and level >= 3) else 0.0
	_fire_count = mini(fire_positions_xz.size(), MAX_FIRES)
	var arr := PackedVector2Array()
	for i in MAX_FIRES:
		if i < _fire_count:
			arr.append(fire_positions_xz[i])
		else:
			arr.append(Vector2.ZERO)
	for mat in _mats:
		mat.set_shader_parameter("fire_pos", arr)
		mat.set_shader_parameter("fire_count", float(_fire_count))
	if not active:
		_target_alpha = 0.0
	else:
		_target_alpha = ALPHA_DENSE if level >= 3 else ALPHA_FOGLINE
	_apply_visuals(delta)


func _apply_visuals(delta: float) -> void:
	if delta <= 0.0:
		_cur_alpha = _target_alpha
	else:
		var k: float = 1.0 - exp(-2.4 * delta)
		_cur_alpha = lerpf(_cur_alpha, _target_alpha, k)
	var show_planes: bool = mapoverview_active == false and (_cur_alpha > 0.01)
	for i in _planes.size():
		var mat := _mats[i]
		mat.set_shader_parameter("densify", _densify)
		mat.set_shader_parameter("alpha_scale", _cur_alpha * float(LAYER_W[i]))
		if _planes[i].visible != show_planes:
			_planes[i].visible = show_planes


func sheet_alpha() -> float:
	return _cur_alpha


func fire_circle_count() -> int:
	return _fire_count


func home_fog_enabled() -> bool:
	# 兼容旧测试名：没有篝火照亮圈时家园（和野外一样）到处都是雾
	return _fire_count == 0


func densify() -> float:
	return _densify


func screen_density() -> float:
	# v0.88.2 起不再使用整屏 2D 雾罩（保留接口给旧测试/调用）
	return 0.0
