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
var _joy_id := -99          # -99 空闲，>=0 触屏手指编号，-2 鼠标拖动
var _fire_id := -99
var _mouse_ui := false
var _knob_off := Vector2.ZERO
var _flash := {}            # 按钮高亮光圈剩余时间（真实触屏/演示按下都会亮）
var _toast := ""
var _toast_t := 0.0

# —— 生存背包 / 拾取流 / 搜刮木箱标记 ——
var bag_open := false
var bag_tab := 0
# v0.82 明日之后式背包：分类筛选 / 选中格子 / 丢弃二次确认
var bag_filter := 0            # 0 全部 1 耗材 2 材料 3 装备
var bag_sel := ""              # 当前选中的物品 id（"" = 未选）
var bag_discard_arm := ""      # 已点过一次「丢弃」等待二次确认的 id
var bag_discard_arm_t := 0.0   # 剩余确认时间（按游戏 delta 走，录像慢放也不失准）
# v0.83 照《明日之后》实机：左 4 列格位 + 点格子弹详情浮层 + 左下整理/筛选 + 右人物模型与 8 装备槽 + 主副武器选择浮层
var bag_detail_open := false
var bag_filter_open := false
var bag_wep_open := false
var bag_wep_slot := -1
var _bag_pv_vp: SubViewport = null
var _bag_pv_model: Humanoid = null
var _bag_cell_sbs := {}        # 品质底色缓存 q -> StyleBoxFlat
var _sb_bag_empty: StyleBoxFlat
var _sb_bag_sel: StyleBoxFlat
const BAG_Q_COLORS := [Color(0.80, 0.82, 0.78), Color(0.46, 0.88, 0.50), Color(0.38, 0.68, 0.98), Color(0.74, 0.48, 0.98), Color(1.0, 0.78, 0.32)]
const BAG_Q_NAMES := ["普通", "优秀", "稀有", "史诗", "传说"]
const BAG_FILTER_NAMES := ["全部", "耗材", "材料", "装备"]
const BAG_FILTER_CATS := ["", "consume", "material", "gear"]
const BAG_CAT_NAMES := {"consume": "耗材", "material": "材料", "gear": "装备"}
const ATTRS := preload("res://scripts/attrs.gd")
# —— v0.89 世界地图 / 划区生成局部地图 ——
const WorldRegionsConst := preload("res://scripts/world_regions.gd")
var world_open := false
var world_ref = null                 # WorldRegions 数据对象（main 注入）
var world_sel_start := Vector2i(-1, -1)
var world_sel_end := Vector2i(-1, -1)
var world_dragging := false
var world_biome := "wasteland"
var world_name := ""
var world_name_manual := false
var world_name_editing := false
var world_page := 0
var world_msg := ""
var world_msg_t := 0.0
var region_info := {}                # 当前所在局部地图（非营地时非空）：{name,biome,w,h,origin,exit}
var attr_open := false      # v0.76 人物属性面板（从 2D 版搬来的 8 大类属性总表）
var attr_cat := 0           # 当前大类 0..7
var attr_page := 0          # 当前页
var attr_tab := 1           # v0.83.6 角色面板页签：0 = 三围（战斗/制作/采集），1 = 属性（8 大类总表）
const SLOT_KINDS := ["machete", "rifle", "pistol", "shotgun", "uzi", "stone_axe", "stone_pickaxe", "crowbar", "shovel", "torch"]
const WEP_NAMES := {"machete":"柴刀", "rifle":"步枪", "pistol":"手枪", "shotgun":"猎枪", "uzi":"UZI", "stone_axe":"石斧", "stone_pickaxe":"石镐", "crowbar":"撬棍", "shovel":"工兵铲", "torch":"火把", "unarmed":"徒手"}
# 背包「主副武器」页的列表顺序（近战工具在前、枪械在后）
const WEP_PICK_ORDER := ["machete", "stone_axe", "stone_pickaxe", "crowbar", "shovel", "torch", "pistol", "shotgun", "uzi", "rifle"]
var inv_counts := {}
var cam: Camera3D = null
var crates_ref: Array = []
var bags_ref: Array = []        # v0.84 死亡掉落背包（小地图上棕点标出，方便回去捡）
# v0.85 噪音值（照 2D 版口径）：血条右侧三根竖格 wifi 信号格，0 档安静 / 1 黄 / 2 橙 / 3 红闪
var noise_v := 0.0
var noise_tier_v := 0
var noise_t1 := 50.0
var noise_t2 := 90.0
var noise_t3 := 135.0
var _pickup_feed: Array = []
var _sb_panel: StyleBoxFlat
var _sb_card: StyleBoxFlat
var _sb_btn_ok: StyleBoxFlat
var _sb_btn_dim: StyleBoxFlat
var _sb_slot_idle: StyleBoxFlat
var _sb_slot_act: StyleBoxFlat

# —— 建造系统 UI（v0.56，对标 LDoE 锤子四模式 + 明日之后网格蓝图）——
var build_open := false
var build_mode := "build"
var build_piece := "wall"
var build_target_sub := ""
var build_cost_hint := ""
var build_unlocked_floors := 2
var build_cur_level := 1
var door_prompt := ""
# —— v0.78 工作台制作面板（照 2D 版《废土孤影》station_ui / 《明日之后》：左配方列表 + 右材料制作 + 底制作队列）——
const StationData := preload("res://scripts/stations3d.gd")
var station_open := false
# —— v0.86 拾取窗口（照《明日之后》搜刮/拾取：小窗口列出尸体/地上物资的图标+名称+数量，点哪件拿哪件，可全部拾取/关闭）——
var loot_open := false
var loot_title := ""
var loot_entries: Array = []      # [{id, n}]
var loot_feedback := ""
var loot_feedback_ok := true
var loot_feedback_t := 0.0
var loot_flash_i := -1
var station_kind := "gear"
var station_sel := 0
var station_qty := 1
var station_prompt := ""
var fire_prompt := ""               # v0.88 靠近未点燃篝火时底部交互键显示「点燃篝火」
var fog_level_v := 0                # v0.88 当前所在区域雾浓度（0 无雾 / 2 雾线 / 3 浓雾，由 main 每帧写）
var station_toast := ""
var station_toast_ok := true
var station_toast_t := 0.0
var stations_ref: Dictionary = {}   # kind -> Station3D 节点（level / queue 由 main 推进）
var _near_station_kind := ""        # 当前靠近的工作台类型（由 main 每帧写）
var ground_tap := Vector2.ZERO
var mouse_canvas_pos := Vector2(-100, -100)
var mouse_has_pos := false
var build_costs: Dictionary = {}
const BUILD_PIECE_KEYS := ["floor", "wall", "halfwall", "lowwall", "door", "window", "stair", "slab", "spike", "campfire"]
const BUILD_MODE_KEYS := ["build", "upgrade", "repair", "demolish"]
const BUILD_PIECE_NAMES := {"floor": "木地板", "wall": "木墙", "halfwall": "半身墙", "lowwall": "矮墙", "door": "木门墙", "window": "窗墙", "stair": "木楼梯", "slab": "木楼板", "spike": "地刺", "campfire": "篝火"}
const BUILD_MODE_NAMES := {"build": "建造", "upgrade": "升级", "repair": "修理", "demolish": "拆除"}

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
	_sb_panel = StyleBoxFlat.new()
	_sb_panel.bg_color = Color(0.065, 0.075, 0.07, 0.96)
	_sb_panel.border_color = Color(0.96, 0.79, 0.38, 0.65)
	_sb_panel.set_border_width_all(2)
	_sb_panel.set_corner_radius_all(12)
	_sb_card = StyleBoxFlat.new()
	_sb_card.bg_color = Color(0.11, 0.12, 0.115, 0.94)
	_sb_card.border_color = Color(1.0, 0.96, 0.86, 0.14)
	_sb_card.set_border_width_all(1)
	_sb_card.set_corner_radius_all(8)
	_sb_btn_ok = StyleBoxFlat.new()
	_sb_btn_ok.bg_color = Color(0.14, 0.31, 0.17, 0.96)
	_sb_btn_ok.border_color = Color(0.46, 0.96, 0.56, 0.85)
	_sb_btn_ok.set_border_width_all(2)
	_sb_btn_ok.set_corner_radius_all(6)
	_sb_btn_dim = StyleBoxFlat.new()
	_sb_btn_dim.bg_color = Color(0.10, 0.11, 0.10, 0.92)
	_sb_btn_dim.border_color = Color(1.0, 1.0, 1.0, 0.12)
	_sb_btn_dim.set_border_width_all(1)
	_sb_btn_dim.set_corner_radius_all(6)
	_sb_bag_empty = StyleBoxFlat.new()
	_sb_bag_empty.bg_color = Color(0.075, 0.085, 0.085, 0.90)
	_sb_bag_empty.border_color = Color(1.0, 1.0, 1.0, 0.08)
	_sb_bag_empty.set_border_width_all(1)
	_sb_bag_empty.set_corner_radius_all(6)
	_sb_bag_sel = StyleBoxFlat.new()
	_sb_bag_sel.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_sb_bag_sel.border_color = Color(1.0, 0.86, 0.42, 1.0)
	_sb_bag_sel.set_border_width_all(3)
	_sb_bag_sel.set_corner_radius_all(6)
	_setup_bag_preview()
	set_process(true)
	set_process_input(true)


func _process(delta: float) -> void:
	if hurt_flash > 0.0:
		hurt_flash = maxf(0.0, hurt_flash - delta * 2.6)
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
	if station_toast_t > 0.0:
		station_toast_t = maxf(0.0, station_toast_t - delta)
	if world_msg_t > 0.0:
		world_msg_t = maxf(0.0, world_msg_t - delta)
	if loot_feedback_t > 0.0:
		loot_feedback_t = maxf(0.0, loot_feedback_t - delta)
		if loot_feedback_t <= 0.0:
			loot_feedback = ""
	for k in _flash.keys():
		_flash[k] = float(_flash[k]) - delta
		if float(_flash[k]) <= 0.0:
			_flash.erase(k)
	if bag_discard_arm != "":
		bag_discard_arm_t = maxf(0.0, bag_discard_arm_t - delta)
		if bag_discard_arm_t <= 0.0:
			bag_discard_arm = ""
	for i in range(_pickup_feed.size() - 1, -1, -1):
		_pickup_feed[i]["t"] = float(_pickup_feed[i]["t"]) - delta
		if float(_pickup_feed[i]["t"]) <= 0.0:
			_pickup_feed.remove_at(i)
	# 跟随视口逻辑尺寸（stretch canvas_items 下为 1280×720，宽屏手机 expand 自动贴边）
	var vs := canvas.get_viewport_rect().size
	if vs.x > 100.0 and vs.y > 100.0:
		_w = vs.x
		_h = vs.y
		canvas.size = Vector2(_w, _h)
	if _bag_pv_vp != null:
		_bag_pv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (bag_open and bag_tab == 0) else SubViewport.UPDATE_DISABLED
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
	return Vector2(_w - 58.0, _h - 298.0)

func _reload_c() -> Vector2:
	return Vector2(_w - 270.0, _h - 244.0)

func _crouch_c() -> Vector2:
	# v0.83.5 按用户口径：下蹲放在右下攻击键的左下角（贴着攻击键左下外缘，市面手游蹲键位）
	return Vector2(_w - 212.0, _h - 54.0)

func _switch_btn_c() -> Vector2:
	# v0.83.3 按用户口径：切换武器挪到右下攻击键旁边（类似其他手游「跳跃」键的位置：攻击键右上侧）；
	# 瞄准键顺势上移一格，避免两键相碰
	return Vector2(_w - 56.0, _h - 206.0)

func _to_canvas_pos(screen_pos: Vector2) -> Vector2:
	return canvas.get_global_transform_with_canvas().affine_inverse() * screen_pos

func _build_btn_c() -> Vector2:
	return Vector2(_w - 434.0, _h - 250.0)

func _door_btn_c() -> Vector2:
	return Vector2(_w - 434.0, _h - 334.0)

func _rotate_c() -> Vector2:
	return Vector2(292.0, _h - 250.0)

func _build_tab_rect(i: int) -> Rect2:
	return Rect2(378.0 + float(i) * 118.0, _h - 268.0, 110.0, 38.0)

func _build_card_rect(i: int) -> Rect2:
	# v0.81：9 个建造件 → 5 + 4 两行
	var col := i % 5
	var row := int(i / 5)
	return Rect2(334.0 + float(col) * 112.0, _h - 224.0 + float(row) * 106.0, 104.0, 100.0)

func _build_close_rect() -> Rect2:
	return Rect2(328.0, _h - 268.0, 42.0, 38.0)

func _touch_down(idx: int, pos: Vector2) -> bool:
	if world_open:
		return _world_click(pos)
	if loot_open:
		return _loot_click(pos)
	if station_open:
		return _station_click(pos)
	if attr_open:
		return _attr_click(pos)
	if bag_open:
		return _bag_click(pos)
	# 开关门 / 工作台圆钮在面板上方（不重叠），先判定
	if door_prompt != "" and pos.distance_to(_door_btn_c()) <= 40.0:
		trigger_ui("door_toggle")
		return true
	if station_prompt != "" and pos.distance_to(_station_btn_c()) <= 40.0:
		trigger_ui("st_open_near")
		return true
	if fire_prompt != "" and station_prompt == "" and pos.distance_to(_station_btn_c()) <= 40.0:
		trigger_ui("light_fire")
		return true
	# v0.81 建造面板变高后盖住了右侧建造钮区域：开着面板时先让面板自己吃点击（关面板用面板上的「退出」）
	if build_open:
		return _build_click(idx, pos)
	if pos.distance_to(_build_btn_c()) <= 40.0:
		trigger_ui("toggle_build")
		return true
	if pos.distance_to(_bandage_c()) <= 42.0:
		flash_button("bandage", 0.22)
		trigger_ui("bandage")
		return true
	if pos.distance_to(_map_btn_c()) <= 42.0:
		flash_button("world_map", 0.22)
		open_world()
		return true
	if pos.distance_to(_bag_c()) <= 42.0:
		flash_button("backpack", 0.22)
		open_bag()
		return true
	# v0.83.2 按用户口径：主界面去掉「属性」圆钮、去掉底部主/副武器两格与「换」键；
	# 右侧只留一个「切换武器」圆键（显示待切换的那把武器 UI），点一下在主/副武器之间切换
	if pos.distance_to(_switch_btn_c()) <= 36.0:
		flash_button("switch_weapon", 0.22)
		if player != null:
			player.toggle_weapon()
		return true
	if pos.distance_to(_reload_c()) <= 48.0 and (player == null or player.model == null or player.model.is_gun_equipped()):
		trigger_ui("reload")
		return true
	if pos.distance_to(_aim_c()) <= 46.0 and (player == null or player.model == null or player.model.is_gun_equipped()):
		trigger_ui("aim")
		return true
	if pos.distance_to(_crouch_c()) <= 38.0:
		trigger_ui("crouch")
		return true
	if pos.distance_to(_fire_c()) <= 78.0:
		_fire_id = idx
		fire_held = true
		flash_button("fire", 0.18)
		return true
	# 左下摇杆热区放宽到周围一圈，手指落点偏一点也能抓起
	if pos.distance_to(_joy_c()) <= 135.0 or (pos.x < 250.0 and pos.y > _h - 250.0):
		_joy_id = idx
		_update_joy_vec(pos)
		return true
	return false

func _build_click(idx: int, pos: Vector2) -> bool:
	if _build_close_rect().has_point(pos):
		trigger_ui("toggle_build")
		return true
	for mi in 4:
		if _build_tab_rect(mi).has_point(pos):
			trigger_ui("build_mode:" + String(BUILD_MODE_KEYS[mi]))
			return true
	if build_mode == "build":
		for pi in BUILD_PIECE_KEYS.size():
			if _build_card_rect(pi).has_point(pos):
				trigger_ui("build_piece:" + String(BUILD_PIECE_KEYS[pi]))
				return true
		if pos.distance_to(_rotate_c()) <= 34.0:
			trigger_ui("build_rotate")
			return true
	if pos.distance_to(_fire_c()) <= 78.0:
		trigger_ui("build_confirm")
		return true
	if pos.distance_to(_bandage_c()) <= 42.0:
		trigger_ui("bandage")
		return true
	if pos.distance_to(_crouch_c()) <= 38.0:
		trigger_ui("crouch")
		return true
	if pos.distance_to(_joy_c()) <= 135.0 or (pos.x < 250.0 and pos.y > _h - 250.0):
		_joy_id = idx
		_update_joy_vec(pos)
		return true
	# 点空白地面：在点击处直接放置/选中执行
	ground_tap = pos
	trigger_ui("build_ground")
	return true


func _touch_up(idx: int) -> void:
	if _joy_id == idx:
		_joy_id = -99
		_knob_off = Vector2.ZERO
		move_vec = Vector2.ZERO
	if _fire_id == idx:
		_fire_id = -99
		fire_held = false

func _update_joy_vec(pos: Vector2) -> void:
	var d := pos - _joy_c()
	var maxr := 62.0
	if d.length() > maxr:
		d = d.normalized() * maxr
	_knob_off = d
	var v := d / maxr
	move_vec = Vector2.ZERO if v.length() < 0.10 else v

func _input(event: InputEvent) -> void:
	if world_open and event is InputEventKey and event.pressed:
		if _world_key(event):
			get_viewport().set_input_as_handled()
		return
	if not touch_ui:
		return
	if event is InputEventScreenTouch:
		var p := _to_canvas_pos(event.position)
		if event.pressed:
			if _touch_down(event.index, p):
				get_viewport().set_input_as_handled()
		else:
			if world_open:
				_world_up(p)
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		if world_open:
			_world_drag(_to_canvas_pos(event.position))
			get_viewport().set_input_as_handled()
			return
		if bag_open or attr_open or station_open or loot_open:
			get_viewport().set_input_as_handled()
			return
		if event.index == _joy_id:
			_update_joy_vec(_to_canvas_pos(event.position))
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		mouse_canvas_pos = _to_canvas_pos(event.position)
		mouse_has_pos = true
		if world_open:
			if world_dragging:
				_world_drag(mouse_canvas_pos)
			return
		if _joy_id == -2 and not build_open:
			_update_joy_vec(mouse_canvas_pos)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var mp := _to_canvas_pos(event.position)
		if event.pressed:
			if _touch_down(-2, mp):
				_mouse_ui = true
				get_viewport().set_input_as_handled()
		else:
			var had := _mouse_ui or _joy_id == -2 or _fire_id == -2
			if world_open:
				_world_up(mp)
			_touch_up(-2)
			_mouse_ui = false
			if had:
				get_viewport().set_input_as_handled()


func set_hp(h: float, m: float) -> void:
	hp = h
	hp_max = m


func set_inv(inv: Dictionary) -> void:
	inv_counts = inv.duplicate()
	wood = int(inv.get("wood", 0))
	stone = int(inv.get("stone", 0))
	crystal = int(inv.get("crystal", 0))


func set_kills(k: int) -> void:
	kills = k


func set_noise(n: float, tier: int, t1: float = 50.0, t2: float = 90.0, t3: float = 135.0) -> void:
	noise_v = n
	noise_tier_v = tier
	noise_t1 = t1
	noise_t2 = t2
	noise_t3 = t3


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

	# —— 左上：明日之后式三围条（血量 / 饱食度 / 健康值）+ 三维（战斗 / 制作 / 采集）——
	_draw_vitals(c)

	# —— 右上：小地图（v0.83.4 按用户口径：右上角换成地图，不再显示材料收集数量/进度）——
	_draw_minimap(c)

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
		c.draw_style_box(_bg, Rect2(28.0, 132.0, 505.0, 36.0))
		c.draw_string(font, Vector2(42.0, 157.0), "柴刀命中：半径 1.70m · 扇形 ±60° · 单体（只打最近 1 只）", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.86, 0.48))

	# —— 顶部中央：击杀数 ——
	if kills > 0:
		_draw_outlined(c, Vector2(0.0, 52.0), "击杀  %d" % kills, 24, Color(0.97, 0.93, 0.84), HORIZONTAL_ALIGNMENT_CENTER, _w, 6)

	# —— v0.88 雾中屏幕边缘灰雾（雾线/浓雾时四边压一层淡灰蓝，不遮中央视野）——
	if fog_level_v >= 2 and not bag_open and not attr_open and not station_open and not world_open:
		var fa2 := (0.075 if fog_level_v == 2 else 0.12)
		var fogc := Color(0.62, 0.68, 0.74, fa2)
		var fogc2 := Color(0.62, 0.68, 0.74, fa2 * 0.55)
		c.draw_rect(Rect2(0.0, 0.0, _w, 54.0), fogc)
		c.draw_rect(Rect2(0.0, _h - 54.0, _w, 54.0), fogc)
		c.draw_rect(Rect2(0.0, 0.0, 54.0, _h), fogc)
		c.draw_rect(Rect2(_w - 54.0, 0.0, 54.0, _h), fogc)
		c.draw_rect(Rect2(0.0, 54.0, _w, 26.0), fogc2)
		c.draw_rect(Rect2(0.0, _h - 80.0, _w, 26.0), fogc2)
		c.draw_rect(Rect2(54.0, 0.0, 26.0, _h), fogc2)
		c.draw_rect(Rect2(_w - 80.0, 0.0, 26.0, _h), fogc2)

	# —— 手机触屏操作 UI + 小字键盘快捷键提示 ——
	if touch_ui:
		_draw_touch_ui(c)
		_draw_survival_buttons(c)
		_draw_build_buttons(c)
	if bag_open:
		_draw_bag_panel(c)
	if attr_open:
		_draw_attr_panel(c)
	if station_open:
		_draw_station_panel(c)
	if loot_open:
		_draw_loot_panel(c)
	if build_open:
		_draw_build_bar(c)
	if world_open:
		_draw_world_panel(c)
	c.draw_string(font, Vector2(338.0, _h - 2.0), "键盘：WASD 移动  1 主武器  2 副武器  R 换弹  U 建造  F 开关门  空格 攻击/建造确认  C 蹲  B 背包  V 属性  G 绷带  M 世界地图", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.94, 0.93, 0.88, 0.46))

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
	var model = player.model if player != null else null
	var is_gun: bool = model.is_gun_equipped() if model != null else (kind != "machete")
	var info: Dictionary = model.get_gun_info() if (model != null and is_gun) else {}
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

	# 2) v0.83.2 按用户口径：底部不再摆「主/副武器」两格，也不再有「换」键；
	#    当前武器直接显示在右下主键上（下面第 3 段），切换武器用右侧圆键（见「切换」按钮绘制）

	# 3) 右下主键：LDoE 口径（建造模式下变绿底「放置/确认」，靠近可采目标换工具图标，走开变回普通攻击）
	var fc := _fire_c()
	var fl_on := _flash.has("fire")
	var gi := {}
	if player != null and player.has_method("gather_button_info"):
		gi = player.gather_button_info()
	var interact_active: bool = bool(gi.get("interact", false))
	var gather_active: bool = interact_active or (bool(gi.get("active", false)) and not is_gun)
	if build_open:
		_draw_build_main_btn(c, fc)
	elif gather_active or not is_gun:
		var gcol := Color(0.12, 0.30, 0.12, 0.64) if gather_active else Color(0.08, 0.09, 0.08, 0.58)
		c.draw_circle(fc, 66.0, gcol)
		c.draw_arc(fc, 66.0, 0.0, TAU, 48, Color(0.55, 1.0, 0.45, 0.9) if gather_active else Color(0.96, 0.76, 0.34, 0.55), 3.0 if gather_active else 2.5, true)
		c.draw_arc(fc, 69.0, 0.0, TAU, 48, Color(1.0, 0.80, 0.38, 0.85 if fire_held else 0.0), 4.0, true)
		# 采集中外圈进度弧
		if gather_active and not interact_active and player.gathering and gi.get("target") != null and is_instance_valid(gi["target"]):
			var tgt: ResourceNode3D = gi["target"]
			c.draw_arc(fc, 72.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(float(tgt.progress_display()) / maxf(1.0, float(tgt.max_hp)), 0.0, 1.0), 48, Color(0.75, 1.0, 0.45, 0.95), 4.0, true)
		if interact_active:
			# v0.86 主键：拾取=手（拳头），搜尸=骷髅小图标
			if String(gi.get("action", "")) == "搜尸":
				_draw_corpse_icon(c, fc + Vector2(0.0, -15.0), Color(0.94, 0.90, 0.80))
			else:
				_draw_blade_or_fist(c, fc + Vector2(0.0, -19.0), "unarmed")
		elif gather_active:
			_draw_weapon_icon(c, String(gi.get("kind", kind)), fc + Vector2(0.0, -21.0), 1.08, Color(0.96, 0.93, 0.80))
		elif kind == "unarmed":
			_draw_blade_or_fist(c, fc + Vector2(0.0, -21.0), kind)
		else:
			# v0.83.2 主键平时就是当前武器的 UI：画这把武器的图标（柴刀/撬棍/工兵铲/火把），不再是固定挥砍图标
			var brk0: bool = player != null and player.is_weapon_broken(kind)
			_draw_weapon_icon(c, kind, fc + Vector2(0.0, -19.0), 0.94, Color(0.96, 0.92, 0.80) if not brk0 else Color(0.55, 0.50, 0.46))
		var albl := String(gi.get("action", "挥砍")) if gather_active else ("徒手" if kind == "unarmed" else String(WEP_NAMES.get(kind, kind)))
		_draw_outlined(c, Vector2(fc.x - 45.0, fc.y + 28.0), albl, 23, Color(0.72, 1.0, 0.54) if gather_active else Color(0.98, 0.94, 0.82), HORIZONTAL_ALIGNMENT_CENTER, 90.0, 5)
		if interact_active:
			# 拾取/搜尸：不再画耐久条，改为一行小字提示
			_draw_outlined(c, Vector2(fc.x - 58.0, fc.y + 62.0), "按主键 · 动手", 14, Color(0.88, 0.98, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 116.0, 3)
		else:
			# 键下一条耐久条（LDoE 醒目标识）
			var bw := 112.0 if gather_active else 88.0
			var bh := 10.0 if gather_active else 6.0
			var bx := fc.x - bw * 0.5
			var by := fc.y + (52.0 if gather_active else 50.0)
			c.draw_rect(Rect2(bx - 2, by - 2, bw + 4, bh + 4), Color(0.0, 0.0, 0.0, 0.72))
			var dcol := Color(0.42, 0.90, 0.40) if float(gi.get("ratio", 1.0)) > 0.5 else (Color(0.96, 0.76, 0.22) if float(gi.get("ratio", 1.0)) > 0.2 else Color(0.96, 0.30, 0.24))
			c.draw_rect(Rect2(bx, by, bw * float(gi.get("ratio", 1.0)), bh), dcol)
			if gather_active:
				c.draw_rect(Rect2(fc.x - 42.0, by + 12.0, 84.0, 17.0), Color(0.0, 0.0, 0.0, 0.55))
				var dstr := "徒手 · 不耗耐久" if float(gi.get("max_dur", 0.0)) <= 0.0 else "耐久 %d/%d" % [int(round(float(gi.get("dur", 0)))), int(round(float(gi.get("max_dur", 1))))]
				_draw_outlined(c, Vector2(fc.x - 55.0, by + 25.0), dstr, 13, Color(0.88, 0.98, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 110.0, 3)
	else:
		c.draw_circle(fc, 66.0, Color(0.24, 0.09, 0.06, 0.58))
		c.draw_arc(fc, 66.0, 0.0, TAU, 48, Color(0.96, 0.76, 0.34, 0.55), 2.5, true)
		c.draw_arc(fc, 69.0, 0.0, TAU, 48, Color(1.0, 0.80, 0.38, 0.85 if fire_held else 0.0), 4.0, true)
		var mag := int(info.get("mag", 0))
		var res := int(info.get("reserve", 0))
		var reloading := bool(info.get("reloading", false))
		var rp := float(info.get("reload_p", 0.0))
		var bolting := bool(info.get("bolting", false))
		var bp := float(info.get("bolt_p", 0.0))
		# v0.83.2 主键平时也是当前枪的 UI：顶部画当前枪图标
		_draw_weapon_icon(c, kind, fc + Vector2(0.0, -51.0), 0.43, Color(0.94, 0.90, 0.80))
		if bolting:
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y - 18.0), "拉栓", 22, Color(1.0, 0.84, 0.40), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y + 22.0), "%d%%" % int(bp * 100.0), 24, Color(0.99, 0.95, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
			c.draw_arc(fc, 70.5, -PI * 0.5, -PI * 0.5 + TAU * bp, 40, Color(1.0, 0.82, 0.34, 0.95), 4.0, true)
		elif reloading:
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y - 18.0), "换弹中", 20, Color(1.0, 0.84, 0.40), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y + 22.0), "%d%%" % int(rp * 100.0), 25, Color(0.99, 0.95, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 5)
		else:
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y - 19.0), "开火", 18, Color(0.96, 0.86, 0.70), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 4)
			var ncol := Color(1.0, 0.48, 0.34) if mag == 0 else Color(1.0, 0.96, 0.88)
			_draw_outlined(c, Vector2(fc.x - 50.0, fc.y + 16.0), str(mag), 30, ncol, HORIZONTAL_ALIGNMENT_CENTER, 100.0, 6)
		c.draw_string(font, Vector2(fc.x - 50.0, fc.y + 35.0), "备弹 %d" % res, HORIZONTAL_ALIGNMENT_CENTER, 100.0, 14, Color(0.88, 0.84, 0.74, 0.88))
		var bw := 88.0
		c.draw_style_box(_bar_bg, Rect2(fc.x - bw * 0.5, fc.y + 44.0, bw, 6.0))
		var ratio := (float(mag) / maxf(float(info.get("mag_max", 30)), 1.0)) if not (reloading or bolting) else (rp if reloading else bp)
		if ratio > 0.01:
			c.draw_rect(Rect2(fc.x - bw * 0.5, fc.y + 44.0, bw * clampf(ratio, 0.0, 1.0), 6.0), Color(1.0, 0.78, 0.32) if (reloading or bolting) else Color(0.92, 0.70, 0.30))

	# 4) 换弹圆键（仅枪械；建造模式下隐藏不挡面板）
	if is_gun and not build_open:
		var rc := _reload_c()
		var is_rl := bool(info.get("reloading", false))
		var mag_full := int(info.get("mag", 0)) >= int(info.get("mag_max", 1))
		_draw_round_btn(c, rc, 40.0, "换弹", "", rc, false, is_rl, mag_full)
		if is_rl:
			var rp2 := float(info.get("reload_p", 0.0))
			c.draw_arc(rc, 45.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(rp2, 0.0, 1.0), 40, Color(1.0, 0.80, 0.32, 0.96), 4.5, true)

		# 5) 瞄准切换圆键（仅枪械）
		var ac := _aim_c()
		var aim_on := bool(info.get("aim", false))
		_draw_round_btn(c, ac, 38.0, "", "", ac, aim_on, false, false)
		var acol := Color(1.0, 0.82, 0.40) if aim_on else Color(0.90, 0.88, 0.80)
		c.draw_arc(ac + Vector2(0, -5), 11.0, 0.0, TAU, 28, acol, 2.2, true)
		for d in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
			c.draw_line(ac + Vector2(0, -5) + d * 9.0, ac + Vector2(0, -5) + d * 16.0, acol, 2.2)
		_draw_outlined(c, Vector2(ac.x - 36.0, ac.y + 27.0), "瞄准", 14, acol, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 4)

	# 6) toast
	if _toast_t > 0.0 and _toast != "":
		var a := clampf(_toast_t / 0.4, 0.0, 1.0)
		# v0.83.4 右上换成小地图后顶部中央可用宽度变窄：长提示自动缩字号，居中在「生命条右缘 ~ 地图左缘」之间
		var fsz := 20
		var tw := font.get_string_size(_toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		if tw > 470.0:
			fsz = maxi(12, int(floor(20.0 * 470.0 / tw)))
			tw = font.get_string_size(_toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var bx := 690.0 - (tw + 44.0) * 0.5
		var by := 68.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.06, 0.06, 0.68 * a)
		sb.set_corner_radius_all(16)
		c.draw_style_box(sb, Rect2(bx, by, tw + 44.0, 36.0))
		_draw_outlined(c, Vector2(bx, by + 25.0), _toast, fsz, Color(0.99, 0.92, 0.76, a), HORIZONTAL_ALIGNMENT_CENTER, tw + 44.0, 4)

func _draw_blade_or_fist(c: Control, p: Vector2, kind: String) -> void:
	if kind != "machete":
		# LDoE 普通攻击键：拳头图标（区别于靠近资源时的当前工具图标）
		c.draw_circle(p + Vector2(1, -3), 14.0, Color(0.88, 0.73, 0.57))
		for fi in 4:
			c.draw_circle(p + Vector2(-10.0 + float(fi) * 7.0, -14.0), 4.6, Color(0.90, 0.76, 0.60))
		c.draw_circle(p + Vector2(-12.0, 1.0), 5.5, Color(0.84, 0.69, 0.53))
		c.draw_rect(Rect2(p + Vector2(-11, 8), Vector2(24, 13)), Color(0.34, 0.32, 0.28))
	else:
		_draw_machete_icon(c, p, 1.05, Color(0.95, 0.90, 0.76))

## v0.86 主键「搜尸」图标：一个小骷髅（头骨 + 下颌 + 眼窝）
func _draw_corpse_icon(c: Control, p: Vector2, col: Color) -> void:
	c.draw_circle(p + Vector2(0.0, -5.0), 16.0, col)
	c.draw_rect(Rect2(p.x - 10.0, p.y + 7.0, 20.0, 9.0), col, true)
	c.draw_rect(Rect2(p.x - 6.0, p.y + 16.0, 12.0, 5.0), col, true)
	c.draw_circle(p + Vector2(-5.5, -5.0), 3.6, Color(0.10, 0.09, 0.08))
	c.draw_circle(p + Vector2(5.5, -5.0), 3.6, Color(0.10, 0.09, 0.08))
	c.draw_rect(Rect2(p.x - 1.5, p.y + 3.0, 3.0, 5.0), Color(0.10, 0.09, 0.08), true)


func _draw_weapon_icon(c: Control, kind: String, p: Vector2, sc: float, col: Color) -> void:
	match kind:
		"machete":
			_draw_machete_icon(c, p, sc, col)
		"rifle":
			_draw_rifle_icon(c, p, sc, col)
		"shotgun":
			_draw_shotgun_icon(c, p, sc)
		"pistol":
			_draw_pistol_icon(c, p, sc, col)
		"uzi":
			_draw_uzi_icon(c, p, sc, col)
		"stone_axe":
			_draw_stone_axe_icon(c, p, sc, col)
		"stone_pickaxe":
			_draw_pickaxe_icon(c, p, sc, col)
		"crowbar":
			_draw_crowbar_icon(c, p, sc, col)
		"shovel":
			_draw_shovel_icon(c, p, sc, col)
		"torch":
			_draw_torch_icon(c, p, sc)
		_:
			_draw_blade_or_fist(c, p, kind)

func _draw_uzi_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	c.draw_rect(Rect2(p + Vector2(-20.0, -7.0) * sc, Vector2(34.0, 13.0) * sc), col)
	c.draw_rect(Rect2(p + Vector2(-27.0, -5.0) * sc, Vector2(8.0, 5.0) * sc), col.darkened(0.25))
	c.draw_rect(Rect2(p + Vector2(-15.0, 5.0) * sc, Vector2(8.0, 18.0) * sc), col.darkened(0.2))
	c.draw_rect(Rect2(p + Vector2(5.0, 5.0) * sc, Vector2(6.0, 12.0) * sc), col.darkened(0.22))
	c.draw_rect(Rect2(p + Vector2(13.0, -4.5) * sc, Vector2(13.0, 6.0) * sc), col.darkened(0.1))
	c.draw_rect(Rect2(p + Vector2(25.0, -3.5) * sc, Vector2(8.0, 4.0) * sc), col.darkened(0.3))

func _draw_stone_axe_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	c.draw_line(p + Vector2(-17, 18) * sc, p + Vector2(14, -19) * sc, Color(0.50, 0.35, 0.20), 5.5 * sc, true)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(2, -25) * sc, p + Vector2(23, -24) * sc, p + Vector2(25, -7) * sc, p + Vector2(8, -6) * sc]), Color(0.68, 0.69, 0.66))

func _draw_pickaxe_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	c.draw_line(p + Vector2(-18, 19) * sc, p + Vector2(13, -17) * sc, Color(0.50, 0.35, 0.20), 5.5 * sc, true)
	c.draw_colored_polygon(PackedVector2Array([
		p + Vector2(-6, -24) * sc, p + Vector2(12, -31) * sc, p + Vector2(31, -12) * sc,
		p + Vector2(27, -7) * sc, p + Vector2(11, -21) * sc, p + Vector2(-2, -17) * sc]), Color(0.68, 0.70, 0.69))

func _draw_crowbar_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	c.draw_line(p + Vector2(-20, 21) * sc, p + Vector2(17, -21) * sc, Color(0.70, 0.25, 0.19), 5.0 * sc, true)
	c.draw_line(p + Vector2(17, -21) * sc, p + Vector2(25, -13) * sc, Color(0.74, 0.30, 0.22), 5.0 * sc, true)
	c.draw_line(p + Vector2(-20, 21) * sc, p + Vector2(-14, 21) * sc, Color(0.5, 0.2, 0.16), 5.0 * sc, true)

func _draw_shovel_icon(c: Control, p: Vector2, sc: float, col: Color) -> void:
	c.draw_line(p + Vector2(-21, 22) * sc, p + Vector2(9, -12) * sc, Color(0.52, 0.36, 0.20), 5.0 * sc, true)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(4, -16) * sc, p + Vector2(24, -26) * sc, p + Vector2(30, -6) * sc, p + Vector2(14, 6) * sc]), Color(0.66, 0.67, 0.64))
	c.draw_line(p + Vector2(-25, 18) * sc, p + Vector2(-17, 26) * sc, Color(0.42, 0.30, 0.18), 5.0 * sc, true)

func _draw_torch_icon(c: Control, p: Vector2, sc: float) -> void:
	c.draw_line(p + Vector2(-17, 20) * sc, p + Vector2(11, -13) * sc, Color(0.48, 0.32, 0.18), 6.5 * sc, true)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(6, -12) * sc, p + Vector2(24, -16) * sc, p + Vector2(23, -30) * sc, p + Vector2(13, -35) * sc, p + Vector2(9, -24) * sc]), Color(1.0, 0.62, 0.16))
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(11, -14) * sc, p + Vector2(20, -17) * sc, p + Vector2(18, -26) * sc]), Color(1.0, 0.92, 0.45))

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


# ———————————————— 生存背包 / 补给制作 / 拾取信息 / 木箱标记 ————————————————
func _bandage_c() -> Vector2:
	return Vector2(_w - 346.0, _h - 162.0)

func _bag_c() -> Vector2:
	# v0.87 按《地球末日生存》底部功能图标行口径：背包圆键放在屏幕下方偏右（不再挂左侧摇杆上方）
	return Vector2(_w - 310.0, _h - 62.0)

func _map_btn_c() -> Vector2:
	# v0.89 世界地图独立入口：底部功能图标行、背包键左侧；右上角小地图只做显示不可点
	return Vector2(_w - 570.0, _h - 62.0)

func _bag_panel_rect() -> Rect2:
	return Rect2(_w * 0.5 - 550.0, _h * 0.5 - 320.0, 1100.0, 640.0)

func _bag_close_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + pr.size.x - 104.0, pr.position.y + 16.0, 80.0, 40.0)

## 顶部箱子页签：0 道具（物品格 + 人物装备） / 1 制作（就地配方卡片）
func _bag_tab_rect(i: int) -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 24.0 + float(i) * 176.0, pr.position.y + 56.0, 168.0, 36.0)

# —— 左侧：4 列 × 5 行物品格 ——
func _bag_grid_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 104.0, 392.0, 492.0)

func _bag_cell_rect(i: int) -> Rect2:
	var pr := _bag_panel_rect()
	var col := i % 4
	var row := int(i / 4)
	return Rect2(pr.position.x + 24.0 + float(col) * 100.0, pr.position.y + 104.0 + float(row) * 100.0, 92.0, 92.0)

func _bag_sort_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 604.0, 116.0, 32.0)

func _bag_filter_btn_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 148.0, pr.position.y + 604.0, 108.0, 32.0)

func _bag_cap_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 264.0, pr.position.y + 604.0, 152.0, 32.0)

# —— 选中物品的详情浮层（盖在左格区上，照实机） ——
func _bag_detail_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 104.0, 392.0, 492.0)

func _bag_detail_btn_rect(which: int) -> Rect2:
	var dc := _bag_detail_rect()
	var x := dc.position.x + 22.0
	if which == 0:
		return Rect2(x, dc.position.y + dc.size.y - 124.0, dc.size.x - 44.0, 46.0)
	return Rect2(x, dc.position.y + dc.size.y - 68.0, dc.size.x - 44.0, 46.0)

func _bag_detail_close_rect() -> Rect2:
	var dc := _bag_detail_rect()
	return Rect2(dc.position.x + dc.size.x - 84.0, dc.position.y + 12.0, 70.0, 30.0)

# —— 筛选浮层 ——
func _bag_filter_popup_rect() -> Rect2:
	return _bag_detail_rect()

func _bag_filter_rect(i: int) -> Rect2:
	var fp := _bag_filter_popup_rect()
	return Rect2(fp.position.x + 20.0, fp.position.y + 66.0 + float(i) * 88.0, fp.size.x - 40.0, 76.0)

func _bag_filter_close_rect() -> Rect2:
	var fp := _bag_filter_popup_rect()
	return Rect2(fp.position.x + fp.size.x - 84.0, fp.position.y + 12.0, 70.0, 30.0)

# —— 右侧：人物实时预览 + 8 个装备槽（左列 头盔/护甲/鞋子/裤子，右列 主武器/副武器/背包/挂饰） ——
func _bag_char_panel_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 430.0, pr.position.y + 56.0, 646.0, 530.0)

func _bag_preview_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 624.0, pr.position.y + 92.0, 270.0, 430.0)

func _bag_gear_equip_slot(gid: String) -> String:
	return "armor" if String(Player3D.GEAR_DEFS[gid]["slot"]) == "vest" else "pants"

func _bag_equip_slot_rect(slot: String) -> Rect2:
	var pr := _bag_panel_rect()
	var row: int = Player3D.EQUIP_LEFT.find(slot)
	var xoff := 446.0
	if row < 0:
		row = Player3D.EQUIP_RIGHT.find(slot)
		xoff = 922.0
	if row < 0:
		row = 0
	return Rect2(pr.position.x + xoff, pr.position.y + 150.0 + float(row) * 78.0, 150.0, 70.0)

func _bag_gear_btn_rect(i: int) -> Rect2:
	var gid := String(Player3D.GEAR_ORDER[i])
	var r := _bag_equip_slot_rect(_bag_gear_equip_slot(gid))
	return Rect2(r.position.x + r.size.x - 86.0, r.position.y + 38.0, 80.0, 28.0)

# —— 主 / 副武器选择浮层（点主武器/副武器槽或底栏「主副武器」打开） ——
func _bag_wep_popup_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 100.0, 1052.0, 496.0)

func _bag_wep_open_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 430.0, pr.position.y + 604.0, 132.0, 32.0)

func _bag_attr_rect() -> Rect2:
	var pr := _bag_panel_rect()
	return Rect2(pr.position.x + 574.0, pr.position.y + 604.0, 110.0, 32.0)

func _bag_wep_row_rect(i: int) -> Rect2:
	var pp := _bag_wep_popup_rect()
	var col := i % 2
	var row := int(i / 2)
	return Rect2(pp.position.x + 20.0 + float(col) * 512.0, pp.position.y + 64.0 + float(row) * 84.0, 500.0, 76.0)

func _bag_wep_btn_rect(i: int, s: int) -> Rect2:
	var r := _bag_wep_row_rect(i)
	return Rect2(r.position.x + r.size.x - 144.0 + float(s) * 68.0, r.position.y + 22.0, 62.0, 32.0)

func _bag_wep_close_rect() -> Rect2:
	var pp := _bag_wep_popup_rect()
	return Rect2(pp.position.x + pp.size.x - 106.0, pp.position.y + 12.0, 92.0, 34.0)


# v0.83 背包右侧人物预览：独立 SubViewport 渲染一个与主角同款的 Humanoid，穿脱装备实时同步
func _setup_bag_preview() -> void:
	_bag_pv_vp = SubViewport.new()
	_bag_pv_vp.name = "BagPreviewVP"
	_bag_pv_vp.size = Vector2i(270, 430)
	_bag_pv_vp.own_world_3d = true
	_bag_pv_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_bag_pv_vp.transparent_bg = false
	add_child(_bag_pv_vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.050, 0.058, 0.054)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.82, 0.78)
	env.ambient_light_energy = 1.0
	we.environment = env
	_bag_pv_vp.add_child(we)
	var dl := DirectionalLight3D.new()
	dl.light_energy = 1.3
	dl.rotation_degrees = Vector3(-32.0, 24.0, 0.0)
	_bag_pv_vp.add_child(dl)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0.0, 1.04, 3.95)
	_bag_pv_vp.add_child(cam)
	cam.look_at(Vector3(0.0, 0.90, 0.0))
	cam.current = true
	_bag_pv_model = Humanoid.new()
	_bag_pv_model.name = "PreviewSurvivor"
	_bag_pv_vp.add_child(_bag_pv_model)
	_bag_pv_model.hide_backpack = true
	_bag_pv_model.build("player")
	_bag_pv_model.rotation.y = PI   # 游戏里主角面朝 -Z，预览转 180° 面向镜头看正面
	if _bag_pv_model._shadow != null:
		_bag_pv_model._shadow.visible = false


func _bag_preview_sync() -> void:
	if _bag_pv_model == null or player == null:
		return
	_bag_pv_model.set_gear("vest", String(player.gear_on.get("vest", "")))
	_bag_pv_model.set_gear("shorts", String(player.gear_on.get("shorts", "")))


func open_bag() -> void:
	if build_open:
		trigger_ui("toggle_build")
	if attr_open:
		attr_open = false
	station_open = false
	bag_open = true
	bag_tab = 0
	bag_filter = 0
	bag_discard_arm = ""
	bag_discard_arm_t = 0.0
	bag_detail_open = false
	bag_filter_open = false
	bag_wep_open = false
	bag_wep_slot = -1
	bag_sel = ""
	if player != null:
		var es: Array = player.bag_entries()
		bag_sel = String(es[0]["id"]) if es.size() > 0 else ""
	_bag_preview_sync()
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO


func close_bag() -> void:
	bag_open = false
	bag_discard_arm = ""
	bag_discard_arm_t = 0.0
	bag_sel = ""
	bag_detail_open = false
	bag_filter_open = false
	bag_wep_open = false
	bag_wep_slot = -1
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO


func toggle_bag() -> void:
	if bag_open:
		close_bag()
	else:
		open_bag()


# ———————————————— v0.76 人物属性面板 ————————————————
func _attr_panel_rect() -> Rect2:
	return Rect2(_w * 0.5 - 360.0, _h * 0.5 - 252.0, 720.0, 504.0)

func _attr_close_rect() -> Rect2:
	var pr := _attr_panel_rect()
	return Rect2(pr.position.x + pr.size.x - 118.0, pr.position.y + 20.0, 94.0, 42.0)

func _attr_cat_rect(i: int) -> Rect2:
	var pr := _attr_panel_rect()
	var w := (pr.size.x - 56.0 - 7.0 * 6.0) / 8.0
	return Rect2(pr.position.x + 28.0 + float(i) * (w + 6.0), pr.position.y + 72.0, w, 38.0)

func _attr_row_rect(k: int) -> Rect2:
	var pr := _attr_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 156.0 + float(k) * 36.0, pr.size.x - 48.0, 34.0)

func _attr_pager_rect(which: int) -> Rect2:
	var pr := _attr_panel_rect()
	return Rect2(pr.position.x + 28.0 + float(which) * 88.0, pr.position.y + pr.size.y - 54.0, 80.0, 34.0)

func _attr_tab_rect(i: int) -> Rect2:
	var pr := _attr_panel_rect()
	return Rect2(pr.position.x + 104.0 + float(i) * 92.0, pr.position.y + 16.0, 86.0, 38.0)


func open_attr(tab: int = 1) -> void:
	if bag_open:
		close_bag()
	station_open = false
	if build_open:
		trigger_ui("toggle_build")
	attr_tab = clampi(tab, 0, 1)
	attr_open = true
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO

func close_attr() -> void:
	attr_open = false
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO

func toggle_attr() -> void:
	if attr_open:
		close_attr()
	else:
		open_attr()

func _attr_click(pos: Vector2) -> bool:
	if _attr_close_rect().has_point(pos) or not _attr_panel_rect().has_point(pos):
		close_attr()
		return true
	for ti in 2:
		if _attr_tab_rect(ti).has_point(pos):
			attr_tab = ti
			return true
	if attr_tab == 0:
		return true
	for ci in ATTRS.CATS.size():
		if _attr_cat_rect(ci).has_point(pos):
			if attr_cat != ci:
				attr_cat = ci
				attr_page = 0
			return true
	var pc: int = ATTRS.page_count(attr_cat)
	if pc > 1:
		if _attr_pager_rect(0).has_point(pos) and attr_page > 0:
			attr_page -= 1
		elif _attr_pager_rect(1).has_point(pos) and attr_page < pc - 1:
			attr_page += 1
	return true

func _draw_attr_panel(c: Control) -> void:
	c.draw_rect(Rect2(0.0, 0.0, _w, _h), Color(0.02, 0.025, 0.02, 0.58))
	var pr := _attr_panel_rect()
	c.draw_style_box(_sb_panel, pr)
	# 标题「角色」+ 两页签「三围 / 属性」（参考 2D 版《废土孤影》的角色面板）
	_draw_outlined(c, pr.position + Vector2(28.0, 44.0), "角色", 26, Color(0.99, 0.93, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var tab_names := ["三围", "属性"]
	for i in 2:
		var tr := _attr_tab_rect(i)
		var on_t := (attr_tab == i)
		c.draw_rect(tr, Color(0.34, 0.28, 0.12, 0.96) if on_t else Color(0.12, 0.13, 0.12, 0.96))
		c.draw_rect(tr, Color(1.0, 0.82, 0.38, 0.9) if on_t else Color(0.6, 0.6, 0.55, 0.35), false, 2.0)
		_draw_outlined(c, Vector2(tr.position.x, tr.position.y + 26.0), tab_names[i], 19, Color(1.0, 0.92, 0.66) if on_t else Color(0.80, 0.80, 0.76), HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, 3)
	var cr := _attr_close_rect()
	c.draw_style_box(_sb_card, cr)
	_draw_outlined(c, Vector2(cr.position.x, cr.position.y + 29.0), "关闭", 20, Color(1.0, 0.86, 0.62), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, 4)
	if attr_tab == 0:
		_draw_attr_sanwei(c, pr)
		return
	_draw_outlined(c, pr.position + Vector2(288.0, 42.0), "8 大类 · 灰「—」为 3D 未启用", 15, Color(0.72, 0.74, 0.64), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	for i in ATTRS.CATS.size():
		var tr := _attr_cat_rect(i)
		var on := (attr_cat == i)
		c.draw_rect(tr, Color(0.34, 0.28, 0.12, 0.96) if on else Color(0.12, 0.13, 0.12, 0.96))
		c.draw_rect(tr, Color(1.0, 0.82, 0.38, 0.9) if on else Color(0.6, 0.6, 0.55, 0.35), false, 2.0)
		_draw_outlined(c, Vector2(tr.position.x, tr.position.y + 26.0), String(ATTRS.CATS[i]["name"]), 18, Color(1.0, 0.92, 0.66) if on else Color(0.80, 0.80, 0.76), HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, 3)
	# 表头
	var hx := pr.position.x + 24.0
	var hy := pr.position.y + 140.0
	c.draw_string(font, Vector2(hx + 12.0, hy), "属性", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.66, 0.64, 0.52))
	c.draw_string(font, Vector2(hx + 118.0, hy), "子项", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.66, 0.64, 0.52))
	c.draw_string(font, Vector2(hx + 288.0, hy), "当前值", HORIZONTAL_ALIGNMENT_RIGHT, 110.0, 14, Color(0.66, 0.64, 0.52))
	c.draw_string(font, Vector2(hx + 420.0, hy), "管什么", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.66, 0.64, 0.52))
	var rows: Array = ATTRS.rows_of(attr_cat)
	var pc: int = ATTRS.page_count(attr_cat)
	attr_page = clampi(attr_page, 0, pc - 1)
	var start := attr_page * ATTRS.ROWS_PER_PAGE
	for k in ATTRS.ROWS_PER_PAGE:
		var idx := start + k
		if idx >= rows.size():
			break
		var row: Dictionary = rows[idx]
		var rr := _attr_row_rect(k)
		if k % 2 == 0:
			c.draw_rect(rr, Color(0.12, 0.13, 0.10, 0.55))
		_draw_outlined(c, Vector2(rr.position.x + 12.0, rr.position.y + 23.0), String(row["group"]), 16, Color(0.90, 0.78, 0.48), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		_draw_outlined(c, Vector2(rr.position.x + 118.0, rr.position.y + 23.0), String(row["name"]), 16, Color(0.90, 0.90, 0.82), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		var vt := String(ATTRS.value_text(player, row))
		var on2 := bool(row.get("on", true))
		_draw_outlined(c, Vector2(rr.position.x + 288.0, rr.position.y + 23.0), vt, 16, Color(0.98, 0.95, 0.82) if on2 else Color(0.52, 0.52, 0.46), HORIZONTAL_ALIGNMENT_RIGHT, 110.0, 3)
		c.draw_string(font, Vector2(rr.position.x + 420.0, rr.position.y + 23.0), String(row.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.68, 0.68, 0.58))
	if pc > 1:
		for b in 2:
			var pgr := _attr_pager_rect(b)
			c.draw_rect(pgr, Color(0.14, 0.15, 0.12, 0.95))
			c.draw_rect(pgr, Color(0.50, 0.46, 0.32, 0.9), false, 2.0)
			_draw_outlined(c, Vector2(pgr.position.x, pgr.position.y + 24.0), "上一页" if b == 0 else "下一页", 16, Color(0.92, 0.86, 0.62), HORIZONTAL_ALIGNMENT_CENTER, pgr.size.x, 3)
		_draw_outlined(c, Vector2(pr.position.x + 208.0, pr.position.y + pr.size.y - 29.0), "%d / %d 页" % [attr_page + 1, pc], 17, Color(0.92, 0.86, 0.62), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	_draw_outlined(c, Vector2(pr.position.x + 300.0, pr.position.y + pr.size.y - 29.0), "共 %d 项 · 灰「—」为 3D 尚未启用" % rows.size(), 15, Color(0.66, 0.66, 0.56), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)


func _draw_attr_sanwei(c: Control, pr: Rect2) -> void:
	# v0.83.6 三围页（照 2D 版《废土孤影》角色面板：彩色徽章 + 名称 + Lv + 经验条，经验「已得/需要」写在条里）
	_draw_outlined(c, pr.position + Vector2(288.0, 42.0), "三围等级 · 每 100 熟练度升 1 级", 15, Color(0.72, 0.74, 0.64), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	var rows := [
		["combat", "战斗", Color(0.88, 0.38, 0.26), Color(0.96, 0.62, 0.46), Color(0.30, 0.13, 0.10), "击杀丧尸 +25 熟练度"],
		["craft", "制作", Color(0.86, 0.64, 0.28), Color(0.98, 0.86, 0.52), Color(0.28, 0.20, 0.08), "工作台制作出货 +12 熟练度"],
		["gather", "采集", Color(0.42, 0.70, 0.36), Color(0.70, 0.92, 0.60), Color(0.12, 0.24, 0.12), "采集完成 +10 + 数量×5 熟练度"],
	]
	var y0 := pr.position.y + 110.0
	var step := 108.0
	for i in rows.size():
		var kind := String(rows[i][0])
		var c1: Color = rows[i][2]
		var c2: Color = rows[i][3]
		var c_dk: Color = rows[i][4]
		var y := y0 + float(i) * step
		var total := int(player.prof_exp.get(kind, 0)) if player != null else 0
		var lv := 1 + total / Player3D.PROF_LEVEL_EXP
		var got := total % Player3D.PROF_LEVEL_EXP
		var need := Player3D.PROF_LEVEL_EXP
		# 行底
		c.draw_rect(Rect2(pr.position.x + 28.0, y, pr.size.x - 56.0, 82.0), Color(0.10, 0.11, 0.09, 0.55))
		# 徽章 56×56
		var bg := Rect2(pr.position.x + 44.0, y + 13.0, 56.0, 56.0)
		c.draw_rect(bg.grow(3.0), Color(0.02, 0.02, 0.02, 0.9))
		c.draw_rect(bg, c_dk, true)
		c.draw_rect(bg.grow(-4.0), Color(c1.r, c1.g, c1.b, 0.26), true)
		c.draw_rect(bg, c1, false, 2.0)
		if kind == "combat":
			_draw_weapon_icon(c, "machete", bg.get_center() + Vector2(0.0, -2.0), 0.78, Color(1.0, 0.95, 0.90))
		elif kind == "gather":
			_draw_weapon_icon(c, "stone_axe", bg.get_center() + Vector2(0.0, -2.0), 0.78, Color(1.0, 0.95, 0.90))
		else:
			_draw_surv_icon(c, "parts", bg.get_center() + Vector2(0.0, -1.0), 0.82)
		# 名称 + 等级
		_draw_outlined(c, Vector2(pr.position.x + 122.0, y + 44.0), String(rows[i][1]), 26, c2.lightened(0.15), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		_draw_outlined(c, Vector2(pr.position.x + 216.0, y + 45.0), "Lv.%d" % lv, 28, Color(0.98, 0.94, 0.82), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		_draw_outlined(c, Vector2(pr.position.x + 122.0, y + 70.0), String(rows[i][5]), 14, Color(0.68, 0.68, 0.58), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		# 经验条：数值写在条里 + 四等分刻度（参考 2D）
		var bx := pr.position.x + 336.0
		var bw := pr.size.x - 336.0 - 44.0
		var bh := 24.0
		var bar := Rect2(bx, y + 18.0, bw, bh)
		c.draw_rect(bar.grow(2.0), Color(0.02, 0.02, 0.02, 0.95), true)
		c.draw_rect(bar, Color(0.13, 0.14, 0.11, 0.96), true)
		var r := clampf(float(got) / float(maxi(need, 1)), 0.0, 1.0)
		if r > 0.0:
			var fw := maxf(bar.size.x * r, 3.0)
			c.draw_rect(Rect2(bx, y + 18.0, fw, bh), c1, true)
			c.draw_rect(Rect2(bx, y + 18.0, fw, 4.0), Color(c2.r, c2.g, c2.b, 0.55), true)
			c.draw_rect(Rect2(bx, y + 18.0 + bh - 3.0, fw, 3.0), Color(0.0, 0.0, 0.0, 0.28), true)
		for k in 3:
			c.draw_rect(Rect2(bx + bw * float(k + 1) / 4.0, y + 18.0, 1.5, bh), Color(0.0, 0.0, 0.0, 0.24), true)
		c.draw_rect(bar.grow(2.0), Color(0.42, 0.39, 0.29, 0.95), false, 1.5)
		_draw_outlined(c, Vector2(bx, y + 36.0), "%d / %d" % [got, need], 15, Color(0.98, 0.96, 0.88), HORIZONTAL_ALIGNMENT_CENTER, bw, 3)
		_draw_outlined(c, Vector2(bx, y + 61.0), "累计熟练度 %d" % total, 13, Color(0.62, 0.62, 0.52), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)


func push_pickup(text: String, col: Color) -> void:
	_pickup_feed.push_front({"text": text, "col": col, "t": 2.8})
	while _pickup_feed.size() > 4:
		_pickup_feed.pop_back()


func _bag_entries_all() -> Array:
	return player.bag_entries() if player != null else []


func _bag_visible_entries() -> Array:
	var out: Array = []
	var cat := String(BAG_FILTER_CATS[clampi(bag_filter, 0, BAG_FILTER_CATS.size() - 1)])
	for e in _bag_entries_all():
		if cat == "" or String(e["cat"]) == cat:
			out.append(e)
	return out


func _bag_entry_by_id(id: String) -> Dictionary:
	if id == "":
		return {}
	for e in _bag_entries_all():
		if String(e["id"]) == id:
			return e
	return {}


func _bag_click(pos: Vector2) -> bool:
	if _bag_close_rect().has_point(pos) or not _bag_panel_rect().has_point(pos):
		close_bag()
		return true
	if _bag_tab_rect(0).has_point(pos):
		return true

	# —— 背包页（左格位 + 右人物与装备槽；背包里不做制作，制作去工作台） ——
	if bag_wep_open:
		if _bag_wep_close_rect().has_point(pos) or not _bag_wep_popup_rect().has_point(pos):
			bag_wep_open = false
			return true
		for wi in WEP_PICK_ORDER.size():
			for si in 2:
				if _bag_wep_btn_rect(wi, si).has_point(pos):
					var wk := String(WEP_PICK_ORDER[wi])
					flash_button("wep_%s_%d" % [wk, si], 0.24)
					bag_wep_open = false
					trigger_ui("set_slot:%d:%s" % [si, wk])
					return true
		return true
	if bag_detail_open:
		if _bag_detail_close_rect().has_point(pos) or not _bag_detail_rect().has_point(pos):
			bag_detail_open = false
			bag_discard_arm = ""
			bag_discard_arm_t = 0.0
			return true
		var de := _bag_entry_by_id(bag_sel)
		if de.is_empty():
			bag_detail_open = false
			return true
		if bool(de["usable"]) and _bag_detail_btn_rect(0).has_point(pos):
			var uk := bag_sel
			close_bag()
			trigger_ui("use_bandage" if uk == "bandage" else "use_food")
			return true
		if bool(de["equip"]) and _bag_detail_btn_rect(0).has_point(pos):
			flash_button("bag_primary", 0.24)
			trigger_ui("gear_toggle:" + bag_sel)
			return true
		if not bool(de["equip"]) and _bag_detail_btn_rect(1).has_point(pos):
			if bag_discard_arm == bag_sel and bag_discard_arm_t > 0.0:
				bag_discard_arm = ""
				bag_discard_arm_t = 0.0
				bag_detail_open = false
				flash_button("bag_discard_ok", 0.24)
				trigger_ui("bag_discard:" + bag_sel)
			else:
				bag_discard_arm = bag_sel
				bag_discard_arm_t = 2.5
				show_toast("再点一次确认丢弃「%s」×%d" % [String(de["name"]), int(de["count"])])
			return true
		return true
	if bag_filter_open:
		for fi in BAG_FILTER_NAMES.size():
			if _bag_filter_rect(fi).has_point(pos):
				bag_filter = fi
				bag_filter_open = false
				flash_button("bag_filter_%d" % fi, 0.20)
				var cur_vis := _bag_visible_entries()
				var still := false
				for e in cur_vis:
					if String(e["id"]) == bag_sel:
						still = true
				if not still:
					bag_sel = String(cur_vis[0]["id"]) if cur_vis.size() > 0 else ""
				return true
		if _bag_filter_close_rect().has_point(pos) or not _bag_filter_popup_rect().has_point(pos):
			bag_filter_open = false
		return true

	if _bag_sort_rect().has_point(pos):
		flash_button("bag_sort", 0.24)
		trigger_ui("bag_sort")
		return true
	if _bag_filter_btn_rect().has_point(pos):
		flash_button("bag_filter_btn", 0.20)
		bag_filter_open = true
		return true
	if _bag_wep_open_rect().has_point(pos):
		bag_wep_open = true
		bag_wep_slot = -1
		return true
	if _bag_attr_rect().has_point(pos):
		flash_button("attr", 0.22)
		toggle_attr()
		return true
	# 8 装备槽上的「制作 / 穿上 / 脱下」按钮
	for gi in Player3D.GEAR_ORDER.size():
		if _bag_gear_btn_rect(gi).has_point(pos):
			var gid := String(Player3D.GEAR_ORDER[gi])
			flash_button("gear_" + gid, 0.24)
			if player != null and bool(player.gear_owned.get(gid, false)):
				trigger_ui("gear_toggle:" + gid)
			else:
				trigger_ui("gear_craft:" + gid)
			return true
	# 点主武器 / 副武器槽 → 打开武器选择浮层
	for si in 2:
		var sl := "weapon_main" if si == 0 else "weapon_sub"
		if _bag_equip_slot_rect(sl).has_point(pos):
			bag_wep_open = true
			bag_wep_slot = si
			return true
	# 点物品格 → 选中并弹出详情浮层
	var vis_list := _bag_visible_entries()
	for i in vis_list.size():
		if i >= Player3D.BAG_CAPACITY:
			break
		if _bag_cell_rect(i).has_point(pos):
			var cid := String(vis_list[i]["id"])
			bag_sel = cid
			bag_discard_arm = ""
			bag_discard_arm_t = 0.0
			bag_detail_open = true
			flash_button("bag_cell", 0.18)
			return true
	return true


func _draw_survival_buttons(c: Control) -> void:
	var band_n := int(inv_counts.get("bandage", 0))
	var healing_band := player != null and player.heal_kind == "bandage"
	var bc := _bandage_c()
	_draw_round_btn(c, bc, 36.0, "", "", bc, false, healing_band, band_n == 0 and not healing_band)
	_draw_surv_icon(c, "bandage", bc + Vector2(0.0, -9.0), 0.72)
	_draw_outlined(c, Vector2(bc.x - 40.0, bc.y + 28.0), "包扎" if healing_band else "绷带", 14, Color(0.95, 0.96, 0.90), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 4)
	_draw_outlined(c, Vector2(bc.x + 6.0, bc.y - 22.0), "×%d" % band_n, 15, Color(1.0, 0.92, 0.65) if band_n > 0 else Color(1.0, 0.5, 0.4), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	# v0.87 恢复读条改用与采集相同的世界空间头顶进度条（player.heal_bar），HUD 圆键上不再单独画恢复弧
	if healing_band:
		pass
	elif _flash.has("bandage"):
		c.draw_arc(bc, 40.5, 0.0, TAU, 40, Color(0.55, 1.0, 0.65, 0.85), 3.5, true)

	var map_c := _map_btn_c()
	_draw_round_btn(c, map_c, 35.0, "", "", map_c, world_open, false, false)
	_draw_map_icon(c, map_c + Vector2(0.0, -9.0))
	_draw_outlined(c, Vector2(map_c.x - 40.0, map_c.y + 28.0), "地图", 14, Color(0.95, 0.92, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 4)

	var bag_c := _bag_c()
	_draw_round_btn(c, bag_c, 35.0, "", "", bag_c, bag_open, false, false)
	_draw_bag_icon(c, bag_c + Vector2(0.0, -9.0))
	_draw_outlined(c, Vector2(bag_c.x - 40.0, bag_c.y + 28.0), "背包", 14, Color(0.95, 0.92, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 4)
	if player != null and (player.can_craft("bandage") or player.can_craft("ammo_box")) and not bag_open:
		c.draw_circle(bag_c + Vector2(25.0, -25.0), 6.0, Color(0.42, 1.0, 0.50))

	# v0.83.2 右侧「切换武器」圆键：显示待切换（另一槽）那把武器的 UI（武器图标 + 主/副角标 + 武器名），点一下换枪
	var swc := _switch_btn_c()
	var other_i := 1
	var wslots2: Array = ["machete", "rifle"]
	if player != null:
		wslots2 = player.wep_slots
		other_i = 1 - player.wep_slot
	var okind: String = String(wslots2[other_i]) if other_i < wslots2.size() else ""
	var obroken: bool = Player3D.MELEE_DEFS.has(okind) and player != null and player.is_weapon_broken(okind)
	_draw_round_btn(c, swc, 34.0, "", "", swc, false, false, false)
	if okind != "":
		_draw_weapon_icon(c, okind, swc + Vector2(0.0, -8.0), 0.58, Color(0.94, 0.90, 0.80) if not obroken else Color(0.50, 0.46, 0.42))
	_draw_outlined(c, Vector2(swc.x - 40.0, swc.y + 29.0), "切换", 15, Color(0.95, 0.92, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 4)
	c.draw_rect(Rect2(swc.x - 35.0, swc.y - 33.0, 24.0, 18.0), Color(0.96, 0.76, 0.34, 0.92))
	_draw_outlined(c, Vector2(swc.x - 35.0, swc.y - 19.0), "主" if other_i == 0 else "副", 12, Color(0.12, 0.10, 0.06), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 2)
	_draw_outlined(c, Vector2(swc.x - 50.0, swc.y + 44.0), String(WEP_NAMES.get(okind, okind)) if okind != "" else "空", 12, Color(0.30, 1.0, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 100.0, 3)
	if _flash.has("switch_weapon"):
		c.draw_arc(swc, 39.5, 0.0, TAU, 40, Color(1.0, 0.86, 0.48, 0.85), 3.5, true)



func _draw_bag_icon(c: Control, p: Vector2) -> void:
	var r := Rect2(p.x - 12.0, p.y - 12.0, 24.0, 24.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.52, 0.42, 0.26)
	sb.set_corner_radius_all(4)
	c.draw_style_box(sb, r)
	c.draw_rect(Rect2(p.x - 12.0, p.y - 12.0, 24.0, 8.0), Color(0.40, 0.31, 0.19))
	c.draw_rect(Rect2(p.x - 8.0, p.y - 15.0, 16.0, 3.0), Color(0.34, 0.26, 0.16))
	c.draw_rect(Rect2(p.x - 6.0, p.y + 2.0, 12.0, 7.0), Color(0.42, 0.33, 0.20))


func _draw_surv_icon(c: Control, kind: String, p: Vector2, sc: float = 1.0) -> void:
	match kind:
		"bandage":
			c.draw_rect(Rect2(p.x - 17.0 * sc, p.y - 11.0 * sc, 34.0 * sc, 22.0 * sc), Color(0.95, 0.96, 0.93))
			c.draw_rect(Rect2(p.x - 4.0 * sc, p.y - 8.0 * sc, 8.0 * sc, 16.0 * sc), Color(0.86, 0.20, 0.16))
			c.draw_rect(Rect2(p.x - 10.0 * sc, p.y - 3.0 * sc, 20.0 * sc, 6.0 * sc), Color(0.86, 0.20, 0.16))
		"food":
			c.draw_rect(Rect2(p.x - 12.0 * sc, p.y - 12.0 * sc, 24.0 * sc, 24.0 * sc), Color(0.84, 0.60, 0.25))
			c.draw_rect(Rect2(p.x - 12.0 * sc, p.y - 13.0 * sc, 24.0 * sc, 4.0 * sc), Color(0.76, 0.78, 0.78))
			c.draw_rect(Rect2(p.x - 12.0 * sc, p.y + 9.0 * sc, 24.0 * sc, 3.5 * sc), Color(0.66, 0.68, 0.68))
		"cloth":
			c.draw_rect(Rect2(p.x - 16.0 * sc, p.y - 5.0 * sc, 32.0 * sc, 15.0 * sc), Color(0.46, 0.50, 0.32))
			c.draw_rect(Rect2(p.x - 14.0 * sc, p.y - 12.0 * sc, 28.0 * sc, 10.0 * sc), Color(0.62, 0.66, 0.44))
		"parts":
			c.draw_circle(p, 13.0 * sc, Color(0.62, 0.65, 0.68))
			for k in 8:
				var a := float(k) * TAU / 8.0
				c.draw_rect(Rect2(p.x + cos(a) * 13.0 * sc - 3.0 * sc, p.y + sin(a) * 13.0 * sc - 3.0 * sc, 6.0 * sc, 6.0 * sc), Color(0.62, 0.65, 0.68))
			c.draw_circle(p, 5.5 * sc, Color(0.10, 0.11, 0.11))
		"wood":
			_draw_wood_icon(c, p - Vector2(17.0, 0.0))
		_:
			_draw_stone_icon(c, p - Vector2(18.0, 0.0))


func _vitals_panel_rect() -> Rect2:
	# v0.87 《地球末日生存》左上角口径：无底板、无头像，细圆角血条（保持红色）+ 条上方左名字右数值，饱食/健康/噪音小图标贴血条右侧
	return Rect2(24.0, 18.0, 500.0, 58.0)


func _draw_vitals(c: Control) -> void:
	var bx := 30.0
	var py := 20.0
	var bw := 252.0
	var bh := 10.0
	var by := py + 24.0
	var hp_v: float = hp
	var hp_m: float = maxf(hp_max, 1.0)
	var sat_v := 100.0
	var hlt_v := 100.0
	if player != null:
		sat_v = float(player.satiety)
		hlt_v = float(player.health_val)
	var r_h := clampf(hp_v / hp_m, 0.0, 1.0)

	# 条上方：左「幸存者」、右「当前 / 上限」（LDoE 顶部名字+数值布局）
	_draw_outlined(c, Vector2(bx, py - 3.0), "幸存者", 15, Color(0.97, 0.96, 0.92), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	_draw_outlined(c, Vector2(bx + bw - 110.0, py - 3.0), "%d / %d" % [int(ceil(hp_v)), int(hp_m)], 15, Color(1.0, 0.92, 0.88), HORIZONTAL_ALIGNMENT_RIGHT, 110.0, 3)

	# 细圆角血条：深色半透明槽（细描边）+ 红色填充 + 顶部细高光，不再用粗方块 + 厚重底板
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.03, 0.035, 0.03, 0.72)
	track.border_color = Color(0.0, 0.0, 0.0, 0.55)
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	c.draw_style_box(track, Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0))
	if r_h > 0.001:
		var fw := maxf(bh, bw * r_h)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.86, 0.20, 0.16, 1.0)
		fill.set_corner_radius_all(5)
		c.draw_style_box(fill, Rect2(bx, by, fw, bh))
		if fw > 10.0:
			var hi := StyleBoxFlat.new()
			hi.bg_color = Color(1.0, 0.58, 0.50, 0.40)
			hi.set_corner_radius_all(2)
			c.draw_style_box(hi, Rect2(bx + 2.5, by + 1.5, fw - 5.0, 3.0))

	# 血条右侧小图标 + 数字：饱食度（罐头）/ 健康值（十字）
	var cy := by + bh * 0.5
	var fx := bx + bw + 16.0
	_draw_surv_icon(c, "food", Vector2(fx + 7.0, cy), 0.42)
	var sat_col := Color(0.98, 0.80, 0.44) if sat_v >= 25.0 else Color(1.0, 0.45, 0.32)
	_draw_outlined(c, Vector2(fx + 19.0, cy + 6.0), "%d" % int(round(sat_v)), 15, sat_col, HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	var gx := fx + 60.0
	var gc := Vector2(gx + 7.0, cy)
	var gcol := Color(0.42, 0.82, 0.52) if hlt_v >= 35.0 else Color(1.0, 0.50, 0.36)
	c.draw_rect(Rect2(gc.x - 2.6, gc.y - 6.5, 5.2, 13.0), gcol)
	c.draw_rect(Rect2(gc.x - 6.5, gc.y - 2.6, 13.0, 5.2), gcol)
	_draw_outlined(c, Vector2(gx + 19.0, cy + 6.0), "%d" % int(round(hlt_v)), 15, gcol.lightened(0.28), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)

	# v0.85 噪音值（wifi 三格）保留，贴着状态区右侧
	var nx0 := gx + 60.0
	var nbase := cy + 9.0
	var nhs := [8.0, 12.0, 16.0]
	var ncols := [Color(0.90, 0.82, 0.40), Color(0.95, 0.60, 0.26), Color(0.96, 0.28, 0.22)]
	var lit: int = clampi(noise_tier_v, 0, 3)
	var n_bounds := [noise_t1, noise_t2, noise_t3]
	var n_lows := [0.0, noise_t1, noise_t2]
	for i in 3:
		var bh_n: float = float(nhs[i])
		var bx2: float = nx0 + float(i) * 7.0
		var by2: float = nbase - bh_n
		c.draw_rect(Rect2(bx2 - 1.0, by2 - 1.0, 6.0, bh_n + 2.0), Color(0.04, 0.04, 0.03, 0.80), true)
		var frac: float = clampf((noise_v - float(n_lows[i])) / maxf(float(n_bounds[i]) - float(n_lows[i]), 0.001), 0.0, 1.0)
		var fh: float = round(bh_n * frac)
		if i < lit:
			var cc: Color = ncols[mini(i, 2)]
			if lit >= 3:
				cc.a = 0.60 + 0.40 * sin(Time.get_ticks_msec() * 0.014)
			c.draw_rect(Rect2(bx2, by2, 4.0, bh_n), cc, true)
			c.draw_rect(Rect2(bx2, by2, 4.0, 1.0), Color(1.0, 1.0, 1.0, 0.22), true)
		elif i == lit and fh > 0.0:
			var cp: Color = ncols[mini(i, 2)]
			cp.a = 0.72
			c.draw_rect(Rect2(bx2, nbase - fh, 4.0, fh), cp, true)
		else:
			c.draw_rect(Rect2(bx2, by2, 4.0, bh_n), Color(0.30, 0.32, 0.25, 0.95), true)
		c.draw_rect(Rect2(bx2 - 1.0, by2 - 1.0, 6.0, bh_n + 2.0), Color(0.56, 0.52, 0.38, 0.9), false, 1.0)
	if lit >= 3:
		c.draw_rect(Rect2(nx0 - 2.5, nbase - 18.5, 22.5, 20.5), Color(1.0, 0.36, 0.28, 0.9), false, 1.5)

	# v0.88 雾症（雾里攒、火边/家园退；≥30 轻、≥72 重）：云团小图标 + 数字，紧跟噪音三格右侧
	var fog_v := 0.0
	if player != null:
		fog_v = float(player.fog_sick)
	var fog_x := nx0 + 36.0
	var fcol := Color(0.72, 0.82, 0.90) if fog_v < 30.0 else (Color(1.0, 0.74, 0.38) if fog_v < 72.0 else Color(1.0, 0.42, 0.34))
	var fcc := Vector2(fog_x + 8.0, cy)
	c.draw_circle(fcc + Vector2(-3.5, 1.0), 4.6, fcol)
	c.draw_circle(fcc + Vector2(2.5, -1.0), 5.6, fcol)
	c.draw_circle(fcc + Vector2(7.0, 1.5), 3.8, fcol)
	c.draw_rect(Rect2(fcc.x - 7.5, fcc.y + 1.0, 18.0, 4.6), fcol)
	if fog_v >= 72.0:
		var fa_p := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.014)
		c.draw_circle(fcc, 12.0, Color(1.0, 0.42, 0.34, 0.18 * fa_p))
	_draw_outlined(c, Vector2(fog_x + 23.0, cy + 6.0), "%d" % int(round(fog_v)), 15, fcol.lightened(0.18), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	if fog_v >= 30.0:
		_draw_outlined(c, Vector2(fog_x - 4.0, cy + 26.0), "雾症" if fog_v < 72.0 else "雾症·重", 11, fcol, HORIZONTAL_ALIGNMENT_LEFT, -1, 3)


func _map_panel_rect() -> Rect2:
	# v0.83.5 右上角小地图面板：不要任何文字标题/地名（用户口径），只留 220×220 地图 + 指北 N
	return Rect2(_w - 24.0 - 236.0, 24.0, 236.0, 236.0)


func _map_inner_rect() -> Rect2:
	var pr := _map_panel_rect()
	return Rect2(pr.position.x + 8.0, pr.position.y + 8.0, 220.0, 220.0)


func _map_pt(wx: float, wz: float, ir: Rect2) -> Vector2:
	# 世界 (x, z) → 地图像素：北（-z）朝上，东（+x）朝右；整张 128×128 局部图铺满内框
	var sc := ir.size.x / WorldMap3D.SIZE
	return Vector2(ir.position.x + (wx + WorldMap3D.HALF) * sc, ir.position.y + (wz + WorldMap3D.HALF) * sc)


func _draw_minimap(c: Control) -> void:
	if region_info.size() > 0:
		_draw_region_minimap(c)
		return
	var pr := _map_panel_rect()
	var ir := _map_inner_rect()
	var sc := ir.size.x / WorldMap3D.SIZE
	c.draw_style_box(_bg, pr)

	# 底色（地表）
	c.draw_rect(ir, Color(0.075, 0.105, 0.085, 0.96))
	# 林地 / 采石场 / 加油站水泥台
	c.draw_circle(_map_pt(WorldMap3D.WOODS_C.x, WorldMap3D.WOODS_C.y, ir), WorldMap3D.WOODS_R * sc, Color(0.085, 0.185, 0.105, 0.85))
	c.draw_circle(_map_pt(WorldMap3D.QUARRY_C.x, WorldMap3D.QUARRY_C.y, ir), WorldMap3D.QUARRY_R * sc, Color(0.235, 0.205, 0.155, 0.88))
	var gp1 := _map_pt(WorldMap3D.GAS_PAD_MIN.x, WorldMap3D.GAS_PAD_MIN.y, ir)
	var gp2 := _map_pt(WorldMap3D.GAS_PAD_MAX.x, WorldMap3D.GAS_PAD_MAX.y, ir)
	c.draw_rect(Rect2(gp1, gp2 - gp1), Color(0.20, 0.20, 0.185, 0.92))
	# 河（南侧 z > RIVER_MUD_Z 先泥滩后水面）
	var y_mud := _map_pt(0.0, WorldMap3D.RIVER_MUD_Z, ir).y
	var y_riv := _map_pt(0.0, WorldMap3D.RIVER_NORTH_Z, ir).y
	c.draw_rect(Rect2(ir.position.x, y_mud, ir.size.x, ir.end.y - y_mud), Color(0.19, 0.165, 0.115, 0.92))
	c.draw_rect(Rect2(ir.position.x, y_riv, ir.size.x, ir.end.y - y_riv), Color(0.10, 0.20, 0.30, 0.96))
	# 土路支线
	var trc := Color(0.34, 0.30, 0.22, 0.9)
	for tr in WorldMap3D.TRACKS:
		var tp := PackedVector2Array()
		for p in tr:
			tp.append(_map_pt(p.x, p.y, ir))
		if tp.size() >= 2:
			c.draw_polyline(tp, trc, maxf(2.0, WorldMap3D.TRACK_HALF_W * 2.0 * sc), true)
	# 主公路（先深色路基再亮色路面）
	var rp := PackedVector2Array()
	for p in WorldMap3D.ROAD_PTS:
		rp.append(_map_pt(p.x, p.y, ir))
	if rp.size() >= 2:
		c.draw_polyline(rp, Color(0.11, 0.105, 0.095, 0.95), maxf(4.0, WorldMap3D.ROAD_HALF_W * 2.0 * sc + 2.0), true)
		c.draw_polyline(rp, Color(0.42, 0.40, 0.35, 0.95), maxf(3.0, WorldMap3D.ROAD_HALF_W * 2.0 * sc), true)
	# 工作台（青点）与未搜刮补给箱（琥珀小方块）
	for k in stations_ref.keys():
		var st = stations_ref[k]
		if is_instance_valid(st) and st is Node3D:
			var sp: Vector3 = (st as Node3D).global_position
			c.draw_circle(_map_pt(sp.x, sp.z, ir), 2.6, Color(0.55, 0.86, 1.0, 0.95))
	for cr in crates_ref:
		if is_instance_valid(cr) and cr is Node3D and not bool(cr.get("looted")):
			var cp: Vector3 = (cr as Node3D).global_position
			var mp := _map_pt(cp.x, cp.z, ir)
			c.draw_rect(Rect2(mp.x - 2.5, mp.y - 2.5, 5.0, 5.0), Color(1.0, 0.80, 0.34, 0.95))
	# 死亡掉落背包（棕色圆点）
	for bg in bags_ref:
		if is_instance_valid(bg) and bg is Node3D and not bool(bg.get("picked")):
			var bp: Vector3 = (bg as Node3D).global_position
			var bmp := _map_pt(bp.x, bp.z, ir)
			c.draw_circle(bmp, 3.4, Color(0.12, 0.08, 0.05, 0.9))
			c.draw_circle(bmp, 2.5, Color(0.88, 0.60, 0.40, 0.98))
	# 出口标记
	for ex in [WorldMap3D.EXIT_EAST, WorldMap3D.EXIT_NORTH]:
		var ep := _map_pt(ex.x, ex.y, ir)
		c.draw_colored_polygon(PackedVector2Array([ep + Vector2(0.0, -4.5), ep + Vector2(4.0, 3.0), ep + Vector2(-4.0, 3.0)]), Color(0.52, 1.0, 0.62, 0.92))
	# 丧尸（40m 内、未死：小红点）
	if player != null and is_inside_tree():
		var ppos3: Vector3 = player.global_position
		for z in get_tree().get_nodes_in_group("zombies"):
			if is_instance_valid(z) and z is Node3D and not bool(z.get("dead")):
				var zp: Vector3 = (z as Node3D).global_position
				if Vector2(zp.x - ppos3.x, zp.z - ppos3.z).length() <= 40.0:
					c.draw_circle(_map_pt(zp.x, zp.z, ir), 2.6, Color(1.0, 0.34, 0.28, 0.95))
		# 主角箭头（朝向 = player.facing）
		var pp := _map_pt(ppos3.x, ppos3.z, ir)
		var fv: Vector3 = player.facing
		var dir := Vector2(fv.x, fv.z)
		if dir.length() < 0.01:
			dir = Vector2(0.0, -1.0)
		dir = dir.normalized()
		var perp := Vector2(-dir.y, dir.x)
		var tip := pp + dir * 8.5
		var b1 := pp - dir * 5.0 + perp * 4.8
		var b2 := pp - dir * 5.0 - perp * 4.8
		c.draw_colored_polygon(PackedVector2Array([tip + dir * 1.5, b1 - dir * 1.0, b2 - dir * 1.0]), Color(0.08, 0.07, 0.05, 0.85))
		c.draw_colored_polygon(PackedVector2Array([tip, b1, b2]), Color(1.0, 0.94, 0.72, 1.0))
	# 指北 N（画在框内右上角）
	var nx := ir.end.x - 26.0
	var ny := ir.position.y + 16.0
	_draw_outlined(c, Vector2(nx - 10.0, ny + 5.0), "N", 13, Color(0.86, 0.92, 0.98, 0.88), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	c.draw_colored_polygon(PackedVector2Array([Vector2(nx + 10.0, ny - 8.0), Vector2(nx + 6.0, ny + 4.0), Vector2(nx + 14.0, ny + 4.0)]), Color(0.86, 0.92, 0.98, 0.88))
	# 内框描边
	c.draw_rect(ir, Color(1.0, 1.0, 0.95, 0.16), false, 1.5)


func _bag_cell_sb(q: int) -> StyleBoxFlat:
	if not _bag_cell_sbs.has(q):
		var qc: Color = BAG_Q_COLORS[clampi(q, 0, BAG_Q_COLORS.size() - 1)]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10 + qc.r * 0.10, 0.11 + qc.g * 0.10, 0.11 + qc.b * 0.10, 0.96)
		sb.border_color = Color(qc.r, qc.g, qc.b, 0.42)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		_bag_cell_sbs[q] = sb
	return _bag_cell_sbs[q]


func _wrap_cn(text: String, max_chars: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for ch in text:
		line += ch
		if line.length() >= max_chars:
			out.append(line)
			line = ""
	if line != "":
		out.append(line)
	return out


func _draw_hemp_vest_icon(c: Control, ic: Vector2, sc: float = 1.2) -> void:
	# 无袖粗麻背心：两条肩带 + 躯干布片 + 深 V 领 + 麻绳腰带 + 横向粗麻纹理
	var col := Color(0.68, 0.58, 0.39)
	var w := 22.0 * sc
	var h := 30.0 * sc
	var top := ic.y - h * 0.5
	var strap_w := 7.0 * sc
	var strap_h := 9.0 * sc
	c.draw_rect(Rect2(ic.x - w * 0.5 - strap_w * 0.3, top, strap_w, strap_h + 4.0), col.darkened(0.08))
	c.draw_rect(Rect2(ic.x + w * 0.5 - strap_w * 0.7, top, strap_w, strap_h + 4.0), col.darkened(0.08))
	c.draw_rect(Rect2(ic.x - w * 0.5, top + strap_h * 0.65, w, h - strap_h * 0.65), col)
	# 深 V 领
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(ic.x - w * 0.24, top + strap_h * 0.65), Vector2(ic.x + w * 0.24, top + strap_h * 0.65),
		Vector2(ic.x, top + h * 0.42)]), Color(0.12, 0.13, 0.12))
	# 腰带与下摆
	c.draw_rect(Rect2(ic.x - w * 0.5, ic.y + h * 0.12, w, h * 0.16), Color(0.44, 0.35, 0.21))
	for li in 3:
		var ly := ic.y - h * 0.10 + float(li) * h * 0.22
		c.draw_line(Vector2(ic.x - w * 0.5 + 1.0, ly), Vector2(ic.x + w * 0.5 - 1.0, ly), Color(0.32, 0.26, 0.15, 0.75), 1.3)
	c.draw_rect(Rect2(ic.x - w * 0.5, top + strap_h * 0.65 + 1.0, 2.0, h - strap_h * 0.65 - 2.0), col.lightened(0.18))


func _draw_hemp_shorts_icon(c: Control, ic: Vector2, sc: float = 1.2) -> void:
	# 粗麻短裤：整条裤腰 + 左右两条裤腿（中间留出裤裆缺口）+ 麻绳裤腰
	var col := Color(0.62, 0.52, 0.35)
	var w := 30.0 * sc
	var waist_top := ic.y - 16.0 * sc
	var waist_h := 10.0 * sc
	var leg_h := 20.0 * sc
	var gap := 5.0 * sc
	c.draw_rect(Rect2(ic.x - w * 0.5, waist_top, w, waist_h), col.darkened(0.14))
	c.draw_rect(Rect2(ic.x - w * 0.5, waist_top, w, 4.0 * sc), Color(0.48, 0.38, 0.22))
	c.draw_rect(Rect2(ic.x - w * 0.5, waist_top + waist_h - 1.0, (w - gap) * 0.5, leg_h + 1.0), col)
	c.draw_rect(Rect2(ic.x + gap * 0.5, waist_top + waist_h - 1.0, (w - gap) * 0.5, leg_h + 1.0), col)
	for li in 3:
		var ly := waist_top + waist_h + 3.0 * sc + float(li) * 5.5 * sc
		c.draw_line(Vector2(ic.x - w * 0.5 + 1.0, ly), Vector2(ic.x - gap * 0.5 - 1.0, ly), Color(0.32, 0.26, 0.15, 0.75), 1.2)
		c.draw_line(Vector2(ic.x + gap * 0.5 + 1.0, ly), Vector2(ic.x + w * 0.5 - 1.0, ly), Color(0.32, 0.26, 0.15, 0.75), 1.2)
	# 裤脚卷边
	c.draw_rect(Rect2(ic.x - w * 0.5, waist_top + waist_h + leg_h - 2.0, (w - gap) * 0.5, 3.0 * sc), col.darkened(0.10))
	c.draw_rect(Rect2(ic.x + gap * 0.5, waist_top + waist_h + leg_h - 2.0, (w - gap) * 0.5, 3.0 * sc), col.darkened(0.10))


func _draw_bag_item_icon(c: Control, id: String, p: Vector2, sc: float = 1.0) -> void:
	match id:
		"ammo":
			for bi in 3:
				var bx := p.x - 19.0 * sc + float(bi) * 14.0 * sc
				c.draw_rect(Rect2(bx, p.y - 4.0 * sc, 9.0 * sc, 22.0 * sc), Color(0.78, 0.64, 0.32))
				c.draw_rect(Rect2(bx, p.y - 4.0 * sc, 9.0 * sc, 4.0 * sc), Color(0.62, 0.50, 0.24))
				c.draw_circle(Vector2(bx + 4.5 * sc, p.y - 10.0 * sc), 4.8 * sc, Color(0.88, 0.74, 0.40))
		"crystal":
			_draw_crystal_icon(c, p - Vector2(18.0, 0.0))
		"hemp_vest":
			_draw_hemp_vest_icon(c, p, 1.2 * sc)
		"hemp_shorts":
			_draw_hemp_shorts_icon(c, p, 1.2 * sc)
		_:
			if SLOT_KINDS.has(id):
				_draw_weapon_icon(c, id, p, 0.62 * sc, Color(0.90, 0.88, 0.80))
			else:
				_draw_surv_icon(c, id, p, sc)


func _bag_cost_text(cost: Dictionary) -> Array:
	var parts := PackedStringArray()
	var short_map := {"wood": "木", "stone": "石", "cloth": "布", "parts": "件", "crystal": "晶"}
	var lack := false
	for ck in cost.keys():
		var have := int(inv_counts.get(ck, 0))
		var need := int(cost[ck])
		if have < need:
			lack = true
		parts.append("%s%d/%d" % [String(short_map.get(ck, ck)), have, need])
	return [" ".join(parts), lack]


func _draw_recipe_icon(c: Control, rec: Dictionary, p: Vector2, sc: float = 0.9) -> void:
	var ic_kind := "parts"
	if String(rec.get("out_kind", "")) == "bandage":
		ic_kind = "bandage"
	elif String(rec.get("out_tool", "")) != "":
		ic_kind = String(rec["out_tool"])
	elif bool(rec.get("repair_current", false)):
		ic_kind = player.model.weapon_kind if (player != null and player.model != null) else "machete"
	if String(rec.get("id", "")) == "ammo_box":
		c.draw_rect(Rect2(p.x - 14.0 * sc, p.y - 10.0 * sc, 28.0 * sc, 20.0 * sc), Color(0.42, 0.48, 0.30))
		c.draw_rect(Rect2(p.x - 14.0 * sc, p.y - 10.0 * sc, 28.0 * sc, 5.0 * sc), Color(0.55, 0.62, 0.38))
		c.draw_rect(Rect2(p.x - 10.0 * sc, p.y - 3.0 * sc, 20.0 * sc, 8.0 * sc), Color(0.88, 0.76, 0.40))
		c.draw_line(Vector2(p.x - 9.0 * sc, p.y + 1.0 * sc), Vector2(p.x + 9.0 * sc, p.y + 1.0 * sc), Color(0.5, 0.4, 0.18), 1.5)
	elif SLOT_KINDS.has(ic_kind):
		_draw_weapon_icon(c, ic_kind, p, sc * 0.85, Color(0.9, 0.88, 0.78))
	else:
		_draw_surv_icon(c, ic_kind, p, sc)


# v0.83 背包面板 —— 照《明日之后》实机布局：
# 左 4 列物品格 + 顶部箱子页签（道具 / 制作）+ 左下「物品整理 / 筛选」+ 容量；
# 右 实时人物模型 + 8 个装备槽（点穿脱，主副武器槽点开选武器）+ 底栏「主副武器 / 属性」；
# 点格子 → 左侧弹物品详情浮层（大图标 / 品质色名称 / 描述 / 使用·装备·丢弃）
func _draw_bag_panel(c: Control) -> void:
	c.draw_rect(Rect2(0.0, 0.0, _w, _h), Color(0.02, 0.025, 0.02, 0.58))
	var pr := _bag_panel_rect()
	c.draw_style_box(_sb_panel, pr)
	_draw_outlined(c, pr.position + Vector2(24.0, 42.0), "背包", 26, Color(0.99, 0.93, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var clr := _bag_close_rect()
	c.draw_style_box(_sb_card, clr)
	_draw_outlined(c, Vector2(clr.position.x, clr.position.y + 29.0), "关闭", 20, Color(1.0, 0.86, 0.62), HORIZONTAL_ALIGNMENT_CENTER, clr.size.x, 4)

	# 顶部：背包页签（v0.83.1 按用户口径：背包里不能制作，制作全部走工作台，不再有「制作」页）
	var tr := _bag_tab_rect(0)
	c.draw_rect(tr, Color(0.34, 0.28, 0.12, 0.96))
	c.draw_rect(tr, Color(1.0, 0.82, 0.38, 0.9), false, 2.0)
	c.draw_rect(Rect2(tr.position.x + 12.0, tr.position.y + tr.size.y - 4.0, tr.size.x - 24.0, 3.0), Color(1.0, 0.84, 0.40, 0.95))
	_draw_outlined(c, Vector2(tr.position.x, tr.position.y + 25.0), "物资", 18, Color(1.0, 0.92, 0.66), HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, 3)

	_bag_preview_sync()
	_draw_bag_cells(c, pr)
	_draw_bag_bottom_left(c)
	_draw_bag_char_panel(c, pr)
	_draw_bag_bottom_right(c)
	if bag_filter_open:
		_draw_bag_filter_popup(c)
	elif bag_detail_open:
		_draw_bag_detail_popup(c)
	if bag_wep_open:
		_draw_bag_wep_popup(c)


func _draw_bag_cells(c: Control, pr: Rect2) -> void:
	var es := _bag_visible_entries()
	for slot in Player3D.BAG_CAPACITY:
		var r := _bag_cell_rect(slot)
		if slot >= es.size():
			c.draw_style_box(_sb_bag_empty, r)
			continue
		var e: Dictionary = es[slot]
		var id := String(e["id"])
		var q := int(e.get("q", 0))
		var qc: Color = BAG_Q_COLORS[clampi(q, 0, BAG_Q_COLORS.size() - 1)]
		c.draw_style_box(_bag_cell_sb(q), r)
		c.draw_rect(Rect2(r.position.x + 8.0, r.position.y + r.size.y - 9.0, r.size.x - 16.0, 3.0), qc)
		_draw_bag_item_icon(c, id, r.position + Vector2(46.0, 44.0), 1.15)
		if int(e.get("count", 1)) > 1:
			_draw_outlined(c, Vector2(r.position.x, r.position.y + r.size.y - 16.0), "×%d" % int(e["count"]), 15, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0, 3)
		if bool(e.get("equipped", false)):
			c.draw_rect(Rect2(r.position.x + 4.0, r.position.y + 4.0, 46.0, 18.0), Color(0.16, 0.40, 0.20, 0.96))
			c.draw_string(font, r.position + Vector2(6.0, 18.0), "已装备", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.78, 1.0, 0.80))
		if id == bag_sel and not bag_detail_open:
			c.draw_style_box(_sb_bag_sel, r)
			if _flash.has("bag_cell"):
				c.draw_rect(r.grow(1.5), Color(1.0, 0.95, 0.72, 0.55 * clampf(float(_flash["bag_cell"]) / 0.18, 0.0, 1.0)), false, 2.0)

func _draw_bag_bottom_left(c: Control) -> void:
	var sr := _bag_sort_rect()
	c.draw_style_box(_sb_btn_ok if _flash.has("bag_sort") else _sb_card, sr)
	_draw_outlined(c, Vector2(sr.position.x, sr.position.y + 23.0), "物品整理", 15, Color(1.0, 0.94, 0.74), HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 3)
	var fr := _bag_filter_btn_rect()
	c.draw_style_box(_sb_btn_ok if (bag_filter_open or bag_filter != 0) else (_sb_btn_ok if _flash.has("bag_filter_btn") else _sb_card), fr)
	_draw_outlined(c, Vector2(fr.position.x, fr.position.y + 23.0), "筛选" if bag_filter == 0 else String(BAG_FILTER_NAMES[bag_filter]), 15, Color(1.0, 0.94, 0.74), HORIZONTAL_ALIGNMENT_CENTER, fr.size.x, 3)
	var cr := _bag_cap_rect()
	var used: int = player.bag_used_slots() if player != null else 0
	var cap: int = Player3D.BAG_CAPACITY
	var full := used >= cap
	c.draw_style_box(_sb_card, cr)
	_draw_outlined(c, Vector2(cr.position.x, cr.position.y + 23.0), "容量 %d/%d" % [used, cap], 15, Color(1.0, 0.56, 0.46) if full else Color(1.0, 0.90, 0.64), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, 3)


func _draw_bag_bottom_right(c: Control) -> void:
	var wr := _bag_wep_open_rect()
	c.draw_style_box(_sb_card, wr)
	_draw_outlined(c, Vector2(wr.position.x, wr.position.y + 23.0), "主副武器", 15, Color(1.0, 0.94, 0.74), HORIZONTAL_ALIGNMENT_CENTER, wr.size.x, 3)
	var ar := _bag_attr_rect()
	c.draw_style_box(_sb_btn_ok if _flash.has("attr") else _sb_card, ar)
	_draw_outlined(c, Vector2(ar.position.x, ar.position.y + 23.0), "属性", 15, Color(1.0, 0.94, 0.74), HORIZONTAL_ALIGNMENT_CENTER, ar.size.x, 3)


func _draw_bag_char_panel(c: Control, pr: Rect2) -> void:
	var cp := _bag_char_panel_rect()
	var vr := _bag_preview_rect()
	c.draw_style_box(_sb_card, cp)
	# 人物实时预览
	c.draw_rect(vr, Color(0.050, 0.058, 0.054, 1.0))
	if _bag_pv_vp != null:
		c.draw_texture_rect(_bag_pv_vp.get_texture(), vr, false)
	c.draw_rect(vr, Color(1.0, 0.96, 0.86, 0.10), false, 1.0)
	c.draw_string(font, Vector2(cp.position.x, cp.position.y + cp.size.y - 18.0), "当前穿戴 · 实时预览", HORIZONTAL_ALIGNMENT_CENTER, cp.size.x, 12, Color(0.60, 0.66, 0.60))
	for sl in Player3D.EQUIP_SLOTS:
		_draw_bag_equip_slot(c, String(sl))


func _draw_bag_equip_slot(c: Control, slot: String) -> void:
	var r := _bag_equip_slot_rect(slot)
	var snap: Dictionary = player.equip_snapshot() if player != null else {}
	var id := String(snap.get(slot, ""))
	var nm := String(Player3D.EQUIP_NAMES.get(slot, slot))
	var gid := ""
	if slot == "armor":
		gid = "hemp_vest"
	elif slot == "pants":
		gid = "hemp_shorts"
	var ic := r.position + Vector2(30.0, 40.0)
	c.draw_style_box(_sb_card, r)
	c.draw_string(font, r.position + Vector2(12.0, 17.0), nm + "槽", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 0.74, 0.44))
	if slot == "weapon_main" or slot == "weapon_sub":
		if id != "":
			var broken: bool = Player3D.MELEE_DEFS.has(id) and player != null and player.is_weapon_broken(id)
			_draw_weapon_icon(c, id, ic + Vector2(0.0, 2.0), 0.58, Color(0.90, 0.88, 0.80) if not broken else Color(0.46, 0.44, 0.42))
			_draw_outlined(c, r.position + Vector2(54.0, 36.0), String(WEP_NAMES.get(id, id)), 14, Color(0.98, 0.94, 0.84) if not broken else Color(0.78, 0.50, 0.44), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
			var tag := "当前手持" if (player != null and String(player.wep_slots[player.wep_slot]) == id) else ("主" if slot == "weapon_main" else "副")
			_draw_outlined(c, Vector2(r.position.x, r.position.y + 17.0), tag, 11, Color(1.0, 0.86, 0.50), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 12.0, 3)
			c.draw_rect(r.grow(-1.0), Color(0.96, 0.76, 0.34, 0.45), false, 1.5)
		else:
			_draw_empty_slot_box(c, ic, Color(0.45, 0.45, 0.40, 0.6))
			c.draw_string(font, r.position + Vector2(54.0, 36.0), "未装备", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.66, 0.60))
		return
	if gid != "":
		var owned: bool = player != null and bool(player.gear_owned.get(gid, false))
		var worn: bool = owned and id != ""
		if gid == "hemp_vest":
			_draw_hemp_vest_icon(c, ic, 0.92)
		else:
			_draw_hemp_shorts_icon(c, ic, 0.92)
		if not worn:
			c.draw_rect(Rect2(ic.x - 16.0, ic.y - 18.0, 32.0, 36.0), Color(0.08, 0.09, 0.09, 0.45))
		_draw_outlined(c, r.position + Vector2(54.0, 36.0), String(Player3D.GEAR_DEFS[gid]["name"]), 14, Color(0.98, 0.94, 0.84) if worn else Color(0.78, 0.80, 0.74), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		var st := "已穿戴" if worn else ("已拥有" if owned else "未拥有")
		_draw_outlined(c, Vector2(r.position.x, r.position.y + 17.0), st, 11, Color(1.0, 0.86, 0.50) if worn else (Color(0.56, 0.90, 0.58) if owned else Color(0.66, 0.68, 0.62)), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 12.0, 3)
		var gi2: int = Player3D.GEAR_ORDER.find(gid)
		var br := _bag_gear_btn_rect(gi2)
		c.draw_style_box(_sb_btn_ok if (worn or _flash.has("gear_" + gid)) else _sb_card, br)
		if worn:
			_draw_outlined(c, Vector2(br.position.x, br.position.y + 20.0), "脱下", 13, Color(1.0, 0.94, 0.74), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 3)
		elif owned:
			_draw_outlined(c, Vector2(br.position.x, br.position.y + 20.0), "穿上", 13, Color(1.0, 0.94, 0.74), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 3)
		else:
			var gd: Dictionary = Player3D.GEAR_DEFS[gid]
			var cst: Dictionary = gd["cost"]
			var need: int = int(cst.get("cloth", 1))
			_draw_outlined(c, Vector2(br.position.x, br.position.y + 20.0), "制作 布×%d" % need, 12, Color(1.0, 0.88, 0.60), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 3)
		if worn:
			c.draw_rect(r.grow(-1.0), Color(0.96, 0.76, 0.34, 0.50), false, 1.5)
		return
	if id != "":
		_draw_empty_slot_box(c, ic, Color(0.86, 0.74, 0.40, 0.85))
		_draw_outlined(c, r.position + Vector2(54.0, 36.0), id, 13, Color(0.96, 0.92, 0.80), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	else:
		_draw_empty_slot_box(c, ic, Color(0.45, 0.45, 0.40, 0.6))
		c.draw_string(font, r.position + Vector2(54.0, 36.0), "未装备", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.66, 0.60))


func _draw_bag_detail_popup(c: Control) -> void:
	var dc := _bag_detail_rect()
	c.draw_rect(dc, Color(0.045, 0.052, 0.050, 0.985))
	c.draw_rect(dc, Color(0.96, 0.80, 0.40, 0.85), false, 2.0)
	var br := _bag_detail_close_rect()
	c.draw_style_box(_sb_card, br)
	_draw_outlined(c, Vector2(br.position.x, br.position.y + 22.0), "返回", 14, Color(1.0, 0.88, 0.64), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 3)
	var e := _bag_entry_by_id(bag_sel)
	if e.is_empty():
		_draw_outlined(c, Vector2(dc.position.x, dc.position.y + dc.size.y * 0.5), "物品已不存在", 17, Color(0.70, 0.74, 0.68), HORIZONTAL_ALIGNMENT_CENTER, dc.size.x, 3)
		return
	var id := String(e["id"])
	var q := int(e.get("q", 0))
	var qc: Color = BAG_Q_COLORS[clampi(q, 0, BAG_Q_COLORS.size() - 1)]
	# 大图标 + 品质色名称 + 数量
	var ir := Rect2(dc.position.x + 22.0, dc.position.y + 22.0, 96.0, 96.0)
	c.draw_style_box(_bag_cell_sb(q), ir)
	c.draw_rect(Rect2(ir.position.x + 8.0, ir.position.y + ir.size.y - 10.0, ir.size.x - 16.0, 4.0), qc)
	_draw_bag_item_icon(c, id, ir.position + Vector2(48.0, 48.0), 1.5)
	_draw_outlined(c, Vector2(dc.position.x + 132.0, dc.position.y + 64.0), String(e["name"]), 24, qc.lightened(0.25), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var tag := "%s · %s" % [String(BAG_Q_NAMES[clampi(q, 0, BAG_Q_NAMES.size() - 1)]), String(BAG_CAT_NAMES.get(String(e["cat"]), "物品"))]
	if bool(e.get("equipped", false)):
		tag += " · 已装备"
	c.draw_string(font, Vector2(dc.position.x + 134.0, dc.position.y + 90.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.72, 0.78, 0.74))
	_draw_outlined(c, Vector2(dc.position.x, dc.position.y + 68.0), "×%d" % int(e.get("count", 1)), 22, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_RIGHT, dc.size.x - 22.0, 3)
	c.draw_rect(Rect2(dc.position.x + 18.0, dc.position.y + 136.0, dc.size.x - 36.0, 1.0), Color(1.0, 0.92, 0.70, 0.18))
	# 描述
	var lines := _wrap_cn(String(e.get("desc", "")), 21)
	var ty := dc.position.y + 166.0
	for ln in lines:
		if ty > dc.position.y + dc.size.y - 150.0:
			break
		c.draw_string(font, Vector2(dc.position.x + 24.0, ty), String(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.84, 0.86, 0.80))
		ty += 24.0
	# 部件归属提示（装备）
	if bool(e.get("equip", false)):
		var gslot := ""
		if Player3D.GEAR_DEFS.has(id):
			var sd := String(Player3D.GEAR_DEFS[id]["slot"])
			gslot = "护甲槽" if sd == "vest" else "裤子槽"
		elif id == "machete" or id == "crowbar" or id == "stone_axe" or id == "stone_pickaxe" or id == "shovel" or id == "torch" or id == "rifle" or id == "pistol" or id == "shotgun" or id == "uzi":
			gslot = "主 / 副武器槽（点右侧槽位选择）"
		if gslot != "":
			c.draw_string(font, Vector2(dc.position.x + 24.0, dc.position.y + dc.size.y - 140.0), "装备槽位：" + gslot, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.66, 0.70, 0.62))
	# 主按钮
	var b0 := _bag_detail_btn_rect(0)
	var b1 := _bag_detail_btn_rect(1)
	if bool(e.get("usable", false)):
		c.draw_style_box(_sb_btn_ok, b0)
		var lbl0 := "使用 · 包扎" if id == "bandage" else ("使用 · 吃下" if id == "food" else "使用")
		_draw_outlined(c, Vector2(b0.position.x, b0.position.y + 30.0), lbl0, 19, Color(0.18, 0.14, 0.06), HORIZONTAL_ALIGNMENT_CENTER, b0.size.x, 3)
	elif bool(e.get("equip", false)):
		c.draw_style_box(_sb_btn_ok, b0)
		_draw_outlined(c, Vector2(b0.position.x, b0.position.y + 30.0), "从装备栏脱下" if bool(e.get("equipped", false)) else "穿上", 19, Color(0.18, 0.14, 0.06), HORIZONTAL_ALIGNMENT_CENTER, b0.size.x, 3)
	else:
		c.draw_style_box(_sb_btn_dim, b0)
		c.draw_string(font, Vector2(b0.position.x, b0.position.y + 29.0), "材料 · 不可直接使用", HORIZONTAL_ALIGNMENT_CENTER, b0.size.x, 15, Color(0.72, 0.74, 0.68))
	# 副按钮：丢弃（非装备，整格丢弃，2.5s 二次确认）
	if bool(e.get("equip", false)):
		c.draw_style_box(_sb_btn_dim, b1)
		c.draw_string(font, Vector2(b1.position.x, b1.position.y + 29.0), "已绑定装备栏 · 不可丢弃", HORIZONTAL_ALIGNMENT_CENTER, b1.size.x, 14, Color(0.66, 0.68, 0.62))
	else:
		var armed := bag_discard_arm == id and bag_discard_arm_t > 0.0
		c.draw_style_box(_sb_btn_ok if armed else _sb_btn_dim, b1)
		var lbl1 := "确认丢弃 ×%d（不可恢复）" % int(e.get("count", 1)) if armed else "丢弃 ×%d" % int(e.get("count", 1))
		_draw_outlined(c, Vector2(b1.position.x, b1.position.y + 30.0), lbl1, 17, Color(0.20, 0.12, 0.08) if armed else Color(0.92, 0.86, 0.78), HORIZONTAL_ALIGNMENT_CENTER, b1.size.x, 3)
		if armed and _flash.has("bag_discard_ok"):
			c.draw_rect(b1.grow(3.0), Color(0.55, 1.0, 0.60, 0.55 * clampf(float(_flash["bag_discard_ok"]) / 0.24, 0.0, 1.0)), false, 3.0)


func _draw_bag_filter_popup(c: Control) -> void:
	var fp := _bag_filter_popup_rect()
	c.draw_rect(fp, Color(0.045, 0.052, 0.050, 0.985))
	c.draw_rect(fp, Color(0.96, 0.80, 0.40, 0.85), false, 2.0)
	_draw_outlined(c, fp.position + Vector2(22.0, 38.0), "筛选 · 物品分类", 18, Color(1.0, 0.92, 0.68), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	var br := _bag_filter_close_rect()
	c.draw_style_box(_sb_card, br)
	_draw_outlined(c, Vector2(br.position.x, br.position.y + 22.0), "返回", 14, Color(1.0, 0.88, 0.64), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 3)
	var all_e := _bag_entries_all()
	var descs := ["显示背包里全部物品（默认）", "绷带、罐头等可使用的消耗品", "木头、石头、布料、零件、弹药等制作材料", "背心、短裤与可装备的武器工具"]
	for fi in BAG_FILTER_NAMES.size():
		var fr := _bag_filter_rect(fi)
		var on := bag_filter == fi
		c.draw_style_box(_sb_btn_ok if on else _sb_card, fr)
		var cnt := 0
		for e in all_e:
			var cat := String(e["cat"])
			if String(BAG_FILTER_CATS[fi]) == "" or cat == String(BAG_FILTER_CATS[fi]):
				cnt += 1
		_draw_outlined(c, fr.position + Vector2(18.0, 30.0), String(BAG_FILTER_NAMES[fi]), 19, Color(1.0, 0.94, 0.72) if on else Color(0.90, 0.90, 0.84), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		_draw_outlined(c, Vector2(fr.position.x, fr.position.y + 30.0), "%d 件" % cnt, 15, Color(0.86, 0.80, 0.56) if on else Color(0.66, 0.70, 0.64), HORIZONTAL_ALIGNMENT_RIGHT, fr.size.x - 16.0, 3)
		c.draw_string(font, fr.position + Vector2(18.0, 56.0), descs[fi], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.58, 0.62, 0.56) if not on else Color(0.20, 0.17, 0.08))


func _draw_bag_wep_popup(c: Control) -> void:
	var pp := _bag_wep_popup_rect()
	c.draw_rect(pp, Color(0.040, 0.048, 0.045, 0.985))
	c.draw_rect(pp, Color(0.96, 0.80, 0.40, 0.85), false, 2.0)
	var title := "主副武器 · 点「主」或「副」装到对应槽位"
	if bag_wep_slot == 0:
		title = "主武器 · 选一把武器装到「主武器」槽"
	elif bag_wep_slot == 1:
		title = "副武器 · 选一把武器装到「副武器」槽"
	_draw_outlined(c, pp.position + Vector2(20.0, 36.0), title, 18, Color(1.0, 0.92, 0.68), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	var br := _bag_wep_close_rect()
	c.draw_style_box(_sb_card, br)
	_draw_outlined(c, Vector2(br.position.x, br.position.y + 24.0), "返回", 16, Color(1.0, 0.88, 0.64), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 3)
	var slots := ["machete", "rifle"]
	var cur_slot := 0
	if player != null:
		slots = player.wep_slots
		cur_slot = player.wep_slot
	var mm = player.model if player != null else null
	for i in WEP_PICK_ORDER.size():
		var k: String = WEP_PICK_ORDER[i]
		var r := _bag_wep_row_rect(i)
		var in_main: bool = String(slots[0]) == k
		var in_sub: bool = String(slots[1]) == k
		var broken: bool = Player3D.MELEE_DEFS.has(k) and player != null and player.is_weapon_broken(k)
		c.draw_style_box(_sb_card, r)
		if in_main or in_sub:
			c.draw_rect(r.grow(-1.0), Color(0.96, 0.76, 0.34, 0.55 if ((in_main and cur_slot == 0) or (in_sub and cur_slot == 1)) else 0.28), false, 2.0)
		_draw_weapon_icon(c, k, r.position + Vector2(26.0, 22.0), 0.60, Color(0.90, 0.88, 0.80) if not broken else Color(0.46, 0.44, 0.42))
		_draw_outlined(c, r.position + Vector2(64.0, 30.0), String(WEP_NAMES.get(k, k)), 18, Color(0.98, 0.94, 0.84) if not broken else Color(0.78, 0.50, 0.44), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		var st := ""
		var stc := Color(0.78, 0.84, 0.74)
		if mm != null and Humanoid.is_gun_kind(k):
			st = "弹匣 %d/%d" % [mm.get_mag_ammo(k), mm.get_reserve_ammo(k)]
			stc = Color(0.70, 0.86, 1.0)
		elif player != null and Player3D.MELEE_DEFS.has(k):
			st = "损坏" if broken else "耐久 %d/%d" % [int(round(player.weapon_cur_dur(k))), int(round(player.weapon_max_dur(k)))]
			stc = Color(1.0, 0.48, 0.38) if broken else Color(0.72, 0.94, 0.68)
		c.draw_string(font, r.position + Vector2(64.0, 58.0), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, stc)
		for si in 2:
			var b := _bag_wep_btn_rect(i, si)
			var on: bool = (String(slots[si]) == k)
			c.draw_style_box(_sb_btn_ok if on else _sb_btn_dim, b)
			_draw_outlined(c, Vector2(b.position.x, b.position.y + 21.0), "主" if si == 0 else "副", 15, Color(0.18, 0.14, 0.06) if on else Color(0.86, 0.84, 0.78), HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 3)
			if _flash.has("wep_%s_%d" % [k, si]):
				c.draw_rect(b.grow(2.0), Color(0.45, 1.0, 0.55, 0.40), false, 3.0)
	c.draw_string(font, Vector2(pp.position.x + 22.0, pp.position.y + pp.size.y - 14.0), "主 / 副武器的区分是固定的：主武器出力、副武器备换（HUD 底部两格，按 1 / 2 或点格切换）", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.62, 0.66, 0.60))


func _draw_empty_slot_box(c: Control, p: Vector2, col: Color = Color(0.45, 0.45, 0.40, 0.8)) -> void:
	var r := Rect2(p.x - 18.0, p.y - 18.0, 36.0, 36.0)
	c.draw_rect(r, Color(col.r, col.g, col.b, 0.08))
	var s := 9.0
	c.draw_line(p + Vector2(-s, 0.0), p + Vector2(s, 0.0), col, 2.0, true)
	c.draw_line(p + Vector2(0.0, -s), p + Vector2(0.0, s), col, 2.0, true)


# ———————————————— 建造系统绘制（v0.56） ————————————————
func _b_cost(k: String) -> Dictionary:
	if build_costs.has(k):
		var s: Dictionary = build_costs[k]
		return s.get("cost", {})
	return {"floor": {"wood": 6}, "wall": {"wood": 8}, "halfwall": {"wood": 5}, "lowwall": {"wood": 3}, "door": {"wood": 8, "parts": 1}, "window": {"wood": 7, "cloth": 1}, "stair": {"wood": 10}, "slab": {"wood": 8}, "spike": {"wood": 6, "stone": 2}, "campfire": {"wood": 5}}.get(k, {})


func _b_cost_str(cost: Dictionary) -> String:
	var parts: Array = []
	for ck in ["wood", "stone", "cloth", "parts"]:
		if cost.has(ck) and int(cost[ck]) > 0:
			var short: String = String({"wood": "木", "stone": "石", "cloth": "布", "parts": "件"}.get(ck, ck))
			parts.append("%s×%d" % [String(short), int(cost[ck])])
	return " ".join(parts)


func _b_afford(cost: Dictionary) -> bool:
	for ck in cost.keys():
		if int(inv_counts.get(ck, 0)) < int(cost[ck]):
			return false
	return true


func _draw_hammer(c: Control, p: Vector2, sc: float = 1.0) -> void:
	# 斜柄锤子图标
	var a := Vector2(-10, 11) * sc
	var b := Vector2(8, -7) * sc
	c.draw_line(p + a, p + b, Color(0.62, 0.44, 0.24), 4.5 * sc)
	var r := Rect2(p.x + b.x - 11.0 * sc, p.y + b.y - 5.0 * sc, 22.0 * sc, 10.0 * sc)
	c.draw_rect(r, Color(0.76, 0.80, 0.84))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0 * sc)), Color(0.90, 0.93, 0.96))


func _draw_build_main_btn(c: Control, fc: Vector2) -> void:
	var demol := build_mode == "demolish"
	var bgc := Color(0.36, 0.11, 0.10, 0.88) if demol else Color(0.11, 0.33, 0.15, 0.88)
	var bdc := Color(1.0, 0.45, 0.38, 0.95) if demol else Color(0.48, 1.0, 0.58, 0.95)
	c.draw_circle(fc, 66.0, bgc)
	c.draw_arc(fc, 66.0, 0.0, TAU, 48, bdc, 3.5, true)
	if _flash.has("build_confirm"):
		c.draw_arc(fc, 72.0, 0.0, TAU, 48, Color(0.65, 1.0, 0.70, 0.9), 4.5, true)
	var lbl: String = String({"build": "放置", "upgrade": "升级", "repair": "修理", "demolish": "拆除"}.get(build_mode, "放置"))
	_draw_hammer(c, fc + Vector2(0.0, -25.0), 1.05)
	_draw_outlined(c, Vector2(fc.x - 45.0, fc.y + 26.0), String(lbl), 25, Color(0.92, 1.0, 0.90) if not demol else Color(1.0, 0.88, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 90.0, 5)
	c.draw_string(font, Vector2(fc.x - 66.0, fc.y + 90.0), "点地面直接确认", HORIZONTAL_ALIGNMENT_CENTER, 132.0, 12, Color(0.88, 0.98, 0.88, 0.92))


func _draw_build_buttons(c: Control) -> void:
	# 建造入口圆钮（靠近背包/绷带区域上方空白处）
	var bp := _build_btn_c()
	_draw_round_btn(c, bp, 34.0, "", "", bp, build_open, false, false)
	_draw_hammer(c, bp + Vector2(0.0, -10.0), 0.85)
	_draw_outlined(c, Vector2(bp.x - 40.0, bp.y + 28.0), "建造", 14, Color(1.0, 0.90, 0.56) if build_open else Color(0.95, 0.92, 0.84), HORIZONTAL_ALIGNMENT_CENTER, 80.0, 4)
	if _flash.has("toggle_build"):
		c.draw_arc(bp, 40.0, 0.0, TAU, 40, Color(1.0, 0.88, 0.40, 0.9), 3.5, true)
	# 靠近门时的开关门圆钮（建造内外都能用）
	if door_prompt != "":
		var dp := _door_btn_c()
		c.draw_circle(dp, 33.0, Color(0.10, 0.28, 0.16, 0.86))
		c.draw_arc(dp, 33.0, 0.0, TAU, 40, Color(0.50, 0.96, 0.58, 0.9), 2.5, true)
		_draw_outlined(c, Vector2(dp.x - 32.0, dp.y + 7.0), door_prompt, 17, Color(0.86, 1.0, 0.86), HORIZONTAL_ALIGNMENT_CENTER, 64.0, 4)
		_draw_outlined(c, Vector2(dp.x + 24.0, dp.y - 20.0), "F", 12, Color(0.85, 1.0, 0.85), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		if _flash.has("door_toggle"):
			c.draw_arc(dp, 38.0, 0.0, TAU, 40, Color(0.55, 1.0, 0.62, 0.9), 3.5, true)
	# v0.78 靠近工作台时的交互圆钮（「装」「建」「修」+ 设施名，点开制作面板）
	if station_prompt != "" and not station_open:
		var sp := _station_btn_c()
		var sk: String = _near_station_kind if _near_station_kind != "" else "gear"
		var btn_cols := {"gear": Color(0.16, 0.22, 0.34, 0.88), "ammo": Color(0.30, 0.24, 0.12, 0.88), "medic": Color(0.14, 0.28, 0.20, 0.88), "repair": Color(0.24, 0.24, 0.26, 0.88)}
		c.draw_circle(sp, 33.0, btn_cols.get(sk, Color(0.20, 0.24, 0.22, 0.88)))
		c.draw_arc(sp, 33.0, 0.0, TAU, 40, Color(0.62, 0.86, 1.0, 0.9), 2.5, true)
		_draw_outlined(c, Vector2(sp.x - 32.0, sp.y + 8.0), station_prompt, 18, Color(0.92, 0.96, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 64.0, 4)
		_draw_outlined(c, Vector2(sp.x + 22.0, sp.y - 20.0), "E", 12, Color(0.90, 0.96, 1.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	# v0.88 靠近未点燃篝火时的交互圆钮（与工作台同一底部位置，橙红火色）
	if fire_prompt != "" and station_prompt == "" and not station_open:
		var fp := _station_btn_c()
		c.draw_circle(fp, 33.0, Color(0.34, 0.18, 0.08, 0.90))
		c.draw_arc(fp, 33.0, 0.0, TAU, 40, Color(1.0, 0.72, 0.36, 0.92), 2.5, true)
		# 小火苗图标
		c.draw_colored_polygon(PackedVector2Array([fp + Vector2(0.0, -24.0), fp + Vector2(8.0, -8.0), fp + Vector2(0.0, -2.0), fp + Vector2(-8.0, -8.0)]), Color(1.0, 0.56, 0.18))
		c.draw_colored_polygon(PackedVector2Array([fp + Vector2(0.0, -17.0), fp + Vector2(4.5, -9.0), fp + Vector2(0.0, -5.0), fp + Vector2(-4.5, -9.0)]), Color(1.0, 0.88, 0.42))
		_draw_outlined(c, Vector2(fp.x - 34.0, fp.y + 21.0), fire_prompt, 15, Color(1.0, 0.92, 0.80), HORIZONTAL_ALIGNMENT_CENTER, 68.0, 4)
		if _flash.has("light_fire"):
			c.draw_arc(fp, 38.0, 0.0, TAU, 40, Color(1.0, 0.80, 0.45, 0.9), 3.5, true)


func _draw_build_bar(c: Control) -> void:
	# 底部建造面板：半透明深底遮住武器栏，上行 4 模式标签，下行 5 建造件卡
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.055, 0.86)
	bg.border_color = Color(0.90, 0.82, 0.60, 0.28)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(10)
	c.draw_style_box(bg, Rect2(318.0, _h - 276.0, 574.0, 268.0))

	# 面板上方：目标/当前构件状态提示条
	var ip := Rect2(328.0, _h - 306.0, 558.0, 26.0)
	c.draw_rect(ip, Color(0.04, 0.06, 0.06, 0.76))
	c.draw_rect(Rect2(ip.position, Vector2(4.0, ip.size.y)), Color(0.45, 0.92, 1.0) if build_mode != "build" else Color(0.55, 1.0, 0.60))
	var info_line := ""
	if build_mode == "build":
		var desc: String = String({
			"floor": "木地板：铺地基，不挡怪",
			"wall": "木墙：HP300，可升石墙→铁墙",
			"halfwall": "半身墙 1.10m：挡人不挡视线，可升石/铁",
			"lowwall": "矮墙 0.55m：比半身墙矮一半，窗台/阳台边",
			"door": "木门墙：HP260，门洞 1.4m，F 开关门",
			"window": "窗墙：HP280，带十字窗格挡怪",
			"stair": "木楼梯：占一格斜上 2.4m，旋转换朝向",
			"slab": "木楼板：铺在头顶做上层地面；3层起要石墙",
			"spike": "地刺：减速 45% + 每 1.2s 18 伤",
			"campfire": "篝火：只能建在家园里，建好走近按「点燃篝火」驱散家园迷雾",
		}.get(build_piece, "木墙"))
		info_line = ("[%dF·可建到%d层] " % [int(build_cur_level), int(build_unlocked_floors)]) + desc if build_target_sub == "" else build_target_sub
	else:
		info_line = build_target_sub
	_draw_outlined(c, Vector2(ip.position.x + 12.0, ip.position.y + 17.0), info_line, 14, Color(0.92, 0.98, 0.90), HORIZONTAL_ALIGNMENT_LEFT, ip.size.x - 16.0, 3)

	# 退出建造按钮
	var xr := _build_close_rect()
	c.draw_style_box(_sb_btn_dim, xr)
	_draw_outlined(c, Vector2(xr.position.x, xr.position.y + 25.0), "退出", 14, Color(0.92, 0.90, 0.84), HORIZONTAL_ALIGNMENT_CENTER, xr.size.x, 3)

	# 4 模式标签
	for mi in 4:
		var mk: String = BUILD_MODE_KEYS[mi]
		var r := _build_tab_rect(mi)
		var act := build_mode == mk
		if act and mk == "demolish":
			var rsb := StyleBoxFlat.new()
			rsb.bg_color = Color(0.40, 0.13, 0.10, 0.96)
			rsb.border_color = Color(1.0, 0.48, 0.38, 0.95)
			rsb.set_border_width_all(2)
			rsb.set_corner_radius_all(6)
			c.draw_style_box(rsb, r)
		else:
			c.draw_style_box(_sb_btn_ok if act else _sb_slot_idle, r)
		_draw_outlined(c, Vector2(r.position.x, r.position.y + 25.0), String(BUILD_MODE_NAMES[mk]), 16, Color(1.0, 0.95, 0.80) if act else Color(0.84, 0.84, 0.80), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 3)
		if _flash.has("build_mode:" + mk):
			c.draw_rect(r.grow(2.0), Color(1.0, 0.88, 0.4, 0.5), false, 3.0)

	if build_mode == "build":
		# 旋转钮（在面板外左侧空白处）
		var rc := _rotate_c()
		c.draw_circle(rc, 26.0, Color(0.08, 0.12, 0.14, 0.88))
		c.draw_arc(rc, 26.0, 0.0, TAU, 32, Color(0.62, 0.88, 1.0, 0.85), 2.0, true)
		c.draw_arc(rc + Vector2(0.0, -3.0), 11.0, -0.4, PI * 1.15, 24, Color(0.80, 0.95, 1.0), 2.5, true)
		c.draw_colored_polygon(PackedVector2Array([rc + Vector2(-14.0, -2.0), rc + Vector2(-7.0, -12.0), rc + Vector2(-2.0, -1.0)]), Color(0.80, 0.95, 1.0))
		_draw_outlined(c, Vector2(rc.x - 30.0, rc.y - 31.0), "旋转", 12, Color(0.86, 0.96, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 60.0, 3)
		if _flash.has("build_rotate"):
			c.draw_arc(rc, 30.0, 0.0, TAU, 32, Color(0.65, 0.95, 1.0, 0.9), 3.0, true)
		for pi in BUILD_PIECE_KEYS.size():
			var pk: String = BUILD_PIECE_KEYS[pi]
			var r2 := _build_card_rect(pi)
			var act2 := build_piece == pk
			c.draw_style_box(_sb_slot_act if act2 else _sb_slot_idle, r2)
			_draw_outlined(c, Vector2(r2.position.x, r2.position.y + 21.0), String(BUILD_PIECE_NAMES[pk]), 15, Color(1.0, 0.92, 0.64) if act2 else Color(0.92, 0.89, 0.82), HORIZONTAL_ALIGNMENT_CENTER, r2.size.x, 3)
			_draw_build_piece_icon(c, pk, Vector2(r2.position.x + r2.size.x * 0.5, r2.position.y + 52.0))
			var cost := _b_cost(pk)
			var aff := _b_afford(cost)
			_draw_outlined(c, Vector2(r2.position.x, r2.position.y + 93.0), _b_cost_str(cost), 12, Color(0.62, 0.96, 0.68) if aff else Color(1.0, 0.54, 0.42), HORIZONTAL_ALIGNMENT_CENTER, r2.size.x, 3)
			c.draw_string(font, r2.position + Vector2(6.0, 14.0), str(pi + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 1.0, 1.0, 0.38))
			if _flash.has("build_piece:" + pk):
				c.draw_rect(r2.grow(2.0), Color(1.0, 0.88, 0.4, 0.55), false, 3.0)
	else:
		var cr := Rect2(378.0, _h - 224.0, 464.0, 208.0)
		c.draw_style_box(_sb_card, cr)
		var lines: Array = []
		if build_mode == "upgrade":
			lines = [
				"升级模式（点已有建筑或移动光标选中，再点右下「升级」）",
				"木墙/半身墙/矮墙→石：石×10 木×2（半身150→420 矮80→230）",
				"石→铁：石×8 件×4（墙800→1800 半身420→900 矮230→520）",
				"木门→加固铁门：木×4 件×3（HP 260→700）；楼板/楼梯无需修理",
			]
		elif build_mode == "repair":
			lines = [
				"修理模式（点受损的墙 / 门 / 地刺，再点右下「修理」）",
				"木件与地刺：木×2 回满耐久   石墙：石×2   铁墙：件×1",
				"受损建筑头顶会出现红绿血条，修好即回满隐藏。",
				"",
			]
		else:
			lines = [
				"拆除模式（点要拆的建筑，再点右下「拆除」，红色描边）",
				"返还基础材料 50%：木地板还木×3、木墙还木×4",
				"木门还木×4、窗墙还木×3、地刺还木×3 石×1。",
				"",
			]
		for li in lines.size():
			var t: String = lines[li]
			if t != "":
				_draw_outlined(c, Vector2(cr.position.x + 14.0, cr.position.y + 25.0 + float(li) * 27.0), t, 13, Color(0.94, 0.92, 0.84) if li == 0 else Color(0.78, 0.90, 0.78), HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 24.0, 3)


func _draw_build_piece_icon(c: Control, kind: String, p: Vector2) -> void:
	var wood := Color(0.62, 0.45, 0.26)
	var wood_dk := Color(0.38, 0.26, 0.14)
	match kind:
		"floor":
			for i in 3:
				c.draw_rect(Rect2(p.x - 23.0, p.y - 15.0 + float(i) * 11.0, 46.0, 9.0), wood if i % 2 == 0 else Color(0.56, 0.40, 0.23))
				c.draw_rect(Rect2(p.x - 23.0, p.y - 7.5 + float(i) * 11.0, 46.0, 1.5), wood_dk)
		"wall":
			c.draw_rect(Rect2(p.x - 22.0, p.y - 18.0, 44.0, 36.0), wood)
			for i in 4:
				c.draw_line(p + Vector2(-22.0, -9.0 + float(i) * 9.0), p + Vector2(22.0, -9.0 + float(i) * 9.0), wood_dk, 2.0)
			c.draw_rect(Rect2(p.x - 23.0, p.y - 19.0, 5.0, 38.0), wood_dk)
			c.draw_rect(Rect2(p.x + 18.0, p.y - 19.0, 5.0, 38.0), wood_dk)
			c.draw_line(p + Vector2(-16.0, 14.0), p + Vector2(16.0, -14.0), wood_dk, 3.0)
		"door":
			c.draw_rect(Rect2(p.x - 18.0, p.y - 20.0, 36.0, 40.0), wood_dk)
			c.draw_rect(Rect2(p.x - 13.0, p.y - 15.0, 26.0, 35.0), wood)
			c.draw_rect(Rect2(p.x - 11.0, p.y - 11.0, 22.0, 11.0), wood.darkened(0.12))
			c.draw_circle(p + Vector2(7.0, 4.0), 2.5, Color(0.16, 0.16, 0.16))
		"halfwall":
			# 半身墙：只有下半截（1.10m），压顶木条 + 短柱
			c.draw_rect(Rect2(p.x - 22.0, p.y - 2.0, 44.0, 18.0), wood)
			for i in 2:
				c.draw_line(p + Vector2(-22.0, 3.0 + float(i) * 7.0), p + Vector2(22.0, 3.0 + float(i) * 7.0), wood_dk, 2.0)
			c.draw_rect(Rect2(p.x - 23.0, p.y - 5.0, 46.0, 4.0), wood_dk)
			c.draw_rect(Rect2(p.x - 23.0, p.y - 4.0, 5.0, 20.0), wood_dk)
			c.draw_rect(Rect2(p.x + 18.0, p.y - 4.0, 5.0, 20.0), wood_dk)
			c.draw_line(p + Vector2(-22.0, -16.0), p + Vector2(-22.0, -6.0), Color(0.62, 0.96, 0.68, 0.55), 1.5)
			c.draw_line(p + Vector2(22.0, -16.0), p + Vector2(22.0, -6.0), Color(0.62, 0.96, 0.68, 0.55), 1.5)
		"lowwall":
			# 矮墙：再矮一半（0.55m）
			c.draw_rect(Rect2(p.x - 22.0, p.y + 4.0, 44.0, 10.0), wood)
			c.draw_line(p + Vector2(-22.0, 9.0), p + Vector2(22.0, 9.0), wood_dk, 1.5)
			c.draw_rect(Rect2(p.x - 23.0, p.y + 1.0, 46.0, 4.0), wood_dk)
			c.draw_rect(Rect2(p.x - 23.0, p.y + 2.0, 4.0, 12.0), wood_dk)
			c.draw_rect(Rect2(p.x + 19.0, p.y + 2.0, 4.0, 12.0), wood_dk)
			c.draw_line(p + Vector2(-22.0, -14.0), p + Vector2(-22.0, 1.0), Color(0.62, 0.96, 0.68, 0.45), 1.5)
			c.draw_line(p + Vector2(22.0, -14.0), p + Vector2(22.0, 1.0), Color(0.62, 0.96, 0.68, 0.45), 1.5)
		"stair":
			# 楼梯：4 级台阶斜上
			for i in 4:
				var sx := p.x - 24.0 + float(i) * 12.0
				var sy := p.y + 18.0 - float(i) * 9.0
				c.draw_rect(Rect2(sx, sy - 5.0, 12.0, 5.0), wood if i % 2 == 0 else Color(0.56, 0.40, 0.23))
				c.draw_rect(Rect2(sx, sy, 3.0, 8.0), wood_dk)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-26.0, 20.0), p + Vector2(22.0, -18.0), p + Vector2(26.0, -18.0), p + Vector2(-22.0, 20.0)]), Color(0.38, 0.26, 0.14, 0.55))
		"slab":
			# 楼板：水平木板 + 下面两根横梁
			for i in 3:
				c.draw_rect(Rect2(p.x - 23.0, p.y - 10.0 + float(i) * 7.0, 46.0, 6.0), wood if i % 2 == 0 else Color(0.54, 0.39, 0.23))
			c.draw_rect(Rect2(p.x - 23.0, p.y + 11.0, 46.0, 3.0), wood_dk)
			c.draw_rect(Rect2(p.x - 17.0, p.y + 14.0, 6.0, 5.0), wood_dk)
			c.draw_rect(Rect2(p.x + 11.0, p.y + 14.0, 6.0, 5.0), wood_dk)
			c.draw_line(p + Vector2(-23.0, -11.0), p + Vector2(23.0, -11.0), Color(0.86, 0.94, 1.0, 0.5), 1.5)
		"window":
			c.draw_rect(Rect2(p.x - 21.0, p.y - 17.0, 42.0, 34.0), wood)
			c.draw_rect(Rect2(p.x - 15.0, p.y - 11.0, 30.0, 22.0), Color(0.14, 0.20, 0.22))
			c.draw_line(p + Vector2(0.0, -11.0), p + Vector2(0.0, 11.0), wood, 2.5)
			c.draw_line(p + Vector2(-15.0, 0.0), p + Vector2(15.0, 0.0), wood, 2.5)
			c.draw_rect(Rect2(p.x - 23.0, p.y + 17.0, 46.0, 4.0), wood_dk)
		"spike":
			c.draw_rect(Rect2(p.x - 23.0, p.y + 12.0, 46.0, 6.0), wood_dk)
			for i in 5:
				var bx := p.x - 18.0 + float(i) * 9.0
				c.draw_colored_polygon(PackedVector2Array([Vector2(bx - 4.0, p.y + 12.0), Vector2(bx, p.y - 18.0 + float(i % 2) * 4.0), Vector2(bx + 4.0, p.y + 12.0)]), wood)
				c.draw_colored_polygon(PackedVector2Array([Vector2(bx - 1.5, p.y - 10.0), Vector2(bx, p.y - 18.0 + float(i % 2) * 4.0), Vector2(bx + 1.5, p.y - 10.0)]), Color(0.88, 0.80, 0.62))
		"campfire":
			# 石圈 + 交叉柴 + 火焰
			for i in 5:
				var sa := -PI + float(i) * PI / 4.0
				c.draw_circle(p + Vector2(cos(sa) * 21.0, 14.0 + sin(sa) * 6.0), 4.2, Color(0.42, 0.42, 0.40))
			c.draw_line(p + Vector2(-15.0, 12.0), p + Vector2(14.0, 4.0), wood, 5.0)
			c.draw_line(p + Vector2(-14.0, 4.0), p + Vector2(15.0, 12.0), wood_dk, 5.0)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0.0, -20.0), p + Vector2(11.0, 2.0), p + Vector2(0.0, 10.0), p + Vector2(-11.0, 2.0)]), Color(1.0, 0.48, 0.12))
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0.0, -11.0), p + Vector2(5.5, 1.0), p + Vector2(0.0, 6.0), p + Vector2(-5.5, 1.0)]), Color(1.0, 0.86, 0.36))


# ———————————————— v0.78 工作台制作面板（《明日之后》工作台口径：左配方列表 + 右材料/份数/制作 + 顶部制作队列） ————————————————
func _station_btn_c() -> Vector2:
	# v0.87 工作台（装备台/弹药台/医药台/建材台/修理台）交互圆钮同样放到底部功能图标行，与背包并排
	return Vector2(_w - 440.0, _h - 62.0)

func _st_panel_rect() -> Rect2:
	return Rect2(_w * 0.5 - 500.0, _h * 0.5 - 296.0, 1000.0, 592.0)

func _st_close_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + pr.size.x - 118.0, pr.position.y + 20.0, 94.0, 42.0)

func _st_up_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 598.0, pr.position.y + 18.0, 256.0, 46.0)

func _st_queue_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 84.0, pr.size.x - 48.0, 76.0)

func _st_slot_rect(j: int) -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 188.0 + float(j) * 102.0, pr.position.y + 94.0, 96.0, 56.0)

func _st_list_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 24.0, pr.position.y + 172.0, 380.0, 358.0)

func _st_row_rect(i: int) -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 30.0, pr.position.y + 178.0 + float(i) * 58.0, 368.0, 54.0)

func _st_detail_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 416.0, pr.position.y + 172.0, 560.0, 358.0)

func _st_minus_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 448.0, pr.position.y + 428.0, 46.0, 42.0)

func _st_qty_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 498.0, pr.position.y + 428.0, 74.0, 42.0)

func _st_plus_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 576.0, pr.position.y + 428.0, 46.0, 42.0)

func _st_craft_rect() -> Rect2:
	var pr := _st_panel_rect()
	return Rect2(pr.position.x + 698.0, pr.position.y + 418.0, 252.0, 62.0)

func open_station(kind: String) -> void:
	if build_open:
		trigger_ui("toggle_build")
	if bag_open:
		close_bag()
	if attr_open:
		attr_open = false
	station_open = true
	station_kind = kind
	station_sel = 0
	station_qty = 1
	station_toast = ""
	station_toast_t = 0.0
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO


func close_station() -> void:
	station_open = false
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO


func station_note(text: String, ok: bool = true) -> void:
	station_toast = text
	station_toast_ok = ok
	station_toast_t = 2.0


func _st_cur_station():
	return stations_ref.get(station_kind, null)

func _st_max_k(rec: Dictionary) -> int:
	var km: int = int(StationData.MAX_K)
	var cost: Dictionary = rec.get("cost", {})
	for ck in cost.keys():
		var need: int = maxi(1, int(cost[ck]))
		km = mini(km, int(inv_counts.get(ck, 0)) / need)
	return maxi(km, 0)


func _st_step_qty(dir: int) -> void:
	var recipes: Array = StationData.recipes_of(station_kind)
	if station_sel < 0 or station_sel >= recipes.size():
		return
	var km: int = maxi(_st_max_k(recipes[station_sel]), 1)
	station_qty = clampi(station_qty + dir, 1, km)


func _station_click(pos: Vector2) -> bool:
	if _st_close_rect().has_point(pos) or not _st_panel_rect().has_point(pos):
		close_station()
		return true
	var recipes: Array = StationData.recipes_of(station_kind)
	if _st_up_rect().has_point(pos):
		flash_button("st_up", 0.24)
		trigger_ui("st_upgrade:" + station_kind)
		return true
	for i in recipes.size():
		if _st_row_rect(i).has_point(pos):
			if station_sel != i:
				station_sel = i
				station_qty = 1
			return true
	var st = _st_cur_station()
	if st != null:
		for j in mini(st.queue.size(), int(StationData.MAX_QUEUE)):
			if _st_slot_rect(j).has_point(pos):
				flash_button("st_q%d" % j, 0.22)
				trigger_ui("st_cancel:%s:%d" % [station_kind, j])
				return true
	if station_sel < 0 or station_sel >= recipes.size():
		return true
	if _st_minus_rect().has_point(pos):
		_st_step_qty(-1)
		return true
	if _st_plus_rect().has_point(pos):
		_st_step_qty(1)
		return true
	if _st_craft_rect().has_point(pos):
		flash_button("st_craft", 0.24)
		trigger_ui("st_craft:%s:%d:%d" % [station_kind, station_sel, station_qty])
		return true
	return true


func _draw_rec_icon(c: Control, rec: Dictionary, p: Vector2, sc: float, col: Color) -> void:
	var ik: String = String(StationData.recipe_icon(rec))
	if SLOT_KINDS.has(ik):
		_draw_weapon_icon(c, ik, p, sc, col)
	else:
		_draw_surv_icon(c, ik, p, sc)


func _draw_cell_icon(c: Control, k: String, p: Vector2, sc: float, col: Color) -> void:
	if SLOT_KINDS.has(k):
		_draw_weapon_icon(c, k, p, sc, col)
	else:
		_draw_surv_icon(c, k, p, sc)


# ———————————————— v0.86 拾取窗口（明日之后式：尸体/地上物资的小窗口列表，看得到有哪些东西再逐件拿） ————————————————
func _loot_panel_rect() -> Rect2:
	# v0.86.3 明日之后式竖条小框：宽 220、竖排条目（最少 4 行高度，最多 8 行），靠屏幕右侧弹出（不再居中）
	var drows := clampi(loot_entries.size(), 4, 8)
	var body_h := float(drows) * 44.0 - 4.0
	var h := 92.0 + body_h
	# v0.86.4 靠右但留出边距（参考明日之后：右侧留约 7.5% 屏宽，不贴死右缘，也不回到居中；仍在小地图下方弹出）
	var y := minf(268.0, _h - h - 12.0)
	return Rect2(_w - 220.0 - 72.0, maxf(y, 12.0), 220.0, h)

func _loot_body_h() -> float:
	var drows := clampi(loot_entries.size(), 4, 8)
	return float(drows) * 44.0 - 4.0

func _loot_cell_rect(i: int) -> Rect2:
	var pr := _loot_panel_rect()
	return Rect2(pr.position.x + 12.0, pr.position.y + 36.0 + float(i) * 44.0, 196.0, 40.0)

func _loot_all_rect() -> Rect2:
	var pr := _loot_panel_rect()
	return Rect2(pr.position.x + 12.0, pr.position.y + 38.0 + _loot_body_h() + 18.0, 104.0, 28.0)

func _loot_close_rect() -> Rect2:
	var pr := _loot_panel_rect()
	return Rect2(pr.position.x + pr.size.x - 68.0, pr.position.y + 38.0 + _loot_body_h() + 18.0, 56.0, 28.0)


func open_loot(entries: Array, title: String) -> void:
	loot_open = true
	loot_entries = entries
	loot_title = title
	loot_feedback = ""
	loot_feedback_t = 0.0
	loot_flash_i = -1
	if canvas != null:
		canvas.queue_redraw()


func set_loot_entries(entries: Array) -> void:
	loot_entries = entries
	loot_feedback = ""
	loot_feedback_t = 0.0
	if canvas != null:
		canvas.queue_redraw()


func close_loot() -> void:
	loot_open = false
	loot_entries = []
	loot_title = ""
	loot_feedback = ""
	loot_feedback_t = 0.0
	loot_flash_i = -1


func loot_set_feedback(text: String, ok: bool) -> void:
	loot_feedback = text
	loot_feedback_ok = ok
	loot_feedback_t = 2.6


func _loot_click(pos: Vector2) -> bool:
	for i in mini(loot_entries.size(), 8):
		if _loot_cell_rect(i).has_point(pos):
			loot_flash_i = i
			flash_button("loot_take", 0.2)
			trigger_ui("loot_take:%d" % i)
			return true
	if _loot_all_rect().has_point(pos):
		flash_button("loot_all", 0.2)
		trigger_ui("loot_take_all")
		return true
	if _loot_close_rect().has_point(pos):
		trigger_ui("loot_close")
		return true
	return true   # 模态：吞掉窗口外点击，锁住角色操作


func _draw_loot_panel(c: Control) -> void:
	c.draw_rect(Rect2(0.0, 0.0, _w, _h), Color(0.02, 0.025, 0.02, 0.22))
	var pr := _loot_panel_rect()
	c.draw_style_box(_sb_panel, pr)
	# 标题条（暗底金字）+ 右上背包容量
	var tb := Rect2(pr.position.x + 2.0, pr.position.y + 2.0, pr.size.x - 4.0, 30.0)
	c.draw_rect(tb, Color(0.12, 0.10, 0.07, 0.96), true)
	_draw_outlined(c, Vector2(tb.position.x + 10.0, tb.position.y + 22.0), "拾取 · %s" % loot_title, 15, Color(0.99, 0.86, 0.50), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var used: int = player.bag_used_slots() if player != null else 0
	var cap: int = Player3D.BAG_CAPACITY
	_draw_outlined(c, Vector2(tb.position.x, tb.position.y + 21.0), "背包 %d/%d" % [used, cap], 11, Color(1.0, 0.58, 0.46) if used >= cap else Color(0.92, 0.90, 0.80), HORIZONTAL_ALIGNMENT_RIGHT, tb.size.x - 10.0, 3)
	# 竖排条目：左小图标 + 名称 + 右 ×数量 + 拿取，点哪条拿哪件
	var n_draw := mini(loot_entries.size(), 8)
	for i in n_draw:
		var e: Dictionary = loot_entries[i]
		var id := String(e.get("id", ""))
		var cnt := int(e.get("n", 0))
		var def: Dictionary = Player3D.BAG_ITEM_DEFS.get(id, {})
		var q := int(def.get("q", 0))
		var r := _loot_cell_rect(i)
		c.draw_rect(r, Color(0.11, 0.12, 0.10, 0.94), true)
		c.draw_rect(r, Color(0.34, 0.36, 0.28, 0.9), false, 1.0)
		var ib := Rect2(r.position.x + 4.0, r.position.y + 4.0, 32.0, 32.0)
		c.draw_style_box(_bag_cell_sb(q), ib)
		c.draw_rect(Rect2(ib.position.x + 3.0, ib.position.y + 29.0, 26.0, 2.0), BAG_Q_COLORS[clampi(q, 0, BAG_Q_COLORS.size() - 1)])
		_draw_bag_item_icon(c, id, ib.position + Vector2(16.0, 14.0), 0.56)
		_draw_outlined(c, Vector2(r.position.x + 44.0, r.position.y + 26.0), String(Player3D.ITEM_NAMES.get(id, id)), 14, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		_draw_outlined(c, Vector2(r.position.x, r.position.y + 25.0), "×%d" % cnt, 13, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 46.0, 3)
		_draw_outlined(c, Vector2(r.position.x, r.position.y + 24.0), "拿取", 11, Color(0.78, 0.88, 0.66), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0, 3)
		if loot_flash_i == i and _flash.has("loot_take"):
			c.draw_rect(r.grow(1.5), Color(1.0, 0.90, 0.45, 0.80), false, 2.5)
	var body_h := _loot_body_h()
	if n_draw == 0:
		_draw_outlined(c, Vector2(pr.position.x, pr.position.y + 36.0 + body_h * 0.5 + 5.0), "这里已经空了", 15, Color(0.78, 0.80, 0.74), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 3)
	# 提示/反馈行（条目区下方一条）
	var fy := pr.position.y + 36.0 + body_h + 13.0
	if loot_feedback != "" and loot_feedback_t > 0.0:
		var fcol := Color(1.0, 0.86, 0.50) if loot_feedback_ok else Color(1.0, 0.60, 0.44)
		_draw_outlined(c, Vector2(pr.position.x, fy), loot_feedback, 11, fcol, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 3)
	elif loot_entries.size() > 8:
		_draw_outlined(c, Vector2(pr.position.x, fy), "还有 %d 件放不下，先拿前面的" % (loot_entries.size() - 8), 11, Color(1.0, 0.72, 0.50), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 3)
	else:
		_draw_outlined(c, Vector2(pr.position.x, fy), "点条目拿取 · 可全部拾取", 10, Color(0.68, 0.72, 0.66), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 3)
	# 底部：左「全部拾取」绿按钮，右「关闭」
	var ar := _loot_all_rect()
	var has_any: bool = not loot_entries.is_empty()
	c.draw_style_box(_sb_btn_ok if has_any else _sb_btn_dim, ar)
	if _flash.has("loot_all"):
		c.draw_rect(ar.grow(2.0), Color(0.55, 1.0, 0.60, 0.35), false, 2.5)
	_draw_outlined(c, Vector2(ar.position.x, ar.position.y + 20.0), "全部拾取", 14, Color(0.92, 1.0, 0.92) if has_any else Color(0.62, 0.64, 0.60), HORIZONTAL_ALIGNMENT_CENTER, ar.size.x, 3)
	var cr2 := _loot_close_rect()
	c.draw_style_box(_sb_btn_dim, cr2)
	_draw_outlined(c, Vector2(cr2.position.x, cr2.position.y + 20.0), "关闭", 14, Color(1.0, 0.88, 0.66), HORIZONTAL_ALIGNMENT_CENTER, cr2.size.x, 3)


func _draw_station_panel(c: Control) -> void:
	c.draw_rect(Rect2(0.0, 0.0, _w, _h), Color(0.02, 0.025, 0.02, 0.62))
	var pr := _st_panel_rect()
	c.draw_style_box(_sb_panel, pr)
	var info: Dictionary = StationData.info(station_kind)
	var st = _st_cur_station()
	var lv: int = int(st.level) if st != null else 1
	var recipes: Array = StationData.recipes_of(station_kind)
	station_sel = clampi(station_sel, 0, maxi(recipes.size() - 1, 0))

	# —— 标题栏 ——
	_draw_outlined(c, pr.position + Vector2(28.0, 44.0), "%s  Lv.%d" % [String(info.get("name", "工作台")), lv], 27, Color(0.99, 0.93, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	c.draw_string(font, pr.position + Vector2(30.0, 70.0), String(info.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.80, 0.86, 0.78))
	var cr := _st_close_rect()
	c.draw_style_box(_sb_card, cr)
	_draw_outlined(c, Vector2(cr.position.x, cr.position.y + 29.0), "关闭", 20, Color(1.0, 0.86, 0.62), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x, 4)
	# 升级按钮（明日之后：花材料升 Lv.2 → 解锁配方 + 提速 25%）
	var ur := _st_up_rect()
	if lv >= int(StationData.MAX_LEVEL):
		c.draw_style_box(_sb_btn_dim, ur)
		_draw_outlined(c, Vector2(ur.position.x, ur.position.y + 22.0), "已满级 Lv.2", 18, Color(0.68, 0.72, 0.66), HORIZONTAL_ALIGNMENT_CENTER, ur.size.x, 4)
		_draw_outlined(c, Vector2(ur.position.x, ur.position.y + 40.0), "制作提速 25% · 新配方已解锁", 12, Color(0.60, 0.66, 0.60), HORIZONTAL_ALIGNMENT_CENTER, ur.size.x, 3)
	else:
		var up_cost: Dictionary = info.get("up_cost", {})
		var up_ok: bool = true
		var up_parts := PackedStringArray()
		for ck in up_cost.keys():
			var have := int(inv_counts.get(ck, 0))
			var need := int(up_cost[ck])
			if have < need:
				up_ok = false
			up_parts.append("%s %d/%d" % [String({"wood": "木", "stone": "石", "cloth": "布", "parts": "件"}.get(ck, ck)), have, need])
		c.draw_style_box(_sb_btn_ok if up_ok else _sb_btn_dim, ur)
		_draw_outlined(c, Vector2(ur.position.x, ur.position.y + 20.0), "升级 Lv.2 · 解锁新配方", 17, Color(0.92, 1.0, 0.92) if up_ok else Color(0.62, 0.64, 0.60), HORIZONTAL_ALIGNMENT_CENTER, ur.size.x, 4)
		_draw_outlined(c, Vector2(ur.position.x, ur.position.y + 39.0), " ".join(up_parts), 13, Color(1.0, 0.90, 0.62) if up_ok else Color(1.0, 0.62, 0.46), HORIZONTAL_ALIGNMENT_CENTER, ur.size.x, 3)
		if _flash.has("st_up"):
			c.draw_rect(ur.grow(2.0), Color(0.45, 1.0, 0.55, 0.35), false, 3.0)

	# —— 制作队列（最多 6 单，队头按份走进度）——
	var qr := _st_queue_rect()
	c.draw_rect(qr, Color(0.10, 0.085, 0.06, 0.96), true)
	c.draw_rect(qr, Color(0.46, 0.36, 0.20, 0.85), false, 1.5)
	var q: Array = st.queue if st != null else []
	var qn: int = q.size()
	c.draw_string(font, qr.position + Vector2(12.0, 30.0), "制作队列", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.96, 0.90, 0.74))
	c.draw_string(font, qr.position + Vector2(12.0, 52.0), "%d / %d 单" % [qn, int(StationData.MAX_QUEUE)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.86, 0.52) if qn > 0 else Color(0.72, 0.74, 0.68))
	c.draw_string(font, qr.position + Vector2(12.0, 69.0), "点小格取消退料", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.62, 0.64, 0.58))
	for j in int(StationData.MAX_QUEUE):
		var sr := _st_slot_rect(j)
		if j < qn:
			var e: Dictionary = q[j]
			var ridx: int = int(e.get("idx", 0))
			var recj: Dictionary = recipes[ridx] if ridx >= 0 and ridx < recipes.size() else {}
			var is_head: bool = j == 0
			c.draw_rect(sr, Color(0.22, 0.18, 0.10, 0.96) if is_head else Color(0.14, 0.13, 0.11, 0.94), true)
			c.draw_rect(sr, Color(1.0, 0.84, 0.42, 0.95) if is_head else Color(0.55, 0.48, 0.34, 0.75), false, 2.0 if is_head else 1.2)
			if not recj.is_empty():
				_draw_rec_icon(c, recj, sr.position + Vector2(24.0, 24.0), 0.58, Color(0.92, 0.90, 0.80))
				var kk: int = int(e.get("k", 1))
				var dd: int = int(e.get("d", 0))
				c.draw_string(font, sr.position + Vector2(44.0, 20.0), "×%d" % kk, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.90, 0.62))
				c.draw_string(font, sr.position + Vector2(44.0, 38.0), "第%d份" % mini(dd + 1, kk), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.80, 0.82, 0.76))
				if is_head:
					var total: float = maxf(float(e.get("total", 1.0)), 0.05)
					var frac: float = clampf(float(e.get("t", 0.0)) / total, 0.0, 1.0)
					c.draw_rect(Rect2(sr.position.x + 3.0, sr.position.y + sr.size.y - 9.0, sr.size.x - 6.0, 6.0), Color(0.08, 0.08, 0.06, 0.95))
					c.draw_rect(Rect2(sr.position.x + 3.0, sr.position.y + sr.size.y - 9.0, (sr.size.x - 6.0) * frac, 6.0), Color(0.52, 0.96, 0.58))
					c.draw_string(font, sr.position + Vector2(4.0, sr.size.y - 13.0), "剩 %.1fs" % maxf(total - float(e.get("t", 0.0)), 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 1.0, 0.88))
			if _flash.has("st_q%d" % j):
				c.draw_rect(sr.grow(2.0), Color(1.0, 0.55, 0.40, 0.6), false, 2.5)
		else:
			c.draw_rect(sr, Color(0.08, 0.075, 0.06, 0.80), true)
			c.draw_rect(sr, Color(0.34, 0.30, 0.22, 0.55), false, 1.0)
			c.draw_string(font, sr.position + Vector2(0.0, 33.0), "空", HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 14, Color(0.42, 0.40, 0.34, 0.8))

	# —— 左：配方列表（竖排 6 行，选中金框；能做绿点 / 锁 Lv.N / 已排×N）——
	var lr := _st_list_rect()
	c.draw_rect(lr, Color(0.10, 0.085, 0.06, 0.96), true)
	c.draw_rect(lr, Color(0.46, 0.36, 0.20, 0.85), false, 1.5)
	for i in recipes.size():
		if i >= 6:
			break
		var r: Dictionary = recipes[i]
		var rrect := _st_row_rect(i)
		var locked: bool = int(r.get("req", 1)) > lv
		var sel: bool = i == station_sel
		if sel:
			c.draw_rect(rrect, Color(0.26, 0.20, 0.11, 0.98), true)
			c.draw_rect(rrect, Color(1.0, 0.84, 0.42, 0.85), false, 1.5)
			c.draw_rect(Rect2(rrect.position.x, rrect.position.y, 3.0, rrect.size.y), Color(1.0, 0.84, 0.42), true)
		else:
			c.draw_rect(rrect, Color(0.13, 0.115, 0.085, 0.92), true)
		_draw_rec_icon(c, r, rrect.position + Vector2(28.0, 27.0), 0.62, Color(0.42, 0.40, 0.36) if locked else Color(0.95, 0.92, 0.82))
		_draw_outlined(c, rrect.position + Vector2(52.0, 23.0), String(r["title"]), 17, Color(0.58, 0.55, 0.47) if locked else (Color(1.0, 0.88, 0.56) if sel else Color(0.96, 0.92, 0.82)), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		c.draw_string(font, rrect.position + Vector2(52.0, 43.0), String(r.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, 250.0, 12, Color(0.66, 0.70, 0.64) if not locked else Color(0.50, 0.48, 0.42))
		# 右侧状态：已排队数 / 解锁等级 / 能做绿点 / 缺料红点
		var qp := 0
		for e in q:
			if int(e.get("idx", -1)) == i:
				qp += int(e.get("k", 1)) - int(e.get("d", 0))
		if qp > 0:
			c.draw_string(font, Vector2(rrect.position.x + rrect.size.x - 74.0, rrect.position.y + 22.0), "已排×%d" % qp, HORIZONTAL_ALIGNMENT_RIGHT, 66.0, 12, Color(1.0, 0.86, 0.50))
		elif locked:
			c.draw_string(font, Vector2(rrect.position.x + rrect.size.x - 74.0, rrect.position.y + 22.0), "Lv.%d 解锁" % int(r.get("req", 1)), HORIZONTAL_ALIGNMENT_RIGHT, 66.0, 12, Color(0.82, 0.66, 0.42))
		else:
			var okc: bool = _st_max_k(r) > 0
			c.draw_circle(rrect.position + Vector2(rrect.size.x - 16.0, 17.0), 5.0, Color(0.42, 0.88, 0.42) if okc else Color(0.86, 0.42, 0.32))

	# —— 右：选中配方详情（材料 有/需 + 份数 −/+ + 制作大按钮）——
	var dr := _st_detail_rect()
	c.draw_rect(dr, Color(0.115, 0.095, 0.065, 0.97), true)
	c.draw_rect(dr, Color(0.46, 0.36, 0.20, 0.85), false, 1.5)
	if recipes.size() > 0:
		var rec: Dictionary = recipes[station_sel]
		var locked2: bool = int(rec.get("req", 1)) > lv
		var cost: Dictionary = rec.get("cost", {})
		var aff_k: int = _st_max_k(rec)
		var km: int = maxi(aff_k, 1)
		station_qty = clampi(station_qty, 1, km)
		# 标题：图标 + 名称 + 已排
		_draw_rec_icon(c, rec, dr.position + Vector2(54.0, 36.0), 1.05, Color(0.42, 0.40, 0.36) if locked2 else Color(1.0, 0.94, 0.82))
		_draw_outlined(c, dr.position + Vector2(90.0, 38.0), String(rec["title"]), 25, Color(0.60, 0.57, 0.48) if locked2 else Color(0.99, 0.93, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		c.draw_string(font, dr.position + Vector2(92.0, 62.0), String(rec.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, 440.0, 14, Color(0.78, 0.82, 0.74))
		var qp2 := 0
		for e in q:
			if int(e.get("idx", -1)) == station_sel:
				qp2 += int(e.get("k", 1)) - int(e.get("d", 0))
		if qp2 > 0:
			c.draw_string(font, Vector2(dr.position.x + dr.size.x - 164.0, dr.position.y + 36.0), "已排 ×%d" % qp2, HORIZONTAL_ALIGNMENT_RIGHT, 150.0, 15, Color(1.0, 0.86, 0.50))
		# 材料明细
		c.draw_string(font, dr.position + Vector2(32.0, 96.0), "所需材料", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.88, 0.58))
		var mi := 0
		for ck in cost.keys():
			var have := int(inv_counts.get(ck, 0))
			var need_each := int(cost[ck])
			var need := need_each
			var ly: float = 124.0 + float(mi) * 36.0
			var row_bg := Rect2(dr.position.x + 26.0, dr.position.y + ly - 22.0, dr.size.x - 52.0, 32.0)
			c.draw_rect(row_bg, Color(0.08, 0.07, 0.05, 0.85), true)
			_draw_cell_icon(c, String(ck), row_bg.position + Vector2(20.0, 16.0), 0.46, Color(0.92, 0.90, 0.80))
			c.draw_string(font, row_bg.position + Vector2(42.0, 22.0), String(Player3D.ITEM_NAMES.get(ck, ck)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.94, 0.92, 0.84))
			var enough: bool = have >= need
			c.draw_string(font, Vector2(row_bg.position.x + 150.0, row_bg.position.y + 22.0), "已有 %d / 需要 %d" % [have, need], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.58, 0.96, 0.62) if enough else Color(1.0, 0.56, 0.42))
			if station_qty > 1:
				c.draw_string(font, Vector2(row_bg.position.x + row_bg.size.x - 132.0, row_bg.position.y + 22.0), "×%d 份 = %d" % [station_qty, need * station_qty], HORIZONTAL_ALIGNMENT_RIGHT, 120.0, 14, Color(1.0, 0.86, 0.52) if have >= need * station_qty else Color(1.0, 0.56, 0.42))
			mi += 1
		if mi == 0:
			c.draw_string(font, dr.position + Vector2(32.0, 128.0), "无需材料", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.80, 0.86, 0.78))
		# 单份耗时（Lv2 提速）
		var speed_mul: float = float(StationData.LV2_SPEED) if lv >= int(StationData.MAX_LEVEL) else 1.0
		var unit_t: float = float(rec.get("time", 1.0)) * speed_mul
		c.draw_string(font, dr.position + Vector2(32.0, 188.0), "单份耗时 %.1fs%s · 队列最多 %d 单" % [unit_t, "（Lv.2 提速 25%）" if lv >= int(StationData.MAX_LEVEL) else "", int(StationData.MAX_QUEUE)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.80, 0.84, 0.78))
		if locked2:
			c.draw_string(font, dr.position + Vector2(32.0, 210.0), "把设施升到 Lv.%d 解锁这个配方" % int(rec.get("req", 2)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.98, 0.72, 0.46))
		# 份数步进器
		c.draw_string(font, dr.position + Vector2(32.0, 248.0), "份数", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.88, 0.58))
		var mr := _st_minus_rect()
		var qtr := _st_qty_rect()
		var plr := _st_plus_rect()
		var can_dec: bool = station_qty > 1
		var can_inc: bool = station_qty < km
		c.draw_style_box(_sb_card if can_dec else _sb_btn_dim, mr)
		_draw_outlined(c, Vector2(mr.position.x, mr.position.y + 28.0), "−", 24, Color(1.0, 0.90, 0.62) if can_dec else Color(0.5, 0.5, 0.46), HORIZONTAL_ALIGNMENT_CENTER, mr.size.x, 4)
		c.draw_rect(qtr, Color(0.07, 0.06, 0.05, 0.95), true)
		c.draw_rect(qtr, Color(0.58, 0.46, 0.26, 0.85), false, 1.2)
		_draw_outlined(c, Vector2(qtr.position.x, qtr.position.y + 29.0), "×%d" % station_qty, 22, Color(1.0, 0.92, 0.66), HORIZONTAL_ALIGNMENT_CENTER, qtr.size.x, 4)
		c.draw_style_box(_sb_card if can_inc else _sb_btn_dim, plr)
		_draw_outlined(c, Vector2(plr.position.x, plr.position.y + 28.0), "＋", 22, Color(1.0, 0.90, 0.62) if can_inc else Color(0.5, 0.5, 0.46), HORIZONTAL_ALIGNMENT_CENTER, plr.size.x, 4)
		# 制作按钮
		var cbr := _st_craft_rect()
		var can_c: bool = (not locked2) and aff_k > 0 and qn < int(StationData.MAX_QUEUE)
		c.draw_style_box(_sb_btn_ok if can_c else _sb_btn_dim, cbr)
		if locked2:
			_draw_outlined(c, Vector2(cbr.position.x, cbr.position.y + 40.0), "Lv.%d 解锁" % int(rec.get("req", 2)), 24, Color(0.62, 0.60, 0.54), HORIZONTAL_ALIGNMENT_CENTER, cbr.size.x, 4)
		elif qn >= int(StationData.MAX_QUEUE):
			_draw_outlined(c, Vector2(cbr.position.x, cbr.position.y + 40.0), "队列已满", 24, Color(0.62, 0.60, 0.54), HORIZONTAL_ALIGNMENT_CENTER, cbr.size.x, 4)
		elif aff_k <= 0:
			_draw_outlined(c, Vector2(cbr.position.x, cbr.position.y + 40.0), "材料不足", 24, Color(0.62, 0.60, 0.54), HORIZONTAL_ALIGNMENT_CENTER, cbr.size.x, 4)
		else:
			_draw_outlined(c, Vector2(cbr.position.x, cbr.position.y + 28.0), "制  作", 27, Color(0.92, 1.0, 0.92), HORIZONTAL_ALIGNMENT_CENTER, cbr.size.x, 4)
			c.draw_string(font, Vector2(cbr.position.x, cbr.position.y + 51.0), "排 1 单 · %d 份 · 当场扣料" % station_qty, HORIZONTAL_ALIGNMENT_CENTER, cbr.size.x, 13, Color(0.80, 0.96, 0.82))
		if _flash.has("st_craft"):
			c.draw_rect(cbr.grow(2.0), Color(0.45, 1.0, 0.55, 0.4), false, 3.0)
		# 底部说明行
		c.draw_string(font, dr.position + Vector2(32.0, 340.0), "靠近工作台点圆钮 / 按 E 打开 · 走开也会继续做", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.60, 0.64, 0.58))

	# —— 底部操作提示（排上了 / 做好了 / 材料不够…）——
	if station_toast_t > 0.0 and station_toast != "":
		var tc: Color = Color(0.56, 0.98, 0.62) if station_toast_ok else Color(1.0, 0.58, 0.44)
		_draw_outlined(c, pr.position + Vector2(30.0, pr.size.y - 22.0), station_toast, 17, tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	else:
		c.draw_string(font, pr.position + Vector2(30.0, pr.size.y - 22.0), "《明日之后》工作台口径：选配方 → 定份数 → 制作排队；离台也继续做，做完自动进背包", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.66, 0.60))


# ———————————————— v0.89 世界地图 / 划区生成局部地图 ————————————————
func _world_panel_rect() -> Rect2:
	return Rect2(40.0, 26.0, 1200.0, 668.0)


func _world_map_rect() -> Rect2:
	return Rect2(70.0, 104.0, 584.0, 584.0)


func _world_right_x() -> float:
	return 690.0


func _world_right_w() -> float:
	return 520.0


func _world_close_rect() -> Rect2:
	var pr := _world_panel_rect()
	return Rect2(pr.position.x + pr.size.x - 108.0, pr.position.y + 16.0, 84.0, 40.0)


func _world_cell_side() -> float:
	return _world_map_rect().size.x / float(WorldRegionsConst.GRID)


func _world_cell_px(cx: int, cz: int, cw: int = 1, ch: int = 1) -> Rect2:
	var mr := _world_map_rect()
	var side := _world_cell_side()
	return Rect2(mr.position.x + float(cx) * side, mr.position.y + float(cz) * side, float(cw) * side, float(ch) * side)


func _world_biome_rect(i: int) -> Rect2:
	var col := i % 3
	var row := int(i / 3)
	var x := _world_right_x() + float(col) * 172.0
	var y := _world_panel_rect().position.y + 152.0 + float(row) * 52.0
	return Rect2(x, y, 162.0, 46.0)


func _world_name_rect() -> Rect2:
	return Rect2(_world_right_x(), _world_panel_rect().position.y + 300.0, 388.0, 44.0)


func _world_create_rect() -> Rect2:
	return Rect2(_world_right_x(), _world_panel_rect().position.y + 358.0, 318.0, 50.0)


func _world_clear_rect() -> Rect2:
	return Rect2(_world_right_x() + 334.0, _world_panel_rect().position.y + 358.0, 154.0, 50.0)


func _world_delete_badge_rect(r: Dictionary) -> Rect2:
	# 地图上区域块右上角的删除小 ×（营地不可删；太小的 1 格块不显示）
	if int(r.get("id", 0)) == 0:
		return Rect2()
	var rr := _world_cell_px(int(r.get("cx", 0)), int(r.get("cz", 0)), int(r.get("cw", 1)), int(r.get("ch", 1)))
	# 够大的块把 × 放在块内右上角，避免压到区域中心；1 格小块把 × 贴在块右上角外侧一半
	var ctr: Vector2
	if rr.size.x >= 32.0 and rr.size.y >= 32.0:
		ctr = Vector2(rr.end.x - 9.0, rr.position.y + 9.0)
	else:
		ctr = Vector2(rr.end.x - 1.0, rr.position.y + 1.0)
	return Rect2(ctr.x - 7.0, ctr.y - 7.0, 14.0, 14.0)


func _world_sel_cells() -> Rect2i:
	if world_sel_start.x < 0 or world_sel_end.x < 0:
		return Rect2i()
	var x0 := mini(world_sel_start.x, world_sel_end.x)
	var z0 := mini(world_sel_start.y, world_sel_end.y)
	var x1 := maxi(world_sel_start.x, world_sel_end.x)
	var z1 := maxi(world_sel_start.y, world_sel_end.y)
	return Rect2i(x0, z0, x1 - x0 + 1, z1 - z0 + 1)


func _world_pending() -> Dictionary:
	var rr := _world_sel_cells()
	if rr.size.x <= 0 or rr.size.y <= 0 or world_ref == null:
		return {}
	if not world_ref.can_place(rr.position.x, rr.position.y, rr.size.x, rr.size.y):
		return {}
	return {
		"biome": world_biome, "name": world_name if world_name.strip_edges() != "" else world_ref.auto_name(world_biome),
		"cx": rr.position.x, "cz": rr.position.y, "cw": rr.size.x, "ch": rr.size.y,
	}


func _world_sel_valid() -> bool:
	var rr := _world_sel_cells()
	return rr.size.x > 0 and rr.size.y > 0 and world_ref != null and world_ref.can_place(rr.position.x, rr.position.y, rr.size.x, rr.size.y)


func _world_show_msg(msg: String) -> void:
	world_msg = msg
	world_msg_t = 2.4


func open_world() -> void:
	if bag_open:
		close_bag()
	if attr_open:
		attr_open = false
	if station_open:
		close_station()
	if loot_open:
		close_loot()
	if build_open:
		trigger_ui("toggle_build")
	world_open = true
	world_name_editing = false
	world_dragging = false
	world_msg = ""
	world_msg_t = 0.0
	if world_ref != null and world_sel_start.x >= 0:
		pass
	if world_name == "" and world_ref != null:
		world_name = world_ref.auto_name(world_biome)
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO
	if canvas != null:
		canvas.queue_redraw()


func close_world() -> void:
	world_open = false
	world_dragging = false
	world_name_editing = false
	move_vec = Vector2.ZERO
	fire_held = false
	_joy_id = -99
	_fire_id = -99
	_knob_off = Vector2.ZERO
	if canvas != null:
		canvas.queue_redraw()


func toggle_world() -> void:
	if world_open:
		close_world()
	else:
		open_world()


func _world_pos_to_cell(pos: Vector2) -> Vector2i:
	var mr := _world_map_rect()
	var u := clampf((pos.x - mr.position.x) / mr.size.x, 0.0, 0.9999)
	var v := clampf((pos.y - mr.position.y) / mr.size.y, 0.0, 0.9999)
	return Vector2i(int(u * float(WorldRegionsConst.GRID)), int(v * float(WorldRegionsConst.GRID)))


func _world_reset_sel(cell: Vector2i) -> void:
	world_sel_start = cell
	world_sel_end = cell
	if not world_name_manual or world_name.strip_edges() == "":
		world_name = world_ref.auto_name(world_biome) if world_ref != null else "新区域"
		world_name_manual = false


func _world_click(pos: Vector2) -> bool:
	var pr := _world_panel_rect()
	var mr := _world_map_rect()
	if _world_close_rect().has_point(pos) or not pr.has_point(pos):
		close_world()
		return true
	if _world_name_rect().has_point(pos):
		world_name_editing = true
		world_name_manual = true
		return true
	world_name_editing = false
	# 地形类型
	for i in WorldRegionsConst.BIOME_ORDER.size():
		if _world_biome_rect(i).has_point(pos):
			world_biome = String(WorldRegionsConst.BIOME_ORDER[i])
			if not world_name_manual or world_name.strip_edges() == "":
				world_name = world_ref.auto_name(world_biome) if world_ref != null else "新区域"
			return true
	if _world_clear_rect().has_point(pos):
		world_sel_start = Vector2i(-1, -1)
		world_sel_end = Vector2i(-1, -1)
		world_name_manual = false
		return true
	if _world_create_rect().has_point(pos):
		if _world_sel_valid():
			trigger_ui("world_create")
		else:
			_world_show_msg("请先在地图上框选一块不与已有区域重叠的格子")
		return true
	# 世界地图上先判删除 ×（1 格小块的 × 会探出块外一点），再判点区域块/图标 → 前往该区域
	if mr.has_point(pos) and world_ref != null:
		for r in world_ref.regions:
			var br := _world_delete_badge_rect(r)
			if br.size.x > 0.0 and br.has_point(pos):
				trigger_ui("world_delete:%d" % int(r.get("id", -1)))
				return true
		var cell := _world_pos_to_cell(pos)
		var reg: Dictionary = world_ref.region_at_cell(cell.x, cell.y)
		if not reg.is_empty():
			trigger_ui("world_enter:%d" % int(reg.get("id", -1)))
			return true
	if mr.has_point(pos):
		var cell := _world_pos_to_cell(pos)
		world_dragging = true
		_world_reset_sel(cell)
		return true
	return true


func _world_drag(pos: Vector2) -> void:
	if not world_dragging:
		return
	var c := _world_pos_to_cell(pos)
	if c != world_sel_end:
		world_sel_end = c


func _world_up(_pos: Vector2) -> void:
	world_dragging = false


func _world_key(event: InputEventKey) -> bool:
	if world_name_editing:
		if event.keycode == KEY_ESCAPE:
			world_name_editing = false
			return true
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_TAB:
			world_name_editing = false
			return true
		if event.keycode == KEY_BACKSPACE:
			if world_name.length() > 0:
				world_name = world_name.substr(0, world_name.length() - 1)
			return true
		var ch := char(event.unicode)
		if event.unicode >= 32 and event.unicode != 127 and world_name.length() < 12:
			world_name += ch
			world_name_manual = true
		return true
	if event.keycode == KEY_ESCAPE:
		close_world()
		return true
	return false


func _world_btn(c: Control, rect: Rect2, text: String, enabled: bool, active: bool, base_col: Color = Color(0.16, 0.18, 0.17)) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = base_col if enabled else Color(0.10, 0.11, 0.11, 0.85)
	sb.border_color = Color(1.0, 0.80, 0.36, 0.95) if active else (Color(0.92, 0.88, 0.76, 0.38) if enabled else Color(0.55, 0.55, 0.52, 0.28))
	sb.set_border_width_all(2 if (active or enabled) else 1)
	sb.set_corner_radius_all(6)
	c.draw_style_box(sb, rect)
	var col := Color(0.98, 0.94, 0.84) if enabled else Color(0.60, 0.60, 0.56)
	_draw_outlined(c, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 6.0), text, 17 if rect.size.y < 40.0 else 19, col, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 3)


func _world_cur_tag(c: Control, rr: Rect2) -> void:
	# 当前所在区域左上角金色「当前」小牌
	var tr := Rect2(rr.position.x + 5.0, rr.position.y + 5.0, 40.0, 17.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.72, 0.26, 0.96)
	sb.set_corner_radius_all(4)
	c.draw_style_box(sb, tr)
	_draw_outlined(c, Vector2(tr.position.x, tr.position.y + 13.0), "当前", 11, Color(0.16, 0.11, 0.04), HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, 1)


func _world_biome_icon(c: Control, biome: String, ctr: Vector2, size: float, col: Color) -> void:
	# 按地形画一枚小图标（世界地图区域块与图例共用）：s ≈ 图标半高（像素）
	var s := size
	var dark := Color(col.r * 0.32, col.g * 0.32, col.b * 0.32, col.a)
	match biome:
		"camp":
			# 帐篷 + 篝火
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.95, s * 0.72), ctr + Vector2(-s * 0.25, -s * 0.78), ctr + Vector2(s * 0.45, s * 0.72)]), col)
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.25, -s * 0.78), ctr + Vector2(s * 0.12, s * 0.72), ctr + Vector2(-s * 0.02, s * 0.72)]), dark)
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.52, -s * 0.10), ctr + Vector2(s * 1.05, s * 0.72), ctr + Vector2(s * 0.25, s * 0.72)]), col.darkened(0.12))
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.20, s * 0.78), ctr + Vector2(s * 0.40, s * 0.10), ctr + Vector2(s * 0.60, s * 0.78)]), Color(1.0, 0.66, 0.24, 1.0))
		"wasteland":
			# 裂地荒原：两块石头 + 裂缝
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.95, s * 0.62), ctr + Vector2(-s * 0.70, -s * 0.25), ctr + Vector2(-s * 0.12, -s * 0.62), ctr + Vector2(s * 0.18, s * 0.10), ctr + Vector2(s * 0.05, s * 0.62)]), col)
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.18, s * 0.62), ctr + Vector2(s * 0.48, 0.02), ctr + Vector2(s * 0.92, s * 0.20), ctr + Vector2(s * 0.98, s * 0.62)]), col.darkened(0.18))
			c.draw_line(ctr + Vector2(-s * 0.95, s * 0.68), ctr + Vector2(s * 0.98, s * 0.68), dark, maxf(1.4, s * 0.14), true)
		"woods":
			# 两层松树 + 树干
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(0.0, -s), ctr + Vector2(s * 0.72, s * 0.12), ctr + Vector2(-s * 0.72, s * 0.12)]), col)
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(0.0, -s * 0.32), ctr + Vector2(s * 0.92, s * 0.62), ctr + Vector2(-s * 0.92, s * 0.62)]), col.darkened(0.10))
			c.draw_rect(Rect2(ctr + Vector2(-s * 0.16, s * 0.56), Vector2(s * 0.32, s * 0.42)), dark)
		"town":
			# 小楼：墙体 + 屋顶 + 门窗
			c.draw_rect(Rect2(ctr + Vector2(-s * 0.72, -s * 0.12), Vector2(s * 1.44, s * 0.88)), col)
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.98, -s * 0.10), ctr + Vector2(0.0, -s * 0.92), ctr + Vector2(s * 0.98, -s * 0.10)]), col.darkened(0.16))
			c.draw_rect(Rect2(ctr + Vector2(-s * 0.18, s * 0.24), Vector2(s * 0.36, s * 0.52)), dark)
			c.draw_rect(Rect2(ctr + Vector2(s * 0.26, -s * 0.02), Vector2(s * 0.24, s * 0.24)), dark)
		"industrial":
			# 厂房 + 锯齿屋顶 + 烟囱
			c.draw_rect(Rect2(ctr + Vector2(-s * 0.95, -s * 0.08), Vector2(s * 1.45, s * 0.80)), col)
			for k in 3:
				var x0 := ctr.x - s * 0.95 + float(k) * s * 0.48
				c.draw_colored_polygon(PackedVector2Array([Vector2(x0, ctr.y - s * 0.08), Vector2(x0 + s * 0.48, ctr.y - s * 0.56), Vector2(x0 + s * 0.48, ctr.y - s * 0.08)]), col.darkened(0.16))
			c.draw_rect(Rect2(ctr + Vector2(s * 0.52, -s * 0.95), Vector2(s * 0.30, s * 0.88)), col.darkened(0.22))
			c.draw_rect(Rect2(ctr + Vector2(-s * 0.55, s * 0.26), Vector2(s * 0.26, s * 0.30)), dark)
			c.draw_rect(Rect2(ctr + Vector2(-s * 0.12, s * 0.26), Vector2(s * 0.26, s * 0.30)), dark)
		_:  # river
			# 三道水波 + 岸线
			for k in 3:
				var yy := ctr.y - s * 0.52 + float(k) * s * 0.48
				var pts := PackedVector2Array()
				for j in 7:
					var xx := ctr.x - s * 0.95 + float(j) / 6.0 * s * 1.9
					pts.append(Vector2(xx, yy + sin(float(j) * 1.9 + float(k) * 0.8) * s * 0.15))
				c.draw_polyline(pts, col if k != 1 else col.darkened(0.14), maxf(1.5, s * 0.18), true)
			c.draw_line(ctr + Vector2(-s * 0.95, s * 0.86), ctr + Vector2(s * 0.95, s * 0.86), dark, maxf(1.2, s * 0.12), true)


func _draw_world_panel(c: Control) -> void:
	c.draw_rect(Rect2(0.0, 0.0, _w, _h), Color(0.012, 0.016, 0.016, 0.88))
	var pr := _world_panel_rect()
	# 面板实底（避免透出背后场景，看着像悬空没底）
	c.draw_rect(pr.grow(-2.0), Color(0.070, 0.082, 0.076, 1.0))
	c.draw_style_box(_sb_panel, pr)
	var mr := _world_map_rect()
	# 标题
	_draw_outlined(c, pr.position + Vector2(30.0, 38.0), "世界地图", 27, Color(0.99, 0.93, 0.78), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	_draw_outlined(c, Vector2(mr.position.x, mr.position.y - 8.0), "1024×1024m · 每格 32m · 点地图上的区域图标直接前往；空白格拖框可划新区域", 13, Color(0.72, 0.76, 0.70), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	_world_btn(c, _world_close_rect(), "关闭", true, false)

	# —— 地图底：深色外框 + 明显的地图底色 + 淡淡的地形色斑（不是纯黑空底）——
	c.draw_rect(mr.grow(5.0), Color(0.025, 0.032, 0.030, 1.0))
	c.draw_rect(mr.grow(5.0), Color(0.96, 0.79, 0.38, 0.42), false, 1.6)
	c.draw_rect(mr, Color(0.155, 0.195, 0.175, 1.0))
	# 地表色斑：按格子坐标用固定公式铺几片大地形色，给空白处一层“地图底”质感
	var side := _world_cell_side()
	var patches := [
		[Vector2(0.20, 0.26), Vector2(0.30, 0.22), Color(0.34, 0.46, 0.30, 0.14)],
		[Vector2(0.74, 0.20), Vector2(0.26, 0.30), Color(0.40, 0.38, 0.30, 0.13)],
		[Vector2(0.52, 0.56), Vector2(0.34, 0.26), Color(0.26, 0.34, 0.40, 0.13)],
		[Vector2(0.22, 0.80), Vector2(0.28, 0.20), Color(0.38, 0.36, 0.26, 0.12)],
		[Vector2(0.84, 0.78), Vector2(0.22, 0.24), Color(0.30, 0.42, 0.40, 0.12)],
	]
	for pt in patches:
		var pc: Vector2 = pt[0]
		var psz: Vector2 = pt[1]
		var pcol: Color = pt[2]
		c.draw_circle(Vector2(mr.position.x + pc.x * mr.size.x, mr.position.y + pc.y * mr.size.y), psz.x * mr.size.x * 0.55, pcol)
		c.draw_circle(Vector2(mr.position.x + pc.x * mr.size.x + psz.x * mr.size.x * 0.35, mr.position.y + pc.y * mr.size.y), psz.y * mr.size.y * 0.45, pcol)
	# 四边内阴影，让地图底看起来有厚度
	for k in 6:
		var ins := 2.0 + float(k) * 4.0
		c.draw_rect(mr.grow(-ins), Color(0.0, 0.0, 0.0, 0.10), false, 5.0)
	# 网格
	for i in WorldRegionsConst.GRID + 1:
		var a := 0.26 if i % 4 == 0 else 0.12
		var col := Color(0.74, 0.84, 0.76, a)
		c.draw_line(Vector2(mr.position.x + float(i) * side, mr.position.y), Vector2(mr.position.x + float(i) * side, mr.end.y), col, 1.0)
		c.draw_line(Vector2(mr.position.x, mr.position.y + float(i) * side), Vector2(mr.end.x, mr.position.y + float(i) * side), col, 1.0)
	# 地图内描边
	c.draw_rect(mr, Color(0.96, 0.88, 0.66, 0.55), false, 1.5)

	# —— 地图上的所有区域块（直接点图标前往）——
	if world_ref != null:
		var cur_id: int = int(region_info.get("id", -2)) if region_info.size() > 0 else 0
		for r in world_ref.regions:
			var rid := int(r.get("id", 0))
			var cx := int(r.get("cx", 0))
			var cz := int(r.get("cz", 0))
			var cw := int(r.get("cw", 1))
			var ch := int(r.get("ch", 1))
			var rr := _world_cell_px(cx, cz, cw, ch)
			var biome := String(r.get("biome", "wasteland"))
			var base: Color = world_ref.biome_color(biome)
			var is_cur: bool = rid == cur_id
			# 块底：投影 + 地形色 + 内描边
			c.draw_rect(Rect2(rr.position + Vector2(2.0, 3.0), rr.size), Color(0.0, 0.0, 0.0, 0.42))
			var fill := base.darkened(0.10)
			fill.a = 0.94
			c.draw_rect(rr.grow(-1.0), fill)
			c.draw_rect(rr.grow(-3.0), Color(1.0, 1.0, 1.0, 0.10), false, 1.0)
			if is_cur:
				c.draw_rect(rr.grow(-1.0), Color(1.0, 0.82, 0.36, 0.98), false, 3.0)
			else:
				c.draw_rect(rr.grow(-1.0), Color(0.98, 0.94, 0.82, 0.62), false, 1.6)
			var nm := String(r.get("name", ""))
			var sz: Vector2i = world_ref.region_size_m(r)
			var icon_col := Color(0.99, 0.96, 0.86)
			var w := rr.size.x
			var h := rr.size.y
			if w >= 96.0 and h >= 64.0:
				# 大块：左侧图标 + 右侧名称/尺寸
				_world_biome_icon(c, biome, Vector2(rr.position.x + 22.0, rr.position.y + h * 0.5 - 2.0), minf(30.0, h * 0.42), icon_col)
				_draw_outlined(c, Vector2(rr.position.x + 42.0, rr.position.y + 24.0), nm, 16, Color(0.99, 0.97, 0.90), HORIZONTAL_ALIGNMENT_LEFT, maxf(40.0, w - 100.0), 3)
				_draw_outlined(c, Vector2(rr.position.x + 42.0, rr.position.y + 43.0), "%s · %d×%dm" % [String(WorldRegionsConst.BIOME_NAMES.get(biome, biome)), sz.x, sz.y], 12, Color(0.90, 0.92, 0.86), HORIZONTAL_ALIGNMENT_LEFT, maxf(40.0, w - 100.0), 3)
				if is_cur:
					_world_cur_tag(c, rr)
			elif w >= 42.0 and h >= 42.0:
				# 中等块：图标居中偏上 + 下方名称 + 尺寸
				var icon_sz := clampf(minf(w, h) * 0.34, 13.0, 20.0)
				_world_biome_icon(c, biome, Vector2(rr.position.x + w * 0.5, rr.position.y + h * 0.30), icon_sz, icon_col)
				_draw_outlined(c, Vector2(rr.position.x, rr.position.y + h * 0.62), nm, 10 if w < 64.0 else 11, Color(0.99, 0.97, 0.90), HORIZONTAL_ALIGNMENT_CENTER, w, 3)
				if h >= 54.0:
					_draw_outlined(c, Vector2(rr.position.x, rr.position.y + h * 0.62 + 13.0), "%d×%dm" % [sz.x, sz.y], 9, Color(0.88, 0.90, 0.84), HORIZONTAL_ALIGNMENT_CENTER, w, 3)
				if is_cur:
					c.draw_rect(rr.grow(-1.0), Color(1.0, 0.82, 0.36, 0.98), false, 2.5)
			else:
				# 小块（1~2 格）：只画居中图标
				_world_biome_icon(c, biome, rr.get_center(), clampf(minf(w, h) * 0.34, 6.0, 13.0), icon_col)
			# 非营地且块够大：右上角删除 ×
			var dbr := _world_delete_badge_rect(r)
			if dbr.size.x > 0.0:
				var dc := dbr.get_center()
				c.draw_circle(dc, 7.0, Color(0.10, 0.06, 0.06, 0.90))
				c.draw_arc(dc, 7.0, 0.0, TAU, 18, Color(1.0, 0.62, 0.50, 0.94), 1.5, true)
				c.draw_line(dc + Vector2(-3.0, -3.0), dc + Vector2(3.0, 3.0), Color(1.0, 0.86, 0.80), 1.7, true)
				c.draw_line(dc + Vector2(-3.0, 3.0), dc + Vector2(3.0, -3.0), Color(1.0, 0.86, 0.80), 1.7, true)

	# —— 当前框选 ——
	var sel := _world_sel_cells()
	if sel.size.x > 0 and sel.size.y > 0:
		var sr := _world_cell_px(sel.position.x, sel.position.y, sel.size.x, sel.size.y)
		var valid := _world_sel_valid()
		var scol := Color(0.34, 0.92, 0.52) if valid else Color(0.98, 0.36, 0.28)
		var sfill := scol
		sfill.a = 0.28
		c.draw_rect(sr, sfill)
		c.draw_rect(sr.grow(-1.0), Color(scol.r, scol.g, scol.b, 0.98), false, 3.0)
		# 四角标记
		for corner in [sr.position, Vector2(sr.end.x, sr.position.y), sr.end, Vector2(sr.position.x, sr.end.y)]:
			c.draw_circle(corner, 4.5, Color(1.0, 0.98, 0.90, 0.98))
		if not valid:
			_draw_outlined(c, Vector2(sr.position.x, maxf(mr.position.y + 22.0, sr.position.y - 4.0)), "与已有区域重叠", 14, Color(1.0, 0.55, 0.44), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)

	# 地图左下角标注（两行：格尺 + 开关提示）
	c.draw_rect(Rect2(mr.position.x + 8.0, mr.end.y - 50.0, 300.0, 42.0), Color(0.03, 0.04, 0.04, 0.82))
	_draw_outlined(c, Vector2(mr.position.x + 16.0, mr.end.y - 33.0), "格 = 32m   世界 = 1024×1024m", 13, Color(0.92, 0.92, 0.84), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	_draw_outlined(c, Vector2(mr.position.x + 16.0, mr.end.y - 15.0), "M 键 / 底部「地图」圆钮 开关 · 右上小地图只做显示", 11, Color(0.76, 0.80, 0.74), HORIZONTAL_ALIGNMENT_LEFT, -1, 2)

	# —— 右栏：① 划区 ——
	var rx := _world_right_x()
	var ry := pr.position.y
	_draw_outlined(c, Vector2(rx, ry + 96.0), "① 划区", 22, Color(0.99, 0.92, 0.74), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var info := "未选区域 — 在左侧地图上点选或拖框"
	if sel.size.x > 0 and sel.size.y > 0:
		var msg := "选中 %d×%d 格 = %d×%dm" % [sel.size.x, sel.size.y, sel.size.x * 32, sel.size.y * 32]
		if not _world_sel_valid():
			msg += "（不可用）"
		info = msg
	_draw_outlined(c, Vector2(rx, ry + 126.0), info, 16, Color(0.86, 0.88, 0.82), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)

	# 地形类型
	for i in WorldRegionsConst.BIOME_ORDER.size():
		var key := String(WorldRegionsConst.BIOME_ORDER[i])
		var br := _world_biome_rect(i)
		var bcol: Color = WorldRegionsConst.BIOME_COLORS[key]
		_world_btn(c, br, String(WorldRegionsConst.BIOME_NAMES[key]), true, world_biome == key, bcol.darkened(0.42))
		c.draw_rect(Rect2(br.position.x + 8.0, br.position.y + 12.0, 8.0, br.size.y - 24.0), bcol)
	_draw_outlined(c, Vector2(rx, ry + 262.0), "地形说明：" + String(WorldRegionsConst.BIOME_DESCS.get(world_biome, "")), 14, Color(0.74, 0.80, 0.74), HORIZONTAL_ALIGNMENT_LEFT, 510.0, 3)

	# 名称
	_draw_outlined(c, Vector2(rx, ry + 294.0), "区域名称", 15, Color(0.86, 0.88, 0.82), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	var nr := _world_name_rect()
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.10, 0.12, 0.11, 0.95)
	nsb.border_color = Color(1.0, 0.80, 0.36, 0.95) if world_name_editing else Color(0.85, 0.84, 0.76, 0.34)
	nsb.set_border_width_all(2 if world_name_editing else 1)
	nsb.set_corner_radius_all(6)
	c.draw_style_box(nsb, nr)
	var shown_name := world_name if world_name != "" else "（自动命名）"
	if world_name_editing:
		shown_name += "|"
	_draw_outlined(c, nr.position + Vector2(12.0, 30.0), shown_name, 19, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_LEFT, nr.size.x - 24.0, 3)

	# 生成 / 清空
	var cr := _world_create_rect()
	_world_btn(c, cr, "生成局部地图", _world_sel_valid(), false, Color(0.18, 0.34, 0.22))
	var clr := _world_clear_rect()
	_world_btn(c, clr, "清空选择", sel.size.x > 0, false)

	# 提示消息
	if world_msg_t > 0.0 and world_msg != "":
		_draw_outlined(c, Vector2(rx, ry + 426.0), world_msg, 13, Color(1.0, 0.80, 0.48), HORIZONTAL_ALIGNMENT_LEFT, 510.0, 3)

	# —— 右栏：② 直接点地图前往 ——
	_draw_outlined(c, Vector2(rx, ry + 472.0), "② 直接点地图前往", 21, Color(0.99, 0.92, 0.74), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	if world_ref != null:
		var cur_name := "营地·周边"
		if region_info.size() > 0:
			cur_name = String(region_info.get("name", "局部地图"))
		_draw_outlined(c, Vector2(rx, ry + 502.0), "当前所在：%s" % cur_name, 16, Color(1.0, 0.86, 0.50), HORIZONTAL_ALIGNMENT_LEFT, 510.0, 3)
		var tips := [
			"· 所有已划区域都摆在地图上：直接点区域块/图标即可前往",
			"· 金色边框标记当前所在区域；右上角小 × 删除（营地不可删）",
			"· 空白格子：点选或拖框圈新区域，再选地形生成",
		]
		for ti in tips.size():
			_draw_outlined(c, Vector2(rx, ry + 530.0 + float(ti) * 23.0), String(tips[ti]), 13, Color(0.80, 0.84, 0.78), HORIZONTAL_ALIGNMENT_LEFT, 510.0, 3)
		# 地形图例（图标 + 名称，2 行×3 列）
		_draw_outlined(c, Vector2(rx, ry + 610.0), "地形图例", 13, Color(0.68, 0.72, 0.66), HORIZONTAL_ALIGNMENT_LEFT, -1, 2)
		var legend_keys := ["camp", "wasteland", "woods", "town", "industrial", "river"]
		for li in legend_keys.size():
			var lk := String(legend_keys[li])
			var col := li % 3
			var row := int(li / 3)
			var lp := Vector2(rx + 6.0 + float(col) * 168.0, ry + 632.0 + float(row) * 24.0)
			_world_biome_icon(c, lk, lp + Vector2(9.0, 0.0), 8.0, WorldRegionsConst.BIOME_COLORS.get(lk, Color(0.7, 0.7, 0.7)).lightened(0.45))
			_draw_outlined(c, lp + Vector2(24.0, 5.0), String(WorldRegionsConst.BIOME_NAMES.get(lk, lk)), 12, Color(0.86, 0.88, 0.82), HORIZONTAL_ALIGNMENT_LEFT, -1, 2)
	else:
		_draw_outlined(c, Vector2(rx, ry + 478.0), "（世界地图数据尚未载入）", 15, Color(0.8, 0.6, 0.5))


func _draw_map_icon(c: Control, p: Vector2) -> void:
	# 折叠地图图标（三折页）
	var col := Color(0.92, 0.88, 0.74)
	var pts := [Vector2(-17, -10), Vector2(-6, -14), Vector2(6, -10), Vector2(17, -14), Vector2(17, 12), Vector2(6, 16), Vector2(-6, 12), Vector2(-17, 16)]
	for i in pts.size():
		pts[i] = p + (pts[i] as Vector2) * 0.86
	var line := PackedVector2Array()
	for q in pts:
		line.append(q)
	line.append(pts[0])
	c.draw_polyline(line, col, 2.2, true)
	c.draw_line(p + Vector2(-6, -12) * 0.86, p + Vector2(-6, 10) * 0.86, col, 2.0)
	c.draw_line(p + Vector2(6, -9) * 0.86, p + Vector2(6, 13) * 0.86, col, 2.0)
	c.draw_circle(p + Vector2(0.0, 1.0), 3.6, Color(0.96, 0.62, 0.28))


func _draw_region_minimap(c: Control) -> void:
	# 局部地图内：右上角小地图改画当前局部图（纯显示不可点）
	var pr := _map_panel_rect()
	var ir := _map_inner_rect()
	c.draw_style_box(_bg, pr)
	var biome := String(region_info.get("biome", "wasteland"))
	var gc: Color = WorldRegionsConst.BIOME_GROUND.get(biome, Color(0.72, 0.68, 0.60))
	c.draw_rect(ir, gc.darkened(0.38))
	var ww := float(region_info.get("w", 64.0))
	var hh := float(region_info.get("h", 64.0))
	# 保持比例画在方框内
	var sc := minf(ir.size.x / ww, ir.size.y / hh)
	var mw := ww * sc
	var mh := hh * sc
	var mr := Rect2(ir.position.x + (ir.size.x - mw) * 0.5, ir.position.y + (ir.size.y - mh) * 0.5, mw, mh)
	c.draw_rect(mr, gc.darkened(0.20))
	# 地形标记（树/石头/建筑/集装箱/木箱等）
	var marks: Array = region_info.get("marks", [])
	for mk in marks:
		var mp2: Vector2 = mk[0]
		var mc: Color = mk[1]
		var mr2 := clampf(float(mk[2]) * sc, 1.4, 7.0)
		var mpp := Vector2(mr.position.x + (mp2.x + ww * 0.5) * sc, mr.position.y + (mp2.y + hh * 0.5) * sc)
		c.draw_circle(mpp, mr2, Color(mc.r, mc.g, mc.b, 0.82))
	c.draw_rect(mr, Color(0.94, 0.90, 0.78, 0.55), false, 2.0)
	if biome == "river":
		var wh := maxf(9.0, hh * 0.30)
		var y_edge := mr.end.y - wh * sc
		c.draw_rect(Rect2(mr.position.x, y_edge, mr.size.x, mr.end.y - y_edge), Color(0.12, 0.30, 0.42, 0.95))
	# 出口门（南侧绿色三角）
	var ex: Vector2 = region_info.get("exit", Vector2(0.0, hh * 0.5 - 2.0))
	var ep := Vector2(mr.position.x + (ex.x + ww * 0.5) * sc, mr.position.y + (ex.y + hh * 0.5) * sc)
	c.draw_colored_polygon(PackedVector2Array([ep + Vector2(0.0, -5.0), ep + Vector2(4.5, 3.5), ep + Vector2(-4.5, 3.5)]), Color(0.52, 1.0, 0.62, 0.95))
	# 玩家点
	if player != null and is_instance_valid(player):
		var org: Vector2 = region_info.get("origin", Vector2(700.0, 700.0))
		var lp := Vector2(player.global_position.x - org.x, player.global_position.z - org.y)
		var pp := Vector2(mr.position.x + (lp.x + ww * 0.5) * sc, mr.position.y + (lp.y + hh * 0.5) * sc)
		c.draw_circle(pp, 5.0, Color(1.0, 0.96, 0.78, 0.95))
		c.draw_circle(pp, 2.6, Color(0.92, 0.34, 0.24, 1.0))
	# 指北 N
	_draw_outlined(c, Vector2(ir.end.x - 24.0, ir.position.y + 28.0), "N", 15, Color(0.92, 0.92, 0.86, 0.85), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	# 底部区域名
	var nm := String(region_info.get("name", "局部地图"))
	_draw_outlined(c, Vector2(pr.position.x + 4.0, pr.end.y - 8.0), nm, 15, Color(0.98, 0.95, 0.86), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 3)
