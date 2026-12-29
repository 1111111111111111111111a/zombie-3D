class_name ModelKit
extends RefCounted
## 低模建模小工具：只产出平直着色的 ArrayMesh（每种面独立法线 + 正确绕序）。
## 供 Humanoid 的程序化角色使用，不依赖外部模型资产。


## 倒角方盒：六个面 + 十二条棱的斜切面 + 八个角三角面。bevel = 0 时退化成普通方盒。
static func chamfer_box(size: Vector3, bevel: float = 0.03) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var b := clampf(bevel, 0.0, minf(hx, minf(hy, hz)) * 0.85)
	# 每个角三个顶点：A 贴在 X 面边缘、B 贴 Y 面边缘、C 贴 Z 面边缘
	var v := {}
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				v["%d,%d,%d" % [sx, sy, sz]] = [
					Vector3(sx * hx, sy * (hy - b), sz * (hz - b)),
					Vector3(sx * (hx - b), sy * hy, sz * (hz - b)),
					Vector3(sx * (hx - b), sy * (hy - b), sz * hz),
				]
	var z0 := Vector3.ZERO
	# 六个大面
	for sx in [-1, 1]:
		_quad(st, v["%d,-1,-1" % sx][0], v["%d,-1,1" % sx][0], v["%d,1,1" % sx][0], v["%d,1,-1" % sx][0], z0)
	for sy in [-1, 1]:
		_quad(st, v["-1,%d,-1" % sy][1], v["1,%d,-1" % sy][1], v["1,%d,1" % sy][1], v["-1,%d,1" % sy][1], z0)
	for sz in [-1, 1]:
		_quad(st, v["-1,-1,%d" % sz][2], v["1,-1,%d" % sz][2], v["1,1,%d" % sz][2], v["-1,1,%d" % sz][2], z0)
	# 十二条棱
	for sy in [-1, 1]:
		for sz in [-1, 1]:
			_quad(st, v["-1,%d,%d" % [sy, sz]][0], v["1,%d,%d" % [sy, sz]][0], v["1,%d,%d" % [sy, sz]][1], v["-1,%d,%d" % [sy, sz]][1], z0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_quad(st, v["%d,-1,%d" % [sx, sz]][1], v["%d,1,%d" % [sx, sz]][1], v["%d,1,%d" % [sx, sz]][2], v["%d,-1,%d" % [sx, sz]][2], z0)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			_quad(st, v["%d,%d,-1" % [sx, sy]][2], v["%d,%d,1" % [sx, sy]][2], v["%d,%d,1" % [sx, sy]][0], v["%d,%d,-1" % [sx, sy]][0], z0)
	# 八个角
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				var c: Array = v["%d,%d,%d" % [sx, sy, sz]]
				_tri(st, c[0], c[1], c[2], z0)
	return st.commit()


## 把 XY 平面上的多边形沿 Z 挤出成薄板（刀身、背板等），厚度 = thickness。
static func extrude_polygon(points: PackedVector2Array, thickness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cen2 := Vector2.ZERO
	for p in points:
		cen2 += p
	cen2 /= float(points.size())
	var cen := Vector3(cen2.x, cen2.y, 0.0)
	var t := thickness * 0.5
	var tris := Geometry2D.triangulate_polygon(points)
	for i in range(0, tris.size(), 3):
		var a := points[tris[i]]
		var b := points[tris[i + 1]]
		var c := points[tris[i + 2]]
		_tri(st, Vector3(a.x, a.y, -t), Vector3(b.x, b.y, -t), Vector3(c.x, c.y, -t), cen)
		_tri(st, Vector3(a.x, a.y, t), Vector3(b.x, b.y, t), Vector3(c.x, c.y, t), cen)
	var n := points.size()
	for i in n:
		var p0 := points[i]
		var p1 := points[(i + 1) % n]
		_quad(st, Vector3(p0.x, p0.y, -t), Vector3(p1.x, p1.y, -t), Vector3(p1.x, p1.y, t), Vector3(p0.x, p0.y, t), cen)
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3) -> void:
	_tri(st, a, b, c, center)
	_tri(st, a, c, d, center)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	# Godot 正面法线 = -(B-A)×(C-A)：叉积要朝内（正面才朝外），法线取反朝外。
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var cen := (a + b + c) / 3.0 - center
	if n.dot(cen) > 0.0:
		var tmp := b
		b = c
		c = tmp
	else:
		n = -n
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)

# ———————————————————— 平滑着色有机体（放样 / 椭球 / 圆头骨段）————————————————————
# 这些网格共享顶点 + 面积加权平滑法线，用来做连续的身体、四肢、头、靴子（不再是一块一块的方盒）。

## 沿 Y 轴放样：sections 从下到上，每项 Vector4(rx, rz, y, cz)；rx=rz=0 的截面是一个极点（尖端闭合）。
static func loft(sections: Array, segs: int = 14, cx: float = 0.0) -> ArrayMesh:
	var verts := PackedVector3Array()
	var rings: Array = []
	for sec in sections:
		var rx: float = sec.x
		var rz: float = sec.y
		var y: float = sec.z
		var cz: float = sec.w
		if rx < 0.0005 and rz < 0.0005:
			verts.append(Vector3(cx, y, cz))
			rings.append(PackedInt32Array([verts.size() - 1]))
		else:
			var ring := PackedInt32Array()
			for i in segs:
				var th := TAU * float(i) / float(segs)
				verts.append(Vector3(cx + rx * cos(th), y, cz + rz * sin(th)))
				ring.append(verts.size() - 1)
			rings.append(ring)
	var tris := PackedInt32Array()
	for k in rings.size() - 1:
		var a: PackedInt32Array = rings[k]
		var b: PackedInt32Array = rings[k + 1]
		var cy := 0.5 * (float(sections[k].z) + float(sections[k + 1].z))
		var cz := 0.5 * (float(sections[k].w) + float(sections[k + 1].w))
		var center := Vector3(0.0, cy, cz)
		for i in segs:
			var i2 := (i + 1) % segs
			if a.size() == 1 and b.size() == 1:
				continue
			elif a.size() == 1:
				_add_idx_tri(verts, tris, center, a[0], b[i], b[i2])
			elif b.size() == 1:
				_add_idx_tri(verts, tris, center, a[i], b[0], a[i2])
			else:
				_add_idx_tri(verts, tris, center, a[i], b[i], a[i2])
				_add_idx_tri(verts, tris, center, a[i2], b[i], b[i2])
	return _commit_smooth(verts, tris)


## 椭球：中心 center，三轴半径 (rx, ry, rz)
static func ellipsoid(rx: float, ry: float, rz: float, center: Vector3 = Vector3.ZERO, rings: int = 7, segs: int = 14) -> ArrayMesh:
	var secs: Array = []
	for k in rings + 1:
		var ph := -PI * 0.5 + PI * float(k) / float(rings)
		var f := cos(ph)
		var yy := center.y + ry * sin(ph)
		if k == 0 or k == rings or f < 0.02:
			secs.append(Vector4(0.0, 0.0, yy, center.z))
		else:
			secs.append(Vector4(rx * f, rz * f, yy, center.z))
	return loft(secs, segs, center.x)


## 圆头骨段：从 y=0 沿 -Y 到 y=-length，半径 r_top → r_bot，两端半球收口（做上臂/前臂/大腿/小腿）
static func bone(r_top: float, r_bot: float, length: float, segs: int = 12, round_top: bool = true, round_bot: bool = true) -> ArrayMesh:
	var secs: Array = []
	if round_top:
		secs.append(Vector4(0.0, 0.0, r_top * 0.55, 0.0))
		secs.append(Vector4(r_top * 0.80, r_top * 0.78, r_top * 0.42, 0.0))
	secs.append(Vector4(r_top, r_top * 0.95, 0.0, 0.0))
	var rm := (r_top + r_bot) * 0.5
	secs.append(Vector4(rm, rm * 0.95, -length * 0.5, 0.0))
	secs.append(Vector4(r_bot, r_bot * 0.95, -length, 0.0))
	if round_bot:
		secs.append(Vector4(r_bot * 0.80, r_bot * 0.76, -length - r_bot * 0.42, 0.0))
		secs.append(Vector4(0.0, 0.0, -length - r_bot * 0.55, 0.0))
	return loft(secs, segs)


static func _add_idx_tri(verts: PackedVector3Array, tris: PackedInt32Array, center: Vector3, i0: int, i1: int, i2: int) -> void:
	var a := verts[i0]
	var b := verts[i1]
	var c := verts[i2]
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return
	var cen := (a + b + c) / 3.0 - center
	if n.dot(cen) > 0.0:
		# 叉积朝外 → 换绕序（正面朝外）
		tris.append(i0)
		tris.append(i2)
		tris.append(i1)
	else:
		tris.append(i0)
		tris.append(i1)
		tris.append(i2)


static func _commit_smooth(verts: PackedVector3Array, tris: PackedInt32Array) -> ArrayMesh:
	var nrm: Array = []
	nrm.resize(verts.size())
	nrm.fill(Vector3.ZERO)
	for t in range(0, tris.size(), 3):
		var a := verts[tris[t]]
		var b := verts[tris[t + 1]]
		var c := verts[tris[t + 2]]
		# 正面法线 = -(B-A)×(C-A)
		var n := (c - a).cross(b - a)
		nrm[tris[t]] += n
		nrm[tris[t + 1]] += n
		nrm[tris[t + 2]] += n
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		var nn: Vector3 = nrm[i]
		if nn.length_squared() < 1e-12:
			nn = Vector3.UP
		else:
			nn = nn.normalized()
		st.set_normal(nn)
		st.add_vertex(verts[i])
	for idx in tris:
		st.add_index(idx)
	return st.commit()
