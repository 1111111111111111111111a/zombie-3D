class_name FogFx3D
extends Node3D
## v0.88.2 迷雾可见化（有边缘的雾团，对标《僵尸毁灭工程》那种看得出来边界的雾）：
##   · 不再用整屏 2D 雾罩（进区域就满屏白雾是错的）
##   · 改为 3 层世界空间贴地雾场平面（y=0.7/1.6/2.6，depth_test_disabled 压在场景之上），
##     由 shaders/fog_field.gdshader 按世界坐标噪声生成一片片有软边的雾团：
##       雾线——雾团稀疏、空隙多，靠近雾团边缘才看得到白雾，走进去才置身雾中；
##       浓雾——雾团更密更厚；
##       开局家园是一整团有边界的雾（campfire_lit=0），点燃篝火后家园圈内清空（软边过渡）。
##   · 夜色环境深度雾只保留基础薄雾，不再整屏发白。

const LAYER_Y := [0.70, 1.60, 2.60]
const LAYER_W := [0.72, 0.62, 0.52]
const ALPHA_FOGLINE := 0.58
const ALPHA_DENSE := 0.74
const HOME_C := Vector2(0.0, -6.0)
const HOME_R := 18.0
const DEMO_BANK_C := Vector2(20.0, 1.5)
const DEMO_BANK_R := 11.5

var _planes: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _cur_alpha := 0.0
var _target_alpha := 0.0
var _home_lit := 0.0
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
		mat.set_shader_parameter("home_c", HOME_C)
		mat.set_shader_parameter("home_r", HOME_R)
		mat.set_shader_parameter("bank_c", DEMO_BANK_C)
		mat.set_shader_parameter("bank_r", DEMO_BANK_R)
		mat.set_shader_parameter("bank_on", 1.0)
		mat.set_shader_parameter("alpha_scale", 0.0)
		mi.material_override = mat
		mi.visible = false
		add_child(mi)
		_planes.append(mi)
		_mats.append(mat)


func set_state(level: int, home_lit: bool, focus: Vector3, delta: float, active: bool = true) -> void:
	_active = active
	_focus = focus
	_home_lit = 1.0 if home_lit else 0.0
	_densify = 1.0 if (active and level >= 3) else 0.0
	# 只要不是地图总览，雾场平面就开着（已点篝火时家园圈内会被 clear_m 压成 0，只留圈外的雾团）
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
		mat.set_shader_parameter("home_lit", _home_lit)
		mat.set_shader_parameter("densify", _densify)
		mat.set_shader_parameter("alpha_scale", _cur_alpha * float(LAYER_W[i]))
		if _planes[i].visible != show_planes:
			_planes[i].visible = show_planes


func sheet_alpha() -> float:
	return _cur_alpha


func home_fog_enabled() -> bool:
	return _home_lit < 0.5


func densify() -> float:
	return _densify


func screen_density() -> float:
	# v0.88.2 起不再使用整屏 2D 雾罩（保留接口给旧测试/调用）
	return 0.0
