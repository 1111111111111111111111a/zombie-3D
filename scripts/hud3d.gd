class_name Hud3D
extends CanvasLayer
## 3D 原型 HUD：左上生命条、右上资源数、顶部击杀、底部操作提示、开场标题与受伤红闪。

var font: Font
var hp := 100.0
var hp_max := 100.0
var wood := 0
var stone := 0
var crystal := 0
var prompt := ""      # 靠近可采集物时的交互提示（"空格 / 左键 · 砍伐" 等）
var kills := 0
var title_alpha := 0.0
var hurt_flash := 0.0

var canvas: Control
var _bg: StyleBoxFlat
var _bar_bg: StyleBoxFlat
var _bar_fill: StyleBoxFlat
var _w := 1280.0
var _h := 720.0


func _ready() -> void:
	layer = 10
	font = load("res://assets/fonts/game_sans.ttf")
	_bg = StyleBoxFlat.new()
	_bg.bg_color = Color(0.05, 0.06, 0.055, 0.72)
	_bg.border_color = Color(1.0, 1.0, 0.95, 0.10)
	_bg.set_border_width_all(1)
	_bg.set_corner_radius_all(6)
	_bar_bg = StyleBoxFlat.new()
	_bar_bg.bg_color = Color(0.13, 0.11, 0.11, 0.92)
	_bar_bg.set_corner_radius_all(4)
	_bar_fill = StyleBoxFlat.new()
	_bar_fill.bg_color = Color(0.80, 0.17, 0.12, 1.0)
	_bar_fill.set_corner_radius_all(4)

	canvas = Control.new()
	canvas.name = "Canvas"
	canvas.position = Vector2.ZERO
	canvas.size = Vector2(_w, _h)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.draw.connect(_on_draw)
	set_process(true)


func _process(delta: float) -> void:
	if hurt_flash > 0.0:
		hurt_flash = maxf(0.0, hurt_flash - delta * 2.6)
	canvas.queue_redraw()


func set_hp(h: float, m: float) -> void:
	hp = h
	hp_max = m


func set_inv(inv: Dictionary) -> void:
	wood = int(inv.get("wood", 0))
	stone = int(inv.get("stone", 0))
	crystal = int(inv.get("crystal", 0))


func set_kills(k: int) -> void:
	kills = k


func flash_hurt() -> void:
	hurt_flash = 1.0


func _draw_outlined(c: Control, pos: Vector2, text: String, fsize: int, col: Color,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = 5) -> void:
	c.draw_string_outline(font, pos, text, align, width, fsize, outline, Color(0.0, 0.0, 0.0, 0.72 * col.a))
	c.draw_string(font, pos, text, align, width, fsize, col)


func _on_draw() -> void:
	var c := canvas

	# —— 受伤红闪 ——
	if hurt_flash > 0.001:
		var a := hurt_flash
		c.draw_rect(Rect2(0.0, 0.0, _w, _h), Color(0.72, 0.05, 0.03, 0.18 * a))
		var b := 70.0 * a
		c.draw_rect(Rect2(0.0, 0.0, _w, b), Color(0.55, 0.03, 0.02, 0.38 * a))
		c.draw_rect(Rect2(0.0, _h - b, _w, b), Color(0.55, 0.03, 0.02, 0.38 * a))
		c.draw_rect(Rect2(0.0, 0.0, b, _h), Color(0.55, 0.03, 0.02, 0.38 * a))
		c.draw_rect(Rect2(_w - b, 0.0, b, _h), Color(0.55, 0.03, 0.02, 0.38 * a))

	# —— 左上：生命 ——
	var px := 28.0
	var py := 24.0
	c.draw_style_box(_bg, Rect2(px, py, 336.0, 82.0))
	c.draw_string(font, Vector2(px + 18.0, py + 32.0), "生命", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.86, 0.84, 0.78))
	_draw_outlined(c, Vector2(px + 72.0, py + 32.0), "%d / %d" % [int(ceil(hp)), int(hp_max)], 20, Color(0.98, 0.95, 0.88), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var bar := Rect2(px + 18.0, py + 44.0, 300.0, 22.0)
	c.draw_style_box(_bar_bg, bar)
	var ratio := clampf(hp / maxf(hp_max, 1.0), 0.0, 1.0)
	if ratio > 0.001:
		var fw := maxf(8.0, bar.size.x * ratio)
		c.draw_style_box(_bar_fill, Rect2(bar.position.x, bar.position.y, fw, bar.size.y))
		c.draw_rect(Rect2(bar.position.x + 4.0, bar.position.y + 3.0, maxf(0.0, fw - 8.0), 5.0), Color(1.0, 0.68, 0.58, 0.32))

	# —— 右上：资源 ——
	var rw := 228.0
	var rx := _w - 28.0 - rw
	var rows := 3 if crystal > 0 else 2
	c.draw_style_box(_bg, Rect2(rx, 24.0, rw, 26.0 + 54.0 * rows))
	var r1 := 24.0 + 12.0
	_draw_wood_icon(c, Vector2(rx + 20.0, r1 + 12.0))
	_draw_outlined(c, Vector2(rx + 66.0, r1 + 31.0), "木材", 20, Color(0.88, 0.85, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	c.draw_string(font, Vector2(rx + 20.0, r1 + 31.0), str(wood), HORIZONTAL_ALIGNMENT_RIGHT, rw - 40.0, 23, Color(0.98, 0.95, 0.88))
	var r2 := 24.0 + 66.0
	_draw_stone_icon(c, Vector2(rx + 20.0, r2 + 12.0))
	_draw_outlined(c, Vector2(rx + 66.0, r2 + 31.0), "石头", 20, Color(0.88, 0.85, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	c.draw_string(font, Vector2(rx + 20.0, r2 + 31.0), str(stone), HORIZONTAL_ALIGNMENT_RIGHT, rw - 40.0, 23, Color(0.98, 0.95, 0.88))
	if crystal > 0:
		var r3 := 24.0 + 120.0
		_draw_crystal_icon(c, Vector2(rx + 20.0, r3 + 12.0))
		_draw_outlined(c, Vector2(rx + 66.0, r3 + 31.0), "稀有矿", 20, Color(0.74, 0.92, 0.97), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		c.draw_string(font, Vector2(rx + 20.0, r3 + 31.0), str(crystal), HORIZONTAL_ALIGNMENT_RIGHT, rw - 40.0, 23, Color(0.90, 0.97, 1.0))

	# —— 采集交互提示（靠近可采集物时在底部中央显示）——
	if prompt != "":
		var fsz := 24
		var tw := font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var bx := (_w - tw) * 0.5 - 26.0
		var by := _h - 112.0
		c.draw_style_box(_bg, Rect2(bx, by, tw + 52.0, 48.0))
		c.draw_rect(Rect2(bx + 1.0, by + 8.0, 3.0, 32.0), Color(0.93, 0.78, 0.42, 0.95))
		_draw_outlined(c, Vector2(bx + 26.0, by + 32.0), prompt, fsz, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)

	# —— 顶部中央：击杀数 ——
	if kills > 0:
		_draw_outlined(c, Vector2(0.0, 52.0), "击杀  %d" % kills, 24, Color(0.97, 0.93, 0.84), HORIZONTAL_ALIGNMENT_CENTER, _w, 6)

	# —— 左下：操作提示 ——
	c.draw_string(font, Vector2(28.0, _h - 22.0), "WASD 移动  ·  Shift 奔跑  ·  C 蹲伏潜行  ·  空格 / 鼠标左键 挥砍", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.94, 0.93, 0.88, 0.72))

	# —— 开场标题 ——
	if title_alpha > 0.002:
		var a2 := title_alpha
		var ty := _h * 0.24
		c.draw_rect(Rect2(0.0, ty - 76.0, _w, 150.0), Color(0.02, 0.02, 0.02, 0.30 * a2))
		_draw_outlined(c, Vector2(0.0, ty), "废土孤影", 66, Color(0.96, 0.92, 0.82, a2), HORIZONTAL_ALIGNMENT_CENTER, _w, 10)
		_draw_outlined(c, Vector2(0.0, ty + 44.0), "3D 原型 · 第一章试验场", 25, Color(0.90, 0.80, 0.60, a2 * 0.95), HORIZONTAL_ALIGNMENT_CENTER, _w, 5)


func _draw_wood_icon(c: Control, p: Vector2) -> void:
	# 一根横放的圆木
	c.draw_rect(Rect2(p.x, p.y - 7.0, 34.0, 14.0), Color(0.56, 0.39, 0.21))
	c.draw_rect(Rect2(p.x, p.y - 7.0, 34.0, 4.0), Color(0.68, 0.50, 0.29))
	c.draw_circle(Vector2(p.x + 34.0, p.y), 7.0, Color(0.80, 0.63, 0.38))
	c.draw_circle(Vector2(p.x + 34.0, p.y), 4.0, Color(0.62, 0.46, 0.26))
	c.draw_circle(Vector2(p.x, p.y), 7.0, Color(0.46, 0.32, 0.17))


func _draw_crystal_icon(c: Control, p: Vector2) -> void:
	var pts := PackedVector2Array([
		Vector2(p.x + 18.0, p.y - 12.0), Vector2(p.x + 30.0, p.y - 2.0), Vector2(p.x + 24.0, p.y + 12.0),
		Vector2(p.x + 10.0, p.y + 12.0), Vector2(p.x + 5.0, p.y - 2.0),
	])
	c.draw_colored_polygon(pts, Color(0.52, 0.86, 0.96))
	var hi := PackedVector2Array([
		Vector2(p.x + 18.0, p.y - 12.0), Vector2(p.x + 22.0, p.y - 1.0), Vector2(p.x + 13.0, p.y + 2.0), Vector2(p.x + 12.0, p.y - 6.0),
	])
	c.draw_colored_polygon(hi, Color(0.80, 0.97, 1.0))
	c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[0]]), Color(0.22, 0.48, 0.58), 1.6)


func _draw_stone_icon(c: Control, p: Vector2) -> void:
	var pts := PackedVector2Array([
		Vector2(p.x + 2.0, p.y + 8.0), Vector2(p.x + 8.0, p.y - 8.0), Vector2(p.x + 22.0, p.y - 10.0),
		Vector2(p.x + 36.0, p.y - 3.0), Vector2(p.x + 32.0, p.y + 9.0), Vector2(p.x + 11.0, p.y + 11.0),
	])
	c.draw_colored_polygon(pts, Color(0.55, 0.56, 0.55))
	var hi := PackedVector2Array([
		Vector2(p.x + 8.0, p.y - 7.0), Vector2(p.x + 22.0, p.y - 9.0), Vector2(p.x + 27.0, p.y - 2.0), Vector2(p.x + 12.0, p.y - 1.0),
	])
	c.draw_colored_polygon(hi, Color(0.68, 0.69, 0.68))