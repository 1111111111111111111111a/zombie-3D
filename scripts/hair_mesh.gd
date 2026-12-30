extends RefCounted
## HairMesh：程序化 3D 头发几何（v0.17）
## - flow()/flow_card()：所有发束从同一个发旋点出发，沿头皮穹顶（椭圆壳）扫向目标方向，
##   可加侧向弯（swirl）、离头皮高度（lift）、发梢翘起（tip_lift）与发梢垂落（hang）
## - tress()：闭合发束体（8 边透镜截面，根粗梢尖，顶点色 发根暗 → 发梢亮）
## - card()：发片（带状面，UV v=根→梢，配 alpha clip 贴图，双层交叉时可当一缕）
## 坐标：head 局部系，正脸 -z，+x 为角色自身右侧；角度 th：0 正前、+PI/2 他右、PI 后。

const C := Vector3(0.0, 0.214, -0.002)     # 头发穹顶中心
const R := Vector3(0.138, 0.128, 0.121)    # 穹顶半径（比颅骨略大一圈 = 头发厚度）
const WHORL_TH := 0.42                     # 发旋方位：头顶偏他右前
const WHORL_PSI := 0.10                    # 发旋离顶点的角距（很小 → 就在头顶偏右一点）


static func dome(th: float, psi: float, lift: float = 0.0) -> Vector3:
	return C + Vector3((R.x + lift) * sin(psi) * sin(th), (R.y + lift) * cos(psi), -(R.z + lift) * sin(psi) * cos(th))


## 发束/发片路径：从发旋 (th0, WHORL_PSI) 扫到 (th1, psi1)
static func flow(th0: float, th1: float, psi1: float, swirl: float = 0.0, lift: float = 0.010,
		tip_lift: float = 0.010, hang: float = 0.0, n: int = 9, psi0: float = WHORL_PSI) -> Array:
	var pts: Array = []
	for i in range(n + 1):
		var t := float(i) / float(n)
		# 方位角：一离开发旋就迅速拐进自己的"车道"（e 前快后缓），之后基本沿径向扫出去；psi 匀速向外
		# 发旋处快速分出方向（t<=0.28 就拐进自己的方位车道，像真实发旋一样向四面八方放射），
		# 之后沿径向扫出去 —— 这样中圈不留扇形空洞
		var e := smoothstep(0.0, 0.16, t)
		var th := lerpf(th0, th1, e) + swirl * pow(t, 1.4)
		var psi := lerpf(psi0, psi1, pow(t, 1.10))
		# 发束中段微微鼓起（不贴死头皮），发梢翘起/垂落
		var lf := lift + 0.0035 * sin(PI * t) + tip_lift * smoothstep(0.58, 1.0, t)
		var p := dome(th, psi, lf)
		if hang != 0.0:
			p += Vector3(0.0, -hang * pow(t, 2.3), 0.0)
		pts.append(p)
	return pts


## 给路径每个点算局部标架：T 切线、N 朝外（头皮法向）、B 侧向
static func frames(path: Array) -> Array:
	var n := path.size()
	var out: Array = []
	for i in range(n):
		var p: Vector3 = path[i]
		var a: Vector3 = path[maxi(i - 1, 0)]
		var b: Vector3 = path[mini(i + 1, n - 1)]
		var t := (b - a)
		if t.length_squared() < 1e-10:
			t = Vector3(0.0, -1.0, 0.0)
		t = t.normalized()
		var rad := (p - C)
		if rad.length_squared() < 1e-8:
			rad = Vector3(0.0, 1.0, 0.0)
		rad = rad.normalized()
		var nn := rad - t * rad.dot(t)
		if nn.length_squared() < 1e-6:
			nn = Vector3(0.0, 1.0, 0.0) - t * t.y
			if nn.length_squared() < 1e-6:
				nn = Vector3(1.0, 0.0, 0.0)
		nn = nn.normalized()
		var bb := t.cross(nn).normalized()
		out.append([t, nn, bb])
	return out


# 透镜截面 8 个采样（b 沿侧向，n 沿朝外法向）
const LENS := [
	Vector2(0.0, 1.0), Vector2(0.40, 0.82), Vector2(0.80, 0.42), Vector2(1.0, 0.02),
	Vector2(0.86, -0.26), Vector2(0.46, -0.48), Vector2(0.0, -0.56), Vector2(-0.46, -0.48),
	Vector2(-0.86, -0.26), Vector2(-1.0, 0.02), Vector2(-0.80, 0.42), Vector2(-0.40, 0.82),
]


static func _width_factor(t: float) -> float:
	# v0.43 头发重做：根 0.72（根部更饱满）→ 中段 1.0 → 发梢收窄但保留 14% 宽度（叶片式发束，不再收成细针尖）
	var root := lerpf(0.72, 1.0, smoothstep(0.0, 0.26, t))
	var tip := pow(1.0 - smoothstep(0.46, 1.0, t), 1.0) * 0.86 + 0.14
	return root * tip


## 闭合发束体：path 顶点为 head 局部（会被减去 path[0] 归到发束根部枢轴）
static func tress(path: Array, w: float, thick: float, root_col: Color, tip_col: Color, twist: float = 0.0) -> ArrayMesh:
	var n := path.size()
	var fr := frames(path)
	var root: Vector3 = path[0]
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms_tmp: Array = []
	var uvs := PackedVector2Array()
	var tri_ccw: Array = []      # 每个三角形：顶点索引 + 该面的朝外方向
	var ring_n := LENS.size()
	# 环顶点
	for i in range(n):
		var t := float(i) / float(n - 1)
		var p: Vector3 = path[i] - root
		var T: Vector3 = fr[i][0]
		var N: Vector3 = fr[i][1]
		var B: Vector3 = fr[i][2]
		if twist != 0.0:
			var a := twist * t
			var nb := B * cos(a) + N * sin(a)
			N = N * cos(a) - B * sin(a)
			B = nb
		var wf := _width_factor(t) * w
		var tf := thick * lerpf(0.80, 1.0, smoothstep(0.0, 0.30, t)) * (1.0 - 0.78 * smoothstep(0.48, 1.0, t))
		var c := root_col.lerp(tip_col, smoothstep(0.02, 0.95, t))
		for k in range(ring_n):
			var l: Vector2 = LENS[k]
			var off := B * (l.x * wf) + N * (l.y * tf)
			verts.append(p + off)
			cols.append(c)
			norms_tmp.append((off).normalized() if off.length_squared() > 1e-12 else N)
			uvs.append(Vector2(float(k) / float(ring_n), t))
	# 发根/发梢尖点
	var tip_T: Vector3 = fr[n - 1][0]
	var tip_p: Vector3 = path[n - 1] - root + tip_T * 0.006 * maxf(w / 0.03, 0.45)
	var tip_i := verts.size()
	verts.append(tip_p)
	cols.append(tip_col)
	norms_tmp.append(tip_T)
	uvs.append(Vector2(0.5, 1.0))
	var root_T: Vector3 = fr[0][0]
	var root_i := verts.size()
	verts.append(-root_T * 0.012)
	cols.append(root_col)
	norms_tmp.append(-root_T)
	uvs.append(Vector2(0.5, 0.0))
	# 面
	for i in range(n - 1):
		var a0 := i * ring_n
		var b0 := (i + 1) * ring_n
		for k in range(ring_n):
			var k2 := (k + 1) % ring_n
			_add_quad(tri_ccw, a0 + k, a0 + k2, b0 + k2, b0 + k, norms_tmp)
	# 尖点扇形
	for k in range(ring_n):
		var k2 := (k + 1) % ring_n
		_add_tri(tri_ccw, (n - 1) * ring_n + k, (n - 1) * ring_n + k2, tip_i, norms_tmp)
		_add_tri(tri_ccw, k2, k, root_i, norms_tmp)
	orient(tri_ccw, verts)
	# 平滑法线（按 CCW 法线累加）
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t3 in tri_ccw:
		var ia: int = t3[0]
		var ib: int = t3[1]
		var ic: int = t3[2]
		var fn := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		normals[ia] += fn
		normals[ib] += fn
		normals[ic] += fn
	var tangents := PackedFloat32Array()
	tangents.resize(verts.size() * 4)
	for i in range(verts.size()):
		var nn := normals[i]
		normals[i] = nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP
	# 切线 = 沿发束流向（高光/各向异性沿发丝走向）
	var ring_total := n * ring_n
	for i in range(ring_total):
		var row := i / ring_n
		var T2: Vector3 = fr[row][0]
		tangents[i * 4 + 0] = T2.x
		tangents[i * 4 + 1] = T2.y
		tangents[i * 4 + 2] = T2.z
		tangents[i * 4 + 3] = 1.0
	tangents[tip_i * 4 + 0] = tip_T.x
	tangents[tip_i * 4 + 1] = tip_T.y
	tangents[tip_i * 4 + 2] = tip_T.z
	tangents[tip_i * 4 + 3] = 1.0
	tangents[root_i * 4 + 0] = root_T.x
	tangents[root_i * 4 + 1] = root_T.y
	tangents[root_i * 4 + 2] = root_T.z
	tangents[root_i * 4 + 3] = 1.0
	# 写索引（Godot 正面顺时针 → 与 CCW 外法线相反）
	var idx := PackedInt32Array()
	idx.resize(tri_ccw.size() * 3)
	for i in range(tri_ccw.size()):
		var t3: Array = tri_ccw[i]
		idx[i * 3 + 0] = t3[0]
		idx[i * 3 + 1] = t3[2]
		idx[i * 3 + 2] = t3[1]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TANGENT] = tangents
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## 发片：带状面（根宽→中段略宽→梢收窄），UV v 0=根 1=梢，配 alpha clip 头发贴图
static func card(path: Array, w: float, roll: float = 0.0) -> ArrayMesh:
	var n := path.size()
	var fr := frames(path)
	var root: Vector3 = path[0]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in range(n):
		var t := float(i) / float(n - 1)
		var p: Vector3 = path[i] - root
		var T: Vector3 = fr[i][0]
		var N: Vector3 = fr[i][1]
		var B: Vector3 = fr[i][2]
		if roll != 0.0:
			var ra := roll * t
			var nb := B * cos(ra) + N * sin(ra)
			N = N * cos(ra) - B * sin(ra)
			B = nb
		var wf: float = w * (0.72 + 0.28 * smoothstep(0.0, 0.4, t)) * (1.0 - 0.45 * smoothstep(0.55, 1.0, t))
		# 微微拱起的发片（中间外鼓，不像平纸）
		var arch := N * (0.0022 * smoothstep(0.0, 0.5, t))
		for s in [1.0, 0.0, -1.0]:
			if s == 0.0:
				verts.append(p + arch)
			else:
				verts.append(p + B * (s * wf) + arch * 0.35)
			normals.append(N)
			tangents.append(T.x)
			tangents.append(T.y)
			tangents.append(T.z)
			tangents.append(1.0)
			# v 从 0.12 起采样：跳过贴图最上端发根聚拢的暗块，发片只显示分缕的发丝段
			uvs.append(Vector2(s * 0.5 + 0.5, lerpf(0.12, 1.0, t)))
	# 索引：相邻两排三列连成 4 个四边形（每排 3 顶点：+B / 中脊 / -B）
	for i in range(n - 1):
		for j in range(2):
			var a := i * 3 + j
			var b := i * 3 + j + 1
			var c := (i + 1) * 3 + j + 1
			var d := (i + 1) * 3 + j
			# (a,b,c) 的 CCW 法线为 -N → 对 Godot 顺时针约定而言其正面即朝 +N，直接写入
			idx.append_array(PackedInt32Array([a, b, c, a, c, d]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TANGENT] = tangents
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _add_tri(out: Array, a: int, b: int, c: int, hints: Array) -> void:
	var ha: Vector3 = hints[a]
	var hb: Vector3 = hints[b]
	var hc: Vector3 = hints[c]
	var hint := ha + hb + hc
	if hint.length_squared() < 1e-12:
		hint = ha
	out.append([a, b, c, hint])


static func _add_quad(out: Array, a: int, b: int, c: int, d: int, hints: Array) -> void:
	_add_tri(out, a, b, c, hints)
	_add_tri(out, a, c, d, hints)


static func orient(tris: Array, verts: PackedVector3Array) -> void:
	# 让每个三角形的 CCW 法线 (b-a)x(c-a) 与外向提示同向
	for t3 in tris:
		var a: Vector3 = verts[t3[0]]
		var b: Vector3 = verts[t3[1]]
		var c: Vector3 = verts[t3[2]]
		var fn := (b - a).cross(c - a)
		if fn.dot(t3[3]) < 0.0:
			var tmp: int = t3[1]
			t3[1] = t3[2]
			t3[2] = tmp

## 基底发壳：贴着穹顶的一整片（顶 + 两鬓 + 后脑到底），正面按发际线开"脸窗"露额头。
## 顶点色 发根暗→顶略亮；始终位于发束/发片内侧，只负责遮挡头皮与缝隙。
static func _hairline(psi_abs: float) -> float:
	# 以方位角的绝对值（0=正前，π=正后）给出发际线的 psi 上限
	var a := absf(psi_abs)
	if a < 1.20:
		return 0.96
	if a < 1.55:
		return lerpf(0.96, 1.82, smoothstep(1.20, 1.55, a))
	if a < 2.55:
		return 1.82
	return lerpf(1.82, 2.05, smoothstep(2.55, 3.14, a))


static func shell(n_th: int = 28, n_psi: int = 9, root_col: Color = Color(0.14, 0.105, 0.082)) -> ArrayMesh:
	var top_col := Color(0.290, 0.222, 0.168)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in range(n_th):
		var th := -PI + 2.0 * PI * float(i) / float(n_th)
		var pmax := _hairline(th)
		for j in range(n_psi):
			var u := float(j) / float(n_psi - 1)     # 0=顶心 → 1=发际线/下缘
			var psi := pmax * u
			verts.append(dome(th, psi, 0.0))
			var c := top_col.lerp(root_col, smoothstep(0.55, 0.98, u) * 0.60)
			cols.append(c)
	var tris: Array = []
	for i in range(n_th):
		var i2 := (i + 1) % n_th
		for j in range(n_psi - 1):
			var a := i * n_psi + j
			var b := i2 * n_psi + j
			var c2 := i2 * n_psi + j + 1
			var d := i * n_psi + j + 1
			tris.append([a, d, c2])
			tris.append([a, c2, b])
	# 绕序：Godot 以顺时针为正面 → 让三角形从外侧看是顺时针（外法向为 (c-a)×(b-a) 方向）
	for t3 in tris:
		var ia: int = t3[0]
		var ib: int = t3[1]
		var ic: int = t3[2]
		var n_ccw := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		var outv: Vector3 = (verts[ia] + verts[ib] + verts[ic]) / 3.0 - C
		if n_ccw.dot(outv) > 0.0:
			idx.append_array(PackedInt32Array([ia, ic, ib]))
		else:
			idx.append_array(PackedInt32Array([ia, ib, ic]))
	# 法线按面累加（平滑）
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		var fn := (verts[ic] - verts[ia]).cross(verts[ib] - verts[ia])
		# 检查方向，保证朝外
		if fn.dot(verts[ia] - C) < 0.0:
			fn = -fn
		normals[ia] += fn
		normals[ib] += fn
		normals[ic] += fn
	for i in range(normals.size()):
		var nn := normals[i]
		normals[i] = nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## v0.44 寸头：贴着穹顶的一层短茬发壳（比原 shell 密 2 倍、带毛刺起伏与顶点色明暗），无长束/发片，不动也不飘。
## lift：整体厚度（默认 5.5mm）；bump：毛刺法向起伏（默认 2.0mm）；n_th/n_psi：网格密度
static func buzz(lift: float = 0.0060, bump: float = 0.0022, n_th: int = 84, n_psi: int = 20) -> ArrayMesh:
	var top_col := Color(0.315, 0.243, 0.180)
	var edge_col := Color(0.150, 0.114, 0.086)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in range(n_th):
		var th := -PI + 2.0 * PI * float(i) / float(n_th)
		# 发际线：正额略压低（+0.085），再叠两道周向参差（低频鬓角起伏 + 高频毛茬），不让边界成一条直尺
		var lip := _hairline(th)
		if absf(th) < 1.15:
			lip += 0.085 * (1.0 - smoothstep(0.85, 1.15, absf(th)))
		else:
			# 两鬓/耳上收高一点（鬓角不压到耳朵），侧面不出现一圈"头盔带"暗边
			lip -= 0.060 * smoothstep(1.15, 1.45, absf(th))
		var jag_lo := sin(th * 6.3 + 0.7) * 0.5 + 0.5
		var jag_hi := fposmod(sin(th * 47.0 + 2.3) * 13457.13, 1.0)
		lip *= 1.0 + 0.030 * (jag_lo - 0.5) + 0.020 * (jag_hi - 0.5)
		var pmax := lip
		for j in range(n_psi):
			var u := float(j) / float(n_psi - 1)
			var psi := pmax * u
			# 两档毛刺噪声：中尺度发簇 + 细粒
			var h1 := fposmod(sin(th * 9.13 + psi * 17.7) * 43758.5453, 1.0)
			var h2 := fposmod(sin(th * 31.7 + psi * 53.1 + 1.7) * 24634.6345, 1.0)
			# 发际线一圈贴头皮收薄，头顶/后脑略厚一点
			var edge_k := smoothstep(0.80, 1.0, u)
			# 边缘两圈再加锯齿状起伏（发茬长短不齐的轮廓）
			var edge_bump := bump * (1.0 + 2.4 * smoothstep(0.86, 1.0, u))
			var l := lift * (1.0 - 0.55 * edge_k) + edge_bump * ((h1 - 0.5) * 0.9 + (h2 - 0.5) * 0.55)
			var p := dome(th, psi, l)
			p.y -= 0.0012 * edge_k
			verts.append(p)
			# 颜色：头顶亮、四周发际线暗，边缘再压暗一圈，叠细粒明暗
			var c := top_col.lerp(edge_col, smoothstep(0.30, 0.95, u) * 0.85 + edge_k * 0.15)
			c = c * (0.80 + 0.42 * h2)
			cols.append(c)
	var tris: Array = []
	for i in range(n_th):
		var i2 := (i + 1) % n_th
		for j in range(n_psi - 1):
			var a := i * n_psi + j
			var b := i2 * n_psi + j
			var c2 := i2 * n_psi + j + 1
			var d := i * n_psi + j + 1
			tris.append([a, d, c2])
			tris.append([a, c2, b])
	for t3 in tris:
		var ia: int = t3[0]
		var ib: int = t3[1]
		var ic: int = t3[2]
		var n_ccw := (verts[ib] - verts[ia]).cross(verts[ic] - verts[ia])
		var outv: Vector3 = (verts[ia] + verts[ib] + verts[ic]) / 3.0 - C
		if n_ccw.dot(outv) > 0.0:
			idx.append_array(PackedInt32Array([ia, ic, ib]))
		else:
			idx.append_array(PackedInt32Array([ia, ib, ic]))
	# 平滑法线（朝外）
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		var fn := (verts[ic] - verts[ia]).cross(verts[ib] - verts[ia])
		if fn.dot(verts[ia] - C) < 0.0:
			fn = -fn
		normals[ia] += fn
		normals[ib] += fn
		normals[ic] += fn
	for i in range(normals.size()):
		var nn := normals[i]
		normals[i] = nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
