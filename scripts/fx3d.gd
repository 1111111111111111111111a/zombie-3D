class_name FX3D
extends RefCounted
## 3D 原型的轻量特效：粒子迸溅、挥砍弧光、飘字、低模多面体网格。

static var _rng := RandomNumberGenerator.new()


# —— 低模多面体球（平直着色，做树冠 / 石头）——
static func faceted_sphere(radius: float, segs: int = 7, rings: int = 4, jitter: float = 0.14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for r in rings + 1:
		var theta := float(r) / float(rings) * PI
		var row: Array = []
		for s in segs + 1:
			var phi := float(s) / float(segs) * TAU
			row.append(Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) * radius)
		grid.append(row)
	for r in rings:
		for s in segs:
			var a: Vector3 = grid[r][s]
			var b: Vector3 = grid[r][s + 1]
			var c: Vector3 = grid[r + 1][s]
			var d: Vector3 = grid[r + 1][s + 1]
			if r > 0:
				_tri(st, a, b, c, jitter)
			if r < rings - 1:
				_tri(st, b, d, c, jitter)
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, jitter: float) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	# Godot 正面法线 = -(B-A)×(C-A)。叉积朝外 → 交换绕序让叉积朝内（正面朝外），法线不变；
	# 叉积朝内 → 绕序已对，法线取反朝外。
	if n.dot(a + b + c) > 0.0:
		var t := b
		b = c
		c = t
	else:
		n = -n
	var j := 1.0 - jitter * 0.5 + _rng.randf() * jitter
	for v in [a, b, c]:
		st.set_normal(n)
		st.set_color(Color(j, j, j, 1.0))
		st.add_vertex(v)


# —— 粒子迸溅（血雾 / 木屑 / 石屑 / 尘土）——
static func burst(parent: Node3D, pos: Vector3, col: Color, count: int = 14, speed: float = 5.0, size: float = 0.07,
		life: float = 0.45, grav: float = -12.0, dir: Vector3 = Vector3.UP, spread: float = 85.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = maxi(1, count)
	p.lifetime = life
	p.explosiveness = 0.95
	p.randomness = 0.45
	p.direction = dir
	p.spread = spread
	p.gravity = Vector3(0.0, grav, 0.0)
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := BoxMesh.new()
	bm.size = Vector3(size, size, size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.9
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat
	p.mesh = bm
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	var tree := parent.get_tree()
	if tree != null:
		tree.create_timer(life + 0.35).timeout.connect(p.queue_free)


# —— 挥砍弧光：在角色脚边水平铺一段扇形，朝角色正面（-Z）扇形展开 ——
static func spawn_slash(parent: Node3D, pos: Vector3, yaw: float, radius: float = 2.7, arc_deg: float = 130.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _arc_mesh(radius * 0.60, radius, deg_to_rad(arc_deg) * 0.5, 18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.82)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	mi.rotation.y = yaw
	mi.rotation.x = -0.16
	mi.scale = Vector3(0.9, 1.0, 0.9)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.06, 1.0, 1.06), 0.17)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.19)
	tw.chain().tween_callback(mi.queue_free)


# —— 竖劈弧光（挖矿）：竖直立起来的扇形，从头顶前方向下扫到面前，朝角色正面（-Z）——
static func spawn_smash(parent: Node3D, pos: Vector3, yaw: float, radius: float = 1.75) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _arc_mesh(radius * 0.52, radius, deg_to_rad(48.0), 16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.70)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	# 绕 Z 转 90° 把水平扇面立到 YZ 平面，再按朝向 yaw 转、略向前倾
	mi.rotation = Vector3(-0.18, yaw, PI * 0.5)
	mi.scale = Vector3(1.05, 0.88, 1.0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.08, 1.05, 1.0), 0.15)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.17)
	tw.chain().tween_callback(mi.queue_free)


# —— 正对镜头的竖劈刃光（砍树）：月牙面直接朝向当前相机（对俯视角而言就贴在屏幕平面上），
# 从右上往左下狠狠一划。旧的 spawn_smash 在矢状面里正好和俯视角相机同面，看过去是一条线几乎看不见
static func spawn_chop_arc(parent: Node3D, pos: Vector3, yaw: float, radius: float = 0.95) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	# 细而亮的月牙：内缘 0.70r、外缘 r，半角 50°，内缘最亮、向外缘快速淡出 —— 像一道刃光而不是一块光斑
	mi.mesh = _arc_mesh(radius * 0.72, radius, deg_to_rad(50.0), 20)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var cam := mi.get_viewport().get_camera_3d() if mi.is_inside_tree() else null
	if cam != null:
		var cb := cam.global_transform.basis
		# 局部 -Z（月牙鼓出的方向）→ 屏幕下方，局部 X → 屏幕左（右手系），月牙就正贴在屏幕平面上、开口朝上
		mi.global_transform = Transform3D(Basis(-cb.x, cb.z, cb.y), pos)
		# 顺时针转一点：月牙鼓出方向指向左下，对应"从右上抡下来"
		mi.rotate_object_local(Vector3(0.0, 0.0, 1.0), -0.55)
	else:
		mi.rotation = Vector3(-PI * 0.5 - 0.30, yaw, 0.20)
	mi.scale = Vector3(0.92, 0.92, 1.0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.05, 1.05, 1.0), 0.12)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.13)
	tw.chain().tween_callback(mi.queue_free)


# —— 战斗挥砍刃光（v0.17）：和砍树月牙同一套「贴屏幕平面的细月牙」，但更斜更长，模拟从右上往左下的横向斜劈；
# 旧的 spawn_slash 是脚边一块半径 2.8m 的大扇形，人物才 1.7m 高，俯视角看像地上铺了一大块白饼，已不再用于战斗挥砍
static func spawn_slash_arc(parent: Node3D, pos: Vector3, yaw: float, radius: float = 1.05, roll: float = 0.66) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _arc_mesh(radius * 0.70, radius, deg_to_rad(56.0), 22)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.94, 0.98, 1.0, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var cam := mi.get_viewport().get_camera_3d() if mi.is_inside_tree() else null
	if cam != null:
		var cb := cam.global_transform.basis
		mi.global_transform = Transform3D(Basis(-cb.x, cb.z, cb.y), pos)
		# 绕屏幕法线转：月牙鼓出方向从正下转向右下（刀往角色左前方扫出去），再稍微歪一点带斜劈的倾斜感
		mi.rotate_object_local(Vector3(0.0, 1.0, 0.0), roll)
		mi.rotate_object_local(Vector3(0.0, 0.0, 1.0), 0.22 if absf(roll) > 0.2 else 0.0)
	else:
		mi.rotation = Vector3(-PI * 0.5 - 0.30, yaw, 0.20)
	mi.scale = Vector3(0.78, 0.86, 1.0)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.08, 1.06, 1.0), 0.11)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.12)
	tw.chain().tween_callback(mi.queue_free)


static func _arc_mesh(r_in: float, r_out: float, half_arc: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_in := Color(1.0, 0.95, 0.80, 0.90)
	var c_mid := Color(1.0, 0.90, 0.68, 0.32)
	var c_out := Color(1.0, 0.85, 0.60, 0.0)
	var r_mid := lerpf(r_in, r_out, 0.55)
	for i in segs:
		var a0 := -half_arc + 2.0 * half_arc * float(i) / float(segs)
		var a1 := -half_arc + 2.0 * half_arc * float(i + 1) / float(segs)
		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))
		# 内圈 → 中圈
		_arc_tri(st, d0 * r_in, d1 * r_in, d0 * r_mid, c_in, c_in, c_mid)
		_arc_tri(st, d1 * r_in, d1 * r_mid, d0 * r_mid, c_in, c_mid, c_mid)
		# 中圈 → 外圈（淡出）
		_arc_tri(st, d0 * r_mid, d1 * r_mid, d0 * r_out, c_mid, c_mid, c_out)
		_arc_tri(st, d1 * r_mid, d1 * r_out, d0 * r_out, c_mid, c_out, c_out)
	st.generate_normals()
	return st.commit()


static func _arc_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca); st.add_vertex(a)
	st.set_color(cb); st.add_vertex(b)
	st.set_color(cc); st.add_vertex(c)


# —— 大块碎片（矿石崩裂）：几块多面体石块带旋转地飞散、落地即缩没 ——
static func spawn_debris(parent: Node3D, pos: Vector3, col: Color, count: int = 6, size: float = 0.22, speed: float = 4.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = faceted_sphere(size * _rng.randf_range(0.6, 1.05), 5, 3, 0.3)
		var m := StandardMaterial3D.new()
		m.albedo_color = col.darkened(_rng.randf_range(0.0, 0.18))
		m.roughness = 0.98
		m.vertex_color_use_as_albedo = true
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		var a := _rng.randf_range(0.0, TAU)
		var sp := speed * _rng.randf_range(0.55, 1.15)
		var v := Vector3(cos(a) * sp, _rng.randf_range(2.6, 4.6), sin(a) * sp)
		var p0 := pos + Vector3(cos(a) * 0.15, _rng.randf_range(-0.1, 0.25), sin(a) * 0.15)
		var dur := _rng.randf_range(0.55, 0.8)
		var spin := Vector3(_rng.randf_range(-7.0, 7.0), _rng.randf_range(-7.0, 7.0), _rng.randf_range(-7.0, 7.0))
		var r0 := mi.rotation
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_method(func(k: float):
			var g := 11.0
			var p := p0 + v * (dur * k)
			p.y = maxf(0.05, p0.y + v.y * (dur * k) - 0.5 * g * pow(dur * k, 2.0))
			mi.global_position = p
		, 0.0, 1.0, dur)
		tw.tween_property(mi, "rotation", r0 + spin * dur, dur)
		tw.chain().tween_interval(0.05)
		tw.chain().tween_property(mi, "scale", Vector3.ONE * 0.01, 0.18)
		tw.chain().tween_callback(mi.queue_free)


# —— 掉落物（木材 / 石头 / 稀有矿）：先从目标处弹出到地面，停一下再飞向角色，到达时回调（入包+飘字） ——
static func spawn_pickup(parent: Node3D, from: Vector3, target: Node3D, kind: String, delay: float, on_arrive: Callable) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.92
	if kind == "wood":
		var bm := BoxMesh.new()
		bm.size = Vector3(0.34, 0.10, 0.10)
		mi.mesh = bm
		mat.albedo_color = Color(0.52, 0.36, 0.20)
	elif kind == "crystal":
		var pm := PrismMesh.new()
		pm.size = Vector3(0.16, 0.24, 0.14)
		mi.mesh = pm
		mat.albedo_color = Color(0.50, 0.86, 0.95)
		mat.emission_enabled = true
		mat.emission = Color(0.30, 0.72, 0.90)
		mat.emission_energy_multiplier = 1.4
		mat.roughness = 0.35
	elif kind == "cloth":
		var cm := BoxMesh.new()
		cm.size = Vector3(0.28, 0.11, 0.23)
		mi.mesh = cm
		mat.albedo_color = Color(0.56, 0.60, 0.38)
	elif kind == "parts":
		var pm2 := BoxMesh.new()
		pm2.size = Vector3(0.24, 0.15, 0.19)
		mi.mesh = pm2
		mat.albedo_color = Color(0.62, 0.66, 0.70)
		mat.metallic = 0.65
		mat.roughness = 0.38
	elif kind == "bandage":
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.27, 0.13, 0.19)
		mi.mesh = bm2
		mat.albedo_color = Color(0.94, 0.95, 0.91)
		mat.emission_enabled = true
		mat.emission = Color(0.55, 0.95, 0.62)
		mat.emission_energy_multiplier = 0.35
	elif kind == "food":
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.09
		cyl.bottom_radius = 0.09
		cyl.height = 0.19
		mi.mesh = cyl
		mat.albedo_color = Color(0.86, 0.62, 0.26)
		mat.metallic = 0.45
		mat.roughness = 0.42
	else:
		mi.mesh = faceted_sphere(0.12, 5, 3, 0.28)
		mat.albedo_color = Color(0.56, 0.56, 0.54)
		mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = from
	mi.rotation = Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.6, 0.6))
	var ang := _rng.randf_range(0.0, TAU)
	var rr := _rng.randf_range(0.40, 0.95)
	var land := Vector3(from.x + cos(ang) * rr, 0.14, from.z + sin(ang) * rr)
	var tw := mi.create_tween()
	# 弹出（抛物线到落点）
	tw.tween_method(func(k: float):
		var p := from.lerp(land, k)
		p.y = lerpf(from.y, land.y, k) + sin(k * PI) * 0.55
		mi.global_position = p
		mi.rotation.x += 0.22
	, 0.0, 1.0, 0.36).set_delay(delay)
	tw.tween_interval(0.16)
	# 飞向角色（被拾取）
	tw.tween_method(func(k: float):
		var dst := land
		if target != null and is_instance_valid(target):
			dst = target.global_position + Vector3(0.0, 1.0, 0.0)
		var p2 := land.lerp(dst, k)
		p2.y += sin(k * PI) * 0.30
		mi.global_position = p2
		mi.scale = Vector3.ONE * (1.0 - 0.55 * k)
	, 0.0, 1.0, 0.24)
	tw.tween_callback(func():
		if on_arrive.is_valid():
			on_arrive.call()
		mi.queue_free())


# —— 3D 飘字（伤害数字 / 拾取提示）——
static func spawn_number(parent: Node3D, pos: Vector3, text: String, col: Color = Color(1.0, 0.93, 0.55), font: Font = null, fsize: int = 64) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = fsize
	l.pixel_size = 0.0055
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	l.no_depth_test = true
	l.shaded = false
	l.double_sided = true
	if font != null:
		l.font = font
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", pos + Vector3(0.0, 1.15, 0.0), 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.45)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.35).set_delay(0.45)
	tw.chain().tween_callback(l.queue_free)