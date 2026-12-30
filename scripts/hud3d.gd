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

# —— 手机触屏 UI（v0.37，横屏布局，口径对标《地球末日生存》圆形大按键 + 底部切枪栏）——
signal ui_action(action: String)
var player: Player3D = null
var touch_ui := true
var move_vec := Vector2.ZERO
var fire_held := false
# 开火键拖动瞄准（类似右半屏虚拟摇杆）：按住进入瞄准、推出外圈阈值才自动射击；短按轻点补一发
const AIM_FIRE_R := 46.0      # 拖出此半径（HUD 逻辑像素）判定为「到范围开枪」
const AIM_DEAD_R := 13.0      # 小于此半径不更新瞄准方向，防手指微抖甩头
const AIM_STICK_MAX := 60.0   # 摇杆帽相对圆心最大绘制偏移
var aim_drag_active := false
var aim_drag_firing := false
var aim_drag_dir := Vector2.ZERO      # 瞄准方向（HUD 系 x右 y下，仅在长度超过死区后更新）
var aim_drag_len := 0.0               # 当前拖出距离（未限幅）
var aim_drag_origin := Vector2.ZERO   # 瞄准摇杆圆心（手指按下点）
var aim_drag_off := Vector2.ZERO      # 摇杆帽绘制偏移
var _fire_hold_t := 0.0
var _fire_max_d := 0.0
var _joy_id := -99          # -99 空闲，>=0 触屏手指编号，-2 鼠标拖动
var _fire_id := -99
var _mouse_ui := false
var _knob_off := Vector2.ZERO
var _flash := {}            # 按钮高亮光圈剩余时间（真实触屏/演示按下都会亮）
var _toast := ""
var _toast_t := 0.0
var _sb_slot_idle: StyleBoxFlat
var _sb_slot_act: StyleBoxFlat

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
	_sb_slot_idle = StyleBoxFlat.new()
	_sb_slot_idle.bg_color = Color(0.05, 0.06, 0.06, 0.62)
	_sb_slot_idle.border_color = Color(1.0, 0.96, 0.86, 0.20)
	_sb_slot_idle.set_border_width_all(2)
	_sb_slot_idle.set_corner_radius_all(10)
	_sb_slot_act = StyleBoxFlat.new()
	_sb_slot_act.bg_color = Color(0.20, 0.17, 0.09, 0.80)
	_sb_slot_act.border_color = Color(0.96, 0.76, 0.34, 0.95)
	_sb_slot_act.set_border_width_all(3)
	_sb_slot_act.set_corner_radius_all(10)
	set_process(true)
	set_process_input(true)


func _process(delta: float) -> void:
	if aim_drag_active:
		_fire_hold_t += delta
	if hurt_flash > 0.0:
		hurt_flash = maxf(0.0, hurt_flash - delta * 2.6)
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
	for k in _flash.keys():
		_flash[k] = float(_flash[k]) - delta
		if float(_flash[k]) <= 0.0:
			_flash.erase(k)
	# 跟随视口逻辑尺寸（stretch canvas_items 下为 1280×720，宽屏手机 expand 自动贴边）
	var vs := canvas.get_viewport_rect().size
	if vs.x > 100.0 and vs.y > 100.0:
		_w = vs.x
		_h = vs.y
		canvas.size = Vector2(_w, _h)
	canvas.queue_redraw()

# ———————————————— 触屏交互与命中（触屏多点触控 + 桌面鼠标点击共用）————————————————
func flash_button(action: String, dur: float = 0.26) -> void:
	_flash[action] = dur

func show_toast(msg: String) -> void:
	_toast = msg
	_toast_t = 1.6

func trigger_ui(action: String) -> void:
	flash_button(action, 0.26)
	ui_action.emit(action)

func set_virtual_input(mv: Vector2, fire: bool) -> void:
	move_vec = mv
	fire_held = fire

func _joy_c() -> Vector2:
	return Vector2(136.0, _h - 132.0)

func _fire_c() -> Vector2:
	return Vector2(_w - 140.0, _h - 128.0)

func _aim_c() -> Vector2:
	return Vector2(_w - 58.0, _h - 262.0)

func _reload_c() -> Vector2:
	return Vector2(_w - 270.0, _h - 244.0)

func _crouch_c() -> Vector2:
	return Vector2(262.0, _h - 138.0)

func _slot_rect(i: int) -> Rect2:
	var sw := 112.0
	var sh := 76.0
	var gap := 12.0
	var x0 := _w * 0.5 - (4.0 * sw + 3.0 * gap) * 0.5
	return Rect2(x0 + float(i) * (sw + gap), _h - 22.0 - sh, sw, sh)

func _to_canvas_pos(screen_pos: Vector2) -> Vector2:
	return canvas.get_global_transform_with_canvas().affine_inverse() * screen_pos

func _touch_down(idx: int, pos: Vector2) -> bool:
	# 底部四格切枪栏
	for i in 4:
		var r := _slot_rect(i).grow(4.0)
		if r.has_point(pos):
			var act: String = ["slot_machete", "slot_rifle", "slot_pistol", "slot_shotgun"][i]
			trigger_ui(act)
			return true
	if pos.distance_to(_reload_c()) <= 48.0:
		trigger_ui("reload")
		return true
	if pos.distance_to(_aim_c()) <= 46.0:
		trigger_ui("aim")
		return true
	if pos.distance_to(_crouch_c()) <= 38.0:
		trigger_ui("crouch")
		return true
	if pos.distance_to(_fire_c()) <= 78.0:
		_fire_id = idx
		fire_held = true
		aim_drag_active = true
		aim_drag_firing = false
		aim_drag_origin = pos
		aim_drag_len = 0.0
		aim_drag_off = Vector2.ZERO
		_fire_hold_t = 0.0
		_fire_max_d = 0.0
		flash_button("fire", 0.18)
		return true
	# 左下摇杆热区放宽到周围一圈，手指落点偏一点也能抓起
	if pos.distance_to(_joy_c()) <= 135.0 or (pos.x < 250.0 and pos.y > _h - 250.0):
		_joy_id = idx
		_update_joy_vec(pos)
		return true
	return false

func _touch_up(idx: int) -> void:
	if _joy_id == idx:
		_joy_id = -99
		_knob_off = Vector2.ZERO
		move_vec = Vector2.ZERO
	if _fire_id == idx:
		# 短按轻点（未拖出阈值且按下时间 < 0.22s）：补一发常规自动辅助射击/挥砍
		if _fire_max_d < AIM_FIRE_R and _fire_hold_t < 0.22:
			trigger_ui("tap_fire")
		_fire_id = -99
		fire_held = false
		aim_drag_active = false
		aim_drag_firing = false
		aim_drag_len = 0.0
		aim_drag_off = Vector2.ZERO

func _update_joy_vec(pos: Vector2) -> void:
	var d := pos - _joy_c()
	var maxr := 62.0
	if d.length() > maxr:
		d = d.normalized() * maxr
	_knob_off = d
	var v := d / maxr
	move_vec = Vector2.ZERO if v.length() < 0.10 else v

func _update_fire_drag(pos: Vector2) -> void:
	if not aim_drag_active:
		return
	var d := pos - aim_drag_origin
	aim_drag_len = d.length()
	_fire_max_d = maxf(_fire_max_d, aim_drag_len)
	aim_drag_off = d.limit_length(AIM_STICK_MAX)
	if aim_drag_len >= AIM_DEAD_R:
		aim_drag_dir = d.normalized()
	aim_drag_firing = aim_drag_len >= AIM_FIRE_R

func _input(event: InputEvent) -> void:
	if not touch_ui:
		return
	if event is InputEventScreenTouch:
		var p := _to_canvas_pos(event.position)
		if event.pressed:
			if _touch_down(event.index, p):
				get_viewport().set_input_as_handled()
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _joy_id:
			_update_joy_vec(_to_canvas_pos(event.position))
			get_viewport().set_input_as_handled()
		elif event.index == _fire_id:
			_update_fire_drag(_to_canvas_pos(event.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _fire_id == -2 and aim_drag_active:
		_update_fire_drag(_to_canvas_pos(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mp := _to_canvas_pos(event.position)
		if event.pressed:
			if _touch_down(-2, mp):
				_mouse_ui = true
				get_viewport().set_input_as_handled()
		else:
			var had := _mouse_ui or _joy_id == -2 or _fire_id == -2
			_touch_up(-2)
			_mouse_ui = false
			if had:
				get_viewport().set_input_as_handled()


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
		var by := _h - 236.0 if touch_ui else _h - 112.0
		c.draw_style_box(_bg, Rect2(bx, by, tw + 52.0, 48.0))
		c.draw_rect(Rect2(bx + 1.0, by + 8.0, 3.0, 32.0), Color(0.93, 0.78, 0.42, 0.95))
		_draw_outlined(c, Vector2(bx + 26.0, by + 32.0), prompt, fsz, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)

	# —— 柴刀命中范围参数条（开启范围显示时可见）——
	if player != null and player.show_hit_range:
		c.draw_style_box(_bg, Rect2(28.0, 114.0, 430.0, 36.0))
		c.draw_string(font, Vector2(42.0, 139.0), "柴刀命中：半径 1.70m · 扇形 ±60°（贴身 <0.42m）", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.86, 0.48))

	# —— 顶部中央：击杀数 ——
	if kills > 0:
		_draw_outlined(c, Vector2(0.0, 52.0), "击杀  %d" % kills, 24, Color(0.97, 0.93, 0.84), HORIZONTAL_ALIGNMENT_CENTER, _w, 6)

	# —— 手机触屏操作 UI + 小字键盘快捷键提示 ——
	if touch_ui:
		_draw_touch_ui(c)
	c.draw_string(font, Vector2(406.0, _h - 5.0), "键盘：WASD 移动  1–4 切枪  R 换弹  右键瞄准  空格开火  C 蹲  Shift 奔跑", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.94, 0.93, 0.88, 0.46))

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

# ———————————————— 手机触屏 UI 绘制 ————————————————
func _draw_touch_ui(c: Control) -> void:
	var kind := "machete"
	if player != null and player.model != null:
		kind = player.model.weapon_kind
	var info: Dictionary = player.model.get_gun_info() if (player != null and player.model != null) else {}
	var crouched_now := player.crouched if player != null else false

	# 1) 左下虚拟摇杆
	var jc := _joy_c()
	c.draw_circle(jc, 80.0, Color(0.04, 0.05, 0.05, 0.34))
	c.draw_arc(jc, 80.0, 0.0, TAU, 48, Color(1.0, 0.96, 0.86, 0.30), 2.5, true)
	c.draw_arc(jc, 58.0, 0.0, TAU, 40, Color(1.0, 0.96, 0.86, 0.10), 1.5, true)
	var kc := jc + (_knob_off if _joy_id != -99 else move_vec.limit_length(1.0) * 62.0)
	c.draw_circle(kc, 32.0, Color(0.16, 0.17, 0.16, 0.62))
	c.draw_arc(kc, 32.0, 0.0, TAU, 32, Color(0.85, 0.80, 0.68, 0.28), 2.0, true)
	c.draw_string(font, Vector2(jc.x - 36.0, jc.y + 108.0), "移动 / 推满奔跑", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.92, 0.84, 0.55))

	# 蹲伏小圆键（摇杆右侧）
	_draw_round_btn(c, _crouch_c(), 30.0, "蹲", "", _crouch_c(), crouched_now, false, false)

	# 2) 底部四格切枪栏：柴刀 / 步枪 / 手枪 / 猎枪
	var kinds := ["machete", "rifle", "pistol", "shotgun"]
	var labels := ["柴刀", "步枪", "手枪", "猎枪"]
	for i in 4:
		var r := _slot_rect(i)
		var act: bool = kind == kinds[i]
		if act:
			r.position.y -= 6.0
		c.draw_style_box(_sb_slot_act if act else _sb_slot_idle, r)
		# 左图标右文字
		var ic := Vector2(r.position.x + 29.0, r.position.y + 36.0)
		if kinds[i] == "machete":
			_draw_machete_icon(c, ic, 1.0, Color(0.86, 0.85, 0.78))
		elif kinds[i] == "rifle":
			_draw_rifle_icon(c, ic, 0.92, Color(0.82, 0.82, 0.72))
		elif kinds[i] == "pistol":
			_draw_pistol_icon(c, ic, 1.0, Color(0.82, 0.82, 0.78))
		else:
			_draw_shotgun_icon(c, ic, 0.92)
		var lcol := Color(0.99, 0.90, 0.64) if act else Color(0.92, 0.89, 0.82)
		_draw_outlined(c, Vector2(r.position.x + 58.0, r.position.y + 35.0), labels[i], 19, lcol, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		var sub := "近战"
		var sub_col := Color(0.78, 0.82, 0.74)
		if kinds[i] != "machete" and player != null and player.model != null:
			sub = "%d/%d" % [player.model.get_mag_ammo(kinds[i]), player.model.get_reserve_ammo(kinds[i])]
			if player.model.get_mag_ammo(kinds[i]) == 0:
				sub_col = Color(1.0, 0.55, 0.38)
		_draw_outlined(c, Vector2(r.position.x + 58.0, r.position.y + 59.0), sub, 15, sub_col, HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		c.draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 19.0), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 1.0, 1.0, 0.42))

	# 3) 右下主开火/挥砍大圆键（带弹药条 / 换弹进度）
	var fc := _fire_c()
	var fl_on := _flash.has("fire")
	c.draw_circle(fc, 66.0, Color(0.24, 0.09, 0.06, 0.58) if kind != "machete" else Color(0.08, 0.09, 0.08, 0.58))
	c.draw_arc(fc, 66.0, 0.0, TAU, 48, Color(0.96, 0.76, 0.34, 0.55), 2.5, true)
	var firing_now := fire_held
	var aim_only_ring := aim_drag_active and not aim_drag_firing
	var hl_a := 0.85 if (firing_now or fl_on) else (0.42 if aim_only_ring else 0.0)
	c.draw_arc(fc, 69.0, 0.0, TAU, 48, Color(1.0, 0.80, 0.38, hl_a), 4.0, true)
	if kind == "machete":
		_draw_machete_icon(c, fc + Vector2(0.0, -20.0), 1.05, Color(0.95, 0.90, 0.76))
		_draw_outlined(c, Vector2(fc.x - 40.0, fc.y + 28.0), "挥砍", 24, Color(0.98, 0.94, 0.82), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 5)
	else:
		var mag := int(info.get("mag", 0))
		var res := int(info.get("reserve", 0))
		var reloading := bool(info.get("reloading", false))
		var rp := float(info.get("reload_p", 0.0))
		var bolting := bool(info.get("bolting", false))
		var bp := float(info.get("bolt_p", 0.0))
		if bolting:
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y - 12.0), "拉栓", 24, Color(1.0, 0.84, 0.40), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y + 22.0), "%d%%" % int(bp * 100.0), 24, Color(0.99, 0.95, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
			c.draw_arc(fc, 70.5, -PI * 0.5, -PI * 0.5 + TAU * bp, 40, Color(1.0, 0.82, 0.34, 0.95), 4.0, true)
		elif reloading:
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y - 12.0), "换弹中", 21, Color(1.0, 0.84, 0.40), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y + 22.0), "%d%%" % int(rp * 100.0), 25, Color(0.99, 0.95, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
		else:
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y - 16.0), "开火", 20, Color(0.96, 0.86, 0.70), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 4)
			var ncol := Color(1.0, 0.48, 0.34) if mag == 0 else Color(1.0, 0.96, 0.88)
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y + 20.0), str(mag), 34, ncol, HORIZONTAL_ALIGNMENT_CENTER, 100.0, 6)
		c.draw_string(font, Vector2(fc.x - 50.0, fc.y + 39.0), "备弹 %d" % res, HORIZONTAL_ALIGNMENT_CENTER, 100.0, 14, Color(0.88, 0.84, 0.74, 0.88))
		# 键下弹药/换弹进度条（弹匣比例或换弹进度）
		var bw := 88.0
		c.draw_style_box(_bar_bg, Rect2(fc.x - bw * 0.5, fc.y + 48.0, bw, 6.0))
		var ratio := (float(mag) / maxf(float(info.get("mag_max", 30)), 1.0)) if not (reloading or bolting) else (rp if reloading else bp)
		if ratio > 0.01:
			c.draw_rect(Rect2(fc.x - bw * 0.5, fc.y + 48.0, bw * clampf(ratio, 0.0, 1.0), 6.0), Color(1.0, 0.78, 0.32) if (reloading or bolting) else Color(0.92, 0.70, 0.30))

	# 4) 换弹圆键（外圈换弹进度弧）
	var rc := _reload_c()
	var is_rl := bool(info.get("reloading", false))
	var mag_full := kind == "machete" or int(info.get("mag", 0)) >= int(info.get("mag_max", 1))
	_draw_round_btn(c, rc, 40.0, "换弹", "", rc, false, is_rl, mag_full)
	if is_rl:
		var rp2 := float(info.get("reload_p", 0.0))
		c.draw_arc(rc, 45.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(rp2, 0.0, 1.0), 40, Color(1.0, 0.80, 0.32, 0.96), 4.5, true)

	# 5) 瞄准切换圆键（准星图标 + 文字）
	var ac := _aim_c()
	var aim_on := bool(info.get("aim", false))
	_draw_round_btn(c, ac, 38.0, "", "", ac, aim_on, false, false)
	var acol := Color(1.0, 0.82, 0.40) if aim_on else Color(0.90, 0.88, 0.80)
	c.draw_arc(ac + Vector2(0, -5), 11.0, 0.0, TAU, 28, acol, 2.2, true)
	for d in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
		c.draw_line(ac + Vector2(0, -5) + d * 9.0, ac + Vector2(0, -5) + d * 16.0, acol, 2.2)
	_draw_outlined(c, Vector2(ac.x - 36.0, ac.y + 27.0), "瞄准", 14, acol, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 4)

	# 5.5) 开火键拖动瞄准摇杆与阈值圈提示
	if not aim_drag_active:
		_draw_outlined(c, Vector2(fc.x - 70.0, fc.y - 76.0), "按住拖动瞄准", 14, Color(0.96, 0.88, 0.68, 0.82), HORIZONTAL_ALIGNMENT_CENTER, 140.0, 3)
	else:
		var org := aim_drag_origin
		var rc_fire := Color(1.0, 0.38, 0.20, 0.98) if aim_drag_firing else Color(1.0, 0.80, 0.34, 0.88)
		c.draw_circle(org, AIM_FIRE_R, Color(1.0, 0.38, 0.20, 0.10) if aim_drag_firing else Color(1.0, 0.80, 0.34, 0.06))
		c.draw_arc(org, AIM_FIRE_R, 0.0, TAU, 56, rc_fire, 3.4 if aim_drag_firing else 2.4, true)
		c.draw_arc(org, AIM_DEAD_R, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.34), 1.6, true)
		for td in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			c.draw_line(org + td * (AIM_FIRE_R - 5.0), org + td * (AIM_FIRE_R + 5.0), rc_fire, 2.4)
		var knob_p := org + aim_drag_off
		c.draw_line(org, knob_p, rc_fire, 4.5, true)
		c.draw_circle(knob_p, 15.0, Color(0.16, 0.11, 0.07, 0.85))
		c.draw_circle(knob_p, 12.0, rc_fire)
		var lbl := "瞄准中 · 推出外圈开火"
		var lcol := Color(1.0, 0.88, 0.58)
		if aim_drag_firing:
			lbl = "拉栓上膛…" if (bool(info.get("bolting", false))) else "推出阈值 · 开火！"
			lcol = Color(1.0, 0.46, 0.28) if lbl != "拉栓上膛…" else Color(1.0, 0.84, 0.40)
		_draw_outlined(c, Vector2(org.x - 110.0, org.y - AIM_FIRE_R - 30.0), lbl, 16, lcol, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 4)

	# 6) 切枪 / 换弹提示 toast（顶部居中，自动淡出）
	if _toast_t > 0.0 and _toast != "":
		var a := clampf(_toast_t / 0.4, 0.0, 1.0)
		var fsz := 20
		var tw := font.get_string_size(_toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var bx := (_w - tw) * 0.5 - 22.0
		var by := 68.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.06, 0.06, 0.68 * a)
		sb.set_corner_radius_all(16)
		c.draw_style_box(sb, Rect2(bx, by, tw + 44.0, 36.0))
		_draw_outlined(c, Vector2(bx, by + 25.0), _toast, fsz, Color(0.99, 0.92, 0.76, a), HORIZONTAL_ALIGNMENT_CENTER, tw + 44.0, 4)


func _draw_round_btn(c: Control, center: Vector2, r: float, label: String, _sub: String, _pos: Vector2, active: bool, busy: bool, dim: bool) -> void:
	var al := 0.42 if dim else 0.62
	c.draw_circle(center, r, Color(0.06, 0.07, 0.07, al + (0.12 if active else 0.0)))
	var bc := Color(1.0, 0.78, 0.34, 0.92) if (active or busy) else Color(1.0, 0.97, 0.88, 0.26 if dim else 0.42)
	c.draw_arc(center, r, 0.0, TAU, 40, bc, 3.0 if (active or busy) else 2.0, true)
	var tcol := Color(1.0, 0.88, 0.58) if (active or busy) else (Color(0.85, 0.84, 0.80, 0.55) if dim else Color(0.95, 0.92, 0.84))
	if label != "":
		_draw_outlined(c, Vector2(center.x - r, center.y + 7.0), label, 20 if r >= 38.0 else 18, tcol, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 4)

func _draw_machete_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	# 斜置柴刀：刀柄在左下、刀尖朝右上
	var pts := PackedVector2Array([
		Vector2(-8, 12), Vector2(10, -12), Vector2(19, -20), Vector2(23, -13),
		Vector2(15, 0), Vector2(-2, 18),
	])
	for i in pts.size():
		pts[i] = p + pts[i] * sc
	c.draw_colored_polygon(pts, col)
	c.draw_rect(Rect2(p + Vector2(-16.0, 14.0) * sc, Vector2(11.0, 7.0) * sc), Color(0.28, 0.20, 0.13))

func _draw_rifle_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	# 简化步枪剪影（横放，枪口朝右）
	c.draw_rect(Rect2(p + Vector2(-26.0, -4.0) * sc, Vector2(14.0, 11.0) * sc), Color(0.45, 0.42, 0.28))   # 枪托
	c.draw_rect(Rect2(p + Vector2(-13.0, -5.0) * sc, Vector2(27.0, 8.0) * sc), col)                        # 机匣
	c.draw_rect(Rect2(p + Vector2(12.0, -4.5) * sc, Vector2(14.0, 6.0) * sc), Color(0.42, 0.43, 0.30))     # 护木
	c.draw_rect(Rect2(p + Vector2(25.0, -3.0) * sc, Vector2(11.0, 3.0) * sc), col)                         # 枪管
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-2, 3) * sc, p + Vector2(6, 3) * sc, p + Vector2(8, 15) * sc, p + Vector2(1, 16) * sc]), col.darkened(0.15))
	c.draw_rect(Rect2(p + Vector2(-10.0, 2.0) * sc, Vector2(5.0, 9.0) * sc), col.darkened(0.2))            # 握把
	c.draw_rect(Rect2(p + Vector2(-4.0, -10.0) * sc, Vector2(11.0, 5.0) * sc), col.darkened(0.1))          # 瞄具

func _draw_shotgun_icon(c: Control, p: Vector2, sc: float) -> void:
	# 并排双管木托猎枪剪影（横放，枪口朝右，双管双线 + 木托 + 木握把）
	var wood := Color(0.56, 0.38, 0.22)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-25, -4) * sc, p + Vector2(-12, -6) * sc, p + Vector2(-12, 5) * sc, p + Vector2(-25, 10) * sc]), wood)
	c.draw_rect(Rect2(p + Vector2(-13.0, -5.0) * sc, Vector2(13.0, 10.0) * sc), Color(0.36, 0.36, 0.34))
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 3) * sc, p + Vector2(0, 3) * sc, p + Vector2(2, 15) * sc, p + Vector2(-4, 16) * sc]), wood.darkened(0.12))
	c.draw_rect(Rect2(p + Vector2(0.0, -5.0) * sc, Vector2(14.0, 8.0) * sc), wood.lightened(0.08))
	c.draw_rect(Rect2(p + Vector2(12.0, -5.5) * sc, Vector2(22.0, 3.6) * sc), Color(0.52, 0.52, 0.49))
	c.draw_rect(Rect2(p + Vector2(12.0, -1.0) * sc, Vector2(22.0, 3.6) * sc), Color(0.42, 0.42, 0.40))
	c.draw_rect(Rect2(p + Vector2(-2.0, -8.5) * sc, Vector2(3.0, 3.5) * sc), Color(0.78, 0.78, 0.74))

func _draw_pistol_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	c.draw_rect(Rect2(p + Vector2(-15.0, -10.0) * sc, Vector2(30.0, 8.0) * sc), col)                       # 套筒
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-13, -2) * sc, p + Vector2(-2, -2) * sc, p + Vector2(-4, 16) * sc, p + Vector2(-15, 15) * sc]), col.darkened(0.18))
	c.draw_line(p + Vector2(-2, -1) * sc, p + Vector2(4, 5) * sc, col, 2.0 * sc)
	c.draw_line(p + Vector2(4, 5) * sc, p + Vector2(-3, 5) * sc, col, 2.0 * sc)
