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