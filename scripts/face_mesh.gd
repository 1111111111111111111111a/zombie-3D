extends RefCounted
## 主角头部程序化建模（v0.16 重做，按「面部建模要求」）：
## 1) 先搭颅骨与主要块面：下颌→下巴→嘴→鼻底→眼眶→眉弓→额头→顶，按椭圆截面一圈圈放样成四边面网格（额头/脸颊/下巴/侧面块面）。
## 2) 再把眼眶区、嘴部区的网格块整块替换成「同心环线」：眼眶 3 圈环线（外眼眶→眼睑→睑缘，中间留眼洞给眼球），
##    嘴部 4 圈环线（唇外→唇峰→唇缝→唇内）+ 口腔底，全部四边面，嘴角和内眼角都是四边面转角、没有极点；
##    CC 细分后依然全是四边面，主要形变区没有三角面（唯一三角扇在口腔内部的暗腔底，看不见也不形变）。
## 3) 块面比例（设定图口径）：眼窝内凹、眉弓明确、鼻梁宽约内眼角间距的一半（整体鼻孔底宽≈内眼角间距）、下唇略厚于上唇。
## 4) 最后两级 Catmull-Clark 细分 + 平滑法线（细节）。
##    v0.36 P0 修复：环线内环与口腔底也走同一 _sculpt 位移场，消除区块边界 4~26mm 的雕刻落差（脸部横带）。

const ROWS := [
	# [y, rx(半宽), rz(半深), cz(截面中心z)]   y 从下巴底到头顶；正脸在 -z；眼线在 0.1935，下半脸压缩成鹅蛋比例
	[0.047, 0.050, 0.045, -0.045],   # 0 下巴底
	[0.071, 0.078, 0.082, -0.030],   # 1 下巴
	[0.099, 0.089, 0.096, -0.012],   # 2 下唇外
	[0.109, 0.094, 0.098, -0.012],   # 3 下唇峰
	[0.118, 0.099, 0.098, -0.012],   # 4 唇缝
	[0.126, 0.103, 0.098, -0.012],   # 5 上唇峰
	[0.136, 0.107, 0.097, -0.012],   # 6 上唇外
	[0.152, 0.109, 0.098, -0.012],   # 7 鼻孔底
	[0.160, 0.112, 0.102, -0.012],   # 8 鼻底—鼻尖间
	[0.165, 0.114, 0.103, -0.012],   # 9 鼻尖
	[0.172, 0.116, 0.102, -0.012],   # 10 鼻尖上
	[0.178, 0.122, 0.101, -0.012],   # 11 眼眶下
	[0.186, 0.125, 0.100, -0.012],   # 12 眼睑下
	[0.194, 0.128, 0.099, -0.012],   # 13 眼中心
	[0.203, 0.128, 0.098, -0.012],   # 14 眼睑上
	[0.222, 0.126, 0.098, -0.012],   # 15 眉弓
	[0.252, 0.119, 0.094, -0.012],   # 16 额头下
	[0.285, 0.111, 0.082, -0.012],   # 17 额头上
	[0.308, 0.085, 0.055, -0.012],   # 18 颅顶前
	[0.320, 0.040, 0.018, -0.012],   # 19 头顶
]

# 半侧经线（正面加密：鼻梁/眼周列距 ~8mm，后脑放稀）
const THETAS_DEG := [0.0, 6.0, 13.0, 20.0, 28.0, 36.0, 46.0, 58.0, 72.0, 88.0, 100.0, 122.0, 150.0, 180.0]

const CY := 0.1935
const EYE_CX := 0.0512
# 环线区块：cols/rows 围出的一块网格 → 同心环（眼眶 3 圈、嘴 3 圈）
# 环 = [hx, 上半高, 下半高, 相对脸面弧面的z偏移]；脸面弧面 z_flat(x)=ecz-erz*sqrt(1-(x/erx)^2)
const PATCHES := [
	# 眼眶块放大到 眉弓上沿—颧骨—鼻梁侧—太阳穴：块角的过渡极点全部落在额头/太阳穴/颧骨外沿，不在内眼角
	{"c0": 13, "c1": 18, "r0": 9, "r1": 16, "cx": EYE_CX, "cy": CY, "hx": 0.0374, "hyt": 0.0585, "hyb": 0.0285,
		"erx": 0.123, "erz": 0.099, "ecz": -0.012,
		"rings": [[0.0290, 0.0172, 0.0132, 0.0035], [0.0228, 0.0126, 0.0098, 0.0055], [0.0178, 0.0104, 0.0082, 0.0070]], "cap": null},
	{"c0": 6, "c1": 11, "r0": 9, "r1": 16, "cx": -EYE_CX, "cy": CY, "hx": 0.0374, "hyt": 0.0585, "hyb": 0.0285,
		"erx": 0.123, "erz": 0.099, "ecz": -0.012,
		"rings": [[0.0290, 0.0172, 0.0132, 0.0035], [0.0228, 0.0126, 0.0098, 0.0055], [0.0178, 0.0104, 0.0082, 0.0070]], "cap": null},
	# 嘴部块放大到 下颌—脸颊—鼻底：块角过渡极点落在下颌/鼻侧脸颊，不在嘴角
	{"c0": 6, "c1": 18, "r0": 1, "r1": 7, "cx": 0.0, "cy": 0.1175, "hx": 0.0712, "hyt": 0.0345, "hyb": 0.0465,
		"erx": 0.099, "erz": 0.098, "ecz": -0.012,
		# 唇外 → 唇峰（下唇比上唇厚 0.0026）→ 唇缝/唇内（细缝）
		"rings": [[0.0350, 0.0155, 0.0165, -0.0005], [0.0295, 0.0082, 0.0108, -0.0070], [0.0275, 0.0010, 0.0010, 0.0008]],
		"cap": Vector3(0.0, 0.1175, -0.100)},
]

static var last_verts: Array = []
static var last_faces: Array = []

static func _ekey(a: int, b: int) -> int:
	return a * 100003 + b if a < b else b * 100003 + a

# 块面雕刻（在主块面对应点上做：鼻梁+鼻头、眉弓、颧骨、下巴、太阳穴）
static func _sculpt(p: Vector3) -> Vector3:
	var ax := absf(p.x)
	var y := p.y
	var z := p.z
	# 鼻：鼻梁半宽 0.016（鼻梁宽≈内眼角间距 0.063 的一半），鼻头更宽一点；鼻根不顶到眉心
	if ax < 0.050 and y > 0.140 and y < 0.238:
		var w_tip := 1.0 - smoothstep(0.016, 0.044, ax)
		var w_bridge := 1.0 - smoothstep(0.008, 0.026, ax)
		var tip := exp(-pow((y - 0.164) / 0.014, 2.0))
		var bridge := exp(-pow((y - 0.196) / 0.024, 2.0))
		z -= (0.0235 * tip * w_tip + 0.0125 * bridge * w_bridge) * (1.0 - smoothstep(0.214, 0.234, y))
	# 鼻翼（鼻孔两侧的肉）
	if ax > 0.008 and ax < 0.040 and y > 0.144 and y < 0.172:
		var wing := exp(-pow((y - 0.157) / 0.0065, 2.0)) * exp(-pow((ax - 0.0205) / 0.0078, 2.0))
		z -= 0.0065 * wing
	# 脸颊饱满（年轻脸，不凹陷）
	if ax > 0.025 and ax < 0.100 and y > 0.118 and y < 0.190:
		var wf := exp(-pow((y - 0.150) / 0.017, 2.0)) * exp(-pow((ax - 0.062) / 0.024, 2.0))
		z -= 0.0048 * wf
	# 眉弓：一条明确向前的一道
	if y > 0.198 and y < 0.244 and ax > 0.002 and ax < 0.102:
		var wy := exp(-pow((y - 0.2215) / 0.0085, 2.0))
		var wx := smoothstep(0.002, 0.020, ax) * (1.0 - smoothstep(0.070, 0.100, ax))
		z -= 0.0050 * wy * wx
	# 颧骨
	if y > 0.140 and y < 0.196 and ax > 0.040:
		var wc := exp(-pow((y - 0.170) / 0.014, 2.0)) * exp(-pow((ax - 0.088) / 0.018, 2.0))
		z -= 0.0040 * wc
	# 下巴
	if y < 0.095 and ax < 0.052:
		var wk := exp(-pow((y - 0.075) / 0.013, 2.0)) * (1.0 - smoothstep(0.022, 0.052, ax))
		z -= 0.0030 * wk
	return Vector3(p.x, y, z)

static func build_head() -> Dictionary:
	var nt := THETAS_DEG.size()
	var cols: Array = []
	for i in range(nt - 2, 0, -1):
		cols.append(-deg_to_rad(float(THETAS_DEG[i])))
	for i in nt:
		cols.append(deg_to_rad(float(THETAS_DEG[i])))
	var nc := cols.size()      # 22 列
	var nr := ROWS.size()      # 18 行
	var c_mid := nt - 2        # 0° 那列

	var verts: Array = []
	for j in nr:
		var row: Array = ROWS[j]
		for i in nc:
			var th: float = cols[i]
			var p := Vector3(float(row[1]) * sin(th), float(row[0]), float(row[3]) - float(row[2]) * cos(th))
			verts.append(_sculpt(p))

	var faces: Array = []
	for j in nr - 1:
		for i in nc - 1:
			var in_block := false
			for pt in PATCHES:
				if i >= int(pt["c0"]) and i < int(pt["c1"]) and j >= int(pt["r0"]) and j < int(pt["r1"]):
					in_block = true
					break
			if in_block:
				continue
			_add_quad(verts, faces, [j * nc + i, j * nc + i + 1, (j + 1) * nc + i + 1, (j + 1) * nc + i])

	# 洞/口腔底（单独深色）
	var mouth_cavity: Array = []

	# 区块 → 同心环线
	for pt in PATCHES:
		var c0: int = int(pt["c0"])
		var c1: int = int(pt["c1"])
		var r0: int = int(pt["r0"])
		var r1: int = int(pt["r1"])
		var loop: Array = []
		for c in range(c0, c1 + 1):
			loop.append(r0 * nc + c)
		for r in range(r0 + 1, r1 + 1):
			loop.append(r * nc + c1)
		for c in range(c1 - 1, c0 - 1, -1):
			loop.append(r1 * nc + c)
		for r in range(r1 - 1, r0, -1):
			loop.append(r * nc + c0)
		var cx := float(pt["cx"])
		var cy := float(pt["cy"])
		var hx := float(pt["hx"])
		var hyt := float(pt["hyt"])
		var hyb := float(pt["hyb"])
		var erx := float(pt["erx"])
		var erz := float(pt["erz"])
		var ecz := float(pt["ecz"])
		var prev: Array = loop
		for ring in pt["rings"]:
			var rhx: float = float(ring[0])
			var rhyt: float = float(ring[1])
			var rhyb: float = float(ring[2])
			var rz: float = float(ring[3])
			var cur: Array = []
			for vi in loop:
				var p: Vector3 = verts[vi]
				var dirx := (p.x - cx) / hx
				var diry := (p.y - cy) / (hyt if p.y > cy else hyb)
				# 矩形 → 卵圆：角点收回圆上，边线略内收（嘴唇/眼眶是卵圆环线，不是方框）
				var dl := sqrt(dirx * dirx + diry * diry)
				if dl > 1.0:
					dirx /= dl
					diry /= dl
				var hy := rhyt if p.y > cy else rhyb
				var nx := cx + dirx * rhx
				var q := clampf(nx / erx, -0.999, 0.999)
				var zf := ecz - erz * sqrt(1.0 - q * q)
				var np := _sculpt(Vector3(nx, cy + diry * hy, zf + rz))
				cur.append(verts.size())
				verts.append(np)
			for k in prev.size():
				var k2 := (k + 1) % prev.size()
				_add_quad(verts, faces, [prev[k], prev[k2], cur[k2], cur[k]])
			prev = cur
		if pt["cap"] != null:
			var ci := verts.size()
			verts.append(_sculpt(pt["cap"]))
			for k in prev.size():
				var k2 := (k + 1) % prev.size()
				mouth_cavity.append([prev[k], prev[k2], ci])

	# 两级 Catmull-Clark 细分（先块面后细节：细分后仍是全四边面）
	var res: Array = _cc(verts, faces)
	res = _cc(res[0], res[1])
	last_verts = res[0]
	last_faces = res[1]
	var skin := _to_mesh(res[0], res[1])
	var cav := _to_mesh_tris(verts, mouth_cavity)
	return {"skin": skin, "mouth": cav}

static func _add_quad(verts: Array, faces: Array, q: Array) -> void:
	# 自动朝外：法线要和「向外」一致（以头心为参考）
	var a: Vector3 = verts[q[0]]
	var b: Vector3 = verts[q[1]]
	var c: Vector3 = verts[q[2]]
	var d: Vector3 = verts[q[3]]
	var n := (b - a).cross(d - a) + (c - b).cross(d - b)
	var ctr := (a + b + c + d) * 0.25
	if n.dot(ctr - Vector3(0.0, 0.170, 0.0)) < 0.0:
		q = [q[3], q[2], q[1], q[0]]
	faces.append(q)

static func _cc(verts: Array, faces: Array) -> Array:
	var nv := verts.size()
	var fpts: Array = []
	var vfaces: Array = []
	vfaces.resize(nv)
	for i in nv:
		vfaces[i] = []
	var edges := {}
	var vedges: Array = []
	vedges.resize(nv)
	for i in nv:
		vedges[i] = []
	for fi in faces.size():
		var f: Array = faces[fi]
		var c := Vector3.ZERO
		for vi in f:
			c += verts[vi]
		fpts.append(c / float(f.size()))
		var n := f.size()
		for k in n:
			var a: int = f[k]
			var b: int = f[(k + 1) % n]
			vfaces[a].append(fi)
			var key := _ekey(a, b)
			if not edges.has(key):
				edges[key] = [a, b, []]
				vedges[a].append(key)
				vedges[b].append(key)
			edges[key][2].append(fi)
	var new_verts: Array = []
	for i in nv:
		new_verts.append(verts[i])
	var ept := {}
	for key in edges:
		var e: Array = edges[key]
		var a: int = e[0]
		var b: int = e[1]
		var fs: Array = e[2]
		var p: Vector3
		if fs.size() == 2:
			p = (verts[a] + verts[b] + fpts[fs[0]] + fpts[fs[1]]) * 0.25
		else:
			p = (verts[a] + verts[b]) * 0.5
		ept[key] = new_verts.size()
		new_verts.append(p)
	var fbase := new_verts.size()
	for fi in fpts.size():
		new_verts.append(fpts[fi])
	# 顶点位置
	for v in nv:
		var fs: Array = vfaces[v]
		if fs.is_empty():
			continue
		var P: Vector3 = verts[v]
		var bnd: Array = []
		for key in vedges[v]:
			if edges[key][2].size() == 1:
				var e: Array = edges[key]
				bnd.append(verts[e[1]] if e[0] == v else verts[e[0]])
		if bnd.size() >= 2:
			new_verts[v] = P * 0.75 + (bnd[0] + bnd[1]) * 0.125
		else:
			var n := fs.size()
			var F := Vector3.ZERO
			for fi in fs:
				F += fpts[fi]
			F /= float(n)
			var R := Vector3.ZERO
			for key in vedges[v]:
				var e: Array = edges[key]
				R += (verts[e[0]] + verts[e[1]]) * 0.5
			R /= float(vedges[v].size())
			new_verts[v] = (F + R * 2.0 + P * float(n - 3)) / float(n)
	# 新面
	var new_faces: Array = []
	for fi in faces.size():
		var f: Array = faces[fi]
		var n := f.size()
		var fp := fbase + fi
		for k in n:
			var v0: int = f[k]
			var v1: int = f[(k + 1) % n]
			var vp: int = f[(k + n - 1) % n]
			new_faces.append([v0, ept[_ekey(v0, v1)], fp, ept[_ekey(vp, v0)]])
	return [new_verts, new_faces]

static func _compute_normals(verts: Array, tris: Array) -> Array:
	var nrm: Array = []
	nrm.resize(verts.size())
	for i in verts.size():
		nrm[i] = Vector3.ZERO
	for t in tris:
		var a: Vector3 = verts[t[0]]
		var b: Vector3 = verts[t[1]]
		var c: Vector3 = verts[t[2]]
		var n := (b - a).cross(c - a)
		nrm[t[0]] += n
		nrm[t[1]] += n
		nrm[t[2]] += n
	for i in verts.size():
		var v: Vector3 = nrm[i]
		nrm[i] = v.normalized() if v.length() > 1e-12 else Vector3.UP
	return nrm

static func _to_mesh(verts: Array, faces: Array) -> ArrayMesh:
	var tris: Array = []
	for f in faces:
		tris.append([f[0], f[1], f[2]])
		tris.append([f[0], f[2], f[3]])
	return _to_mesh_tris(verts, tris)

static func _to_mesh_tris(verts: Array, tris: Array) -> ArrayMesh:
	var nrm := _compute_normals(verts, tris)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var pv := PackedVector3Array()
	pv.resize(verts.size())
	for i in verts.size():
		pv[i] = verts[i]
	var pn := PackedVector3Array()
	pn.resize(verts.size())
	for i in verts.size():
		pn[i] = nrm[i]
	var idx := PackedInt32Array()
	idx.resize(tris.size() * 3)
	# 法线按「逆时针朝外」算；Godot 正面是顺时针绕序，所以写索引时把 2/3 交换
	for i in tris.size():
		idx[i * 3] = tris[i][0]
		idx[i * 3 + 1] = tris[i][2]
		idx[i * 3 + 2] = tris[i][1]
	arr[Mesh.ARRAY_VERTEX] = pv
	arr[Mesh.ARRAY_NORMAL] = pn
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
