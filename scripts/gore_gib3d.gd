class_name GoreGib3D
extends Node3D
## v0.57 断肢 / 飞头 / 碎肉块刚体：抛物线飞散 + 翻滚 + 弹地 + 空中滴血 + 落地血渍 + 停留后淡出。

var vel := Vector3.ZERO
var spin := Vector3.ZERO
var radius := 0.14
var max_life := 8.0
var fade_dur := 1.6
var trail_radius := 0.05
var trail_interval := 0.055
var bleed := true
var rest := false
var age := 0.0
var _mats: Array = []
var _trail_t := 0.0


func _ready() -> void:
	add_to_group("gore_gibs")


func _process(delta: float) -> void:
	age += delta
	if not rest:
		vel.y -= 12.5 * delta
		var p: Vector3 = global_position + vel * delta
		if p.y <= radius:
			p.y = radius
			if vel.y < -1.4:
				# 弹一下再滚停
				vel.y = -vel.y * 0.30
				vel.x *= 0.5
				vel.z *= 0.5
				spin *= 0.45
				_trail_t = 0.0
				if bleed:
					Gore3D.splat_dot(get_parent(), Vector3(p.x, 0.016, p.z), radius * 2.0, 14.0)
			else:
				rest = true
				vel = Vector3.ZERO
				spin = Vector3.ZERO
				if bleed:
					Gore3D.splat_dot(get_parent(), Vector3(p.x, 0.016, p.z), radius * 2.4, 16.0)
		global_position = p
		if not rest:
			rotation += spin * delta
			if bleed and global_position.y > 0.26:
				_trail_t += delta
				if _trail_t >= trail_interval:
					_trail_t = 0.0
					var off := Vector3(randf_range(-0.07, 0.07), 0.0, randf_range(-0.07, 0.07))
					Gore3D.splat_dot(get_parent(), Vector3(global_position.x, 0.015, global_position.z) + off, trail_radius * randf_range(0.6, 1.25), 10.0)
	var remain: float = max_life - age
	if remain <= fade_dur:
		var a: float = clampf(remain / fade_dur, 0.0, 1.0)
		for m in _mats:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("alpha", a)
			elif m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var c: Color = sm.albedo_color
				c.a = a
				sm.albedo_color = c
	if age >= max_life:
		queue_free()
