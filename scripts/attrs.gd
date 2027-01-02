extends RefCounted
## v0.76：人物属性总表（从 2D 像素版《废土孤影》ApocalypseDemo 的 attrs.gd 搬过来）
## 只收人物自身属性，作为装备 / 武器 / 食物词条的数值词库，不做加点
## 每条：id（player.get_attr 用）、name（子项名）、fmt（int / f0 / f1 / f2 / pct / x2 / text）、
##       desc（面板里「管什么」的短说明）、on（3D 版是否已接入实际机制；false 在面板显示「—」）。
## 表格结构与 2D 版《人物属性总表 v6》一一对应：8 大类 → 属性（group）→ 子项。

const CATS := [
	{"id": "survival", "name": "生存", "groups": [
		{"name": "精力", "rows": [
			{"id": "stamina_max", "name": "上限", "fmt": "int", "desc": "能连续跑多久", "on": false},
			{"id": "stamina_regen", "name": "恢复速度", "fmt": "f1", "unit": "/秒", "desc": "停跑后每秒回复", "on": false},
			{"id": "stamina_delay", "name": "恢复延迟", "fmt": "f1", "unit": "秒", "desc": "停跑多久开始回", "on": false},
			{"id": "stamina_cost", "name": "消耗速度", "fmt": "x2", "desc": "跑步耗精力快慢", "on": false},
		]},
		{"name": "生命", "rows": [
			{"id": "hp_max", "name": "上限", "fmt": "int", "desc": "能扛多少伤害", "on": true},
			{"id": "hp_regen_out", "name": "脱战恢复", "fmt": "f1", "unit": "/秒", "desc": "没挨打时回血", "on": false},
			{"id": "hp_regen_combat", "name": "战斗恢复", "fmt": "f1", "unit": "/秒", "desc": "战斗中每秒回血", "on": false},
		]},
		{"name": "饱食", "rows": [
			{"id": "hunger_max", "name": "上限", "fmt": "int", "desc": "一顿最多装多少", "on": false},
			{"id": "hunger_decay", "name": "消耗速度", "fmt": "f2", "unit": "/秒", "desc": "饿得快不快", "on": false},
			{"id": "starve_dps", "name": "饥饿掉血", "fmt": "f1", "unit": "/秒", "desc": "饿到0每秒掉血", "on": false},
		]},
		{"name": "健康", "rows": [
			{"id": "health_max", "name": "上限", "fmt": "int", "desc": "健康值最多多少", "on": false},
			{"id": "health_regen", "name": "自然恢复", "fmt": "f2", "unit": "/秒", "desc": "饱食够时回健康", "on": false},
			{"id": "hurt_health_loss", "name": "受伤掉健康", "fmt": "f2", "desc": "每点伤掉多少健康", "on": false},
		]},
		{"name": "背包容量", "rows": [
			{"id": "bag_slots", "name": "格子数", "fmt": "int", "unit": "类", "desc": "物资可堆叠种类", "on": true},
		]},
	]},
	{"id": "combat", "name": "战斗", "groups": [
		{"name": "攻击", "rows": [
			{"id": "melee_atk", "name": "近战攻击", "fmt": "text", "desc": "各近战基础伤害", "on": true},
			{"id": "ranged_atk", "name": "远程攻击", "fmt": "text", "desc": "各枪械基础伤害", "on": true},
			{"id": "crit_rate", "name": "暴击率", "fmt": "pct", "desc": "出暴击的概率", "on": false},
			{"id": "crit_dmg", "name": "暴击伤害", "fmt": "pct", "desc": "暴击多打多少", "on": false},
			{"id": "part_dmg", "name": "部位伤害", "fmt": "pct", "desc": "打弱点的额外伤害", "on": false},
			{"id": "armor_pen", "name": "破甲", "fmt": "pct", "desc": "无视护甲硬壳", "on": false},
			{"id": "knockback", "name": "击退力", "fmt": "int", "desc": "打退多远", "on": false},
		]},
		{"name": "防御", "rows": [
			{"id": "def_melee", "name": "近战减伤", "fmt": "pct", "desc": "被抓咬撞减伤", "on": false},
			{"id": "def_ranged", "name": "远程减伤", "fmt": "pct", "desc": "被远程打中减伤", "on": false},
			{"id": "def_explode", "name": "爆炸喷溅抗性", "fmt": "pct", "desc": "爆炸喷吐自爆减伤", "on": false},
			{"id": "def_burn", "name": "燃烧腐蚀抗性", "fmt": "pct", "desc": "持续伤害减免", "on": false},
			{"id": "def_control", "name": "控制抗性", "fmt": "pct", "desc": "减速击退硬直减免", "on": false},
			{"id": "hit_stun_res", "name": "受击硬直", "fmt": "x2", "desc": "被打僵多久倍率", "on": false},
		]},
		{"name": "误导", "rows": [
			{"id": "mislead", "name": "敌方脱靶率", "fmt": "pct", "desc": "敌人打偏概率", "on": false},
		]},
		{"name": "格挡", "rows": [
			{"id": "block_reduce", "name": "减伤率", "fmt": "pct", "desc": "挡掉多少伤害", "on": false},
			{"id": "block_stamina", "name": "精力消耗", "fmt": "x2", "desc": "每挡耗多少精力", "on": false},
			{"id": "block_dur", "name": "耐久消耗", "fmt": "x2", "desc": "每挡掉多少耐久", "on": false},
			{"id": "block_window", "name": "完美窗口", "fmt": "f2", "unit": "秒", "desc": "掐点挡判定期", "on": false},
		]},
		{"name": "闪避", "rows": [
			{"id": "dodge_rate", "name": "触发率", "fmt": "pct", "desc": "主动闪开概率", "on": false},
			{"id": "dodge_cd", "name": "冷却", "fmt": "f1", "unit": "秒", "desc": "两次闪避间隔", "on": false},
			{"id": "dodge_iframe", "name": "无敌帧", "fmt": "f2", "unit": "秒", "desc": "闪避无敌时长", "on": false},
			{"id": "dodge_stamina", "name": "精力消耗", "fmt": "x2", "desc": "闪一次耗多少精力", "on": false},
		]},
	]},
	{"id": "shoot", "name": "射击", "groups": [
		{"name": "精准", "rows": [
			{"id": "accuracy", "name": "命中率", "fmt": "pct", "desc": "打不打得中", "on": false},
			{"id": "weakspot", "name": "弱点范围", "fmt": "pct", "desc": "爆头判定区大小", "on": false},
		]},
		{"name": "射速", "rows": [
			{"id": "fire_rate", "name": "射速", "fmt": "x2", "desc": "连发开火间隔倍率", "on": true},
		]},
		{"name": "换弹速度", "rows": [
			{"id": "reload_speed", "name": "换弹速度", "fmt": "x2", "desc": "枪械换弹 / 装填速度", "on": true},
		]},
		{"name": "操控", "rows": [
			{"id": "recoil", "name": "后坐力恢复", "fmt": "pct", "desc": "连射多久回正", "on": false},
		]},
		{"name": "耐久", "rows": [
			{"id": "gun_dur_loss", "name": "耐久损耗", "fmt": "x2", "desc": "掉1点要打几下", "on": false},
			{"id": "jam_rate", "name": "故障率", "fmt": "pct", "desc": "卡壳哑火概率", "on": false},
		]},
	]},
	{"id": "melee", "name": "近战", "groups": [
		{"name": "近战", "rows": [
			{"id": "atk_speed", "name": "攻击速度", "fmt": "x2", "desc": "挥砍快慢倍率", "on": true},
			{"id": "charge_speed", "name": "蓄力速度", "fmt": "x2", "desc": "蓄满要多久", "on": false},
			{"id": "reach_max", "name": "攻击距离", "fmt": "f1", "unit": "m", "desc": "柴刀能劈多远", "on": true},
			{"id": "arc_deg", "name": "挥砍角度", "fmt": "int", "unit": "°", "desc": "扇形张角", "on": true},
			{"id": "charge_move", "name": "蓄力时移速", "fmt": "x2", "desc": "蓄力时走多快", "on": false},
			{"id": "recover", "name": "出手后摇", "fmt": "f2", "unit": "秒", "desc": "挥完后的硬直", "on": true},
			{"id": "melee_dur_loss", "name": "近战耐久", "fmt": "x2", "desc": "每命中1次掉耐久", "on": true},
		]},
	]},
	{"id": "gather", "name": "采集", "groups": [
		{"name": "采集", "rows": [
			{"id": "gather_yield", "name": "主资源爆率", "fmt": "pct", "desc": "保底外多爆一份机会", "on": true},
			{"id": "rare_drop", "name": "副资源爆率", "fmt": "pct", "desc": "矿石多爆稀有矿概率", "on": true},
			{"id": "gather_speed", "name": "采集速度", "fmt": "x2", "desc": "单记周期倍率", "on": true},
			{"id": "gather_stamina", "name": "采集精力", "fmt": "x2", "desc": "每下耗多少精力", "on": false},
			{"id": "tool_dur_loss", "name": "工具耐久", "fmt": "x2", "desc": "每命中1次磨损", "on": true},
			{"id": "loot_speed", "name": "搜刮速度", "fmt": "x2", "desc": "补给箱搜刮快慢", "on": true},
		]},
	]},
	{"id": "mobility", "name": "机动", "groups": [
		{"name": "移动", "rows": [
			{"id": "move_speed", "name": "移动速度", "fmt": "f1", "unit": "m/s", "desc": "平时走多快", "on": true},
			{"id": "sprint_speed", "name": "冲刺速度", "fmt": "x2", "desc": "奔跑是走路的几倍", "on": true},
			{"id": "sprint_cost", "name": "冲刺精力", "fmt": "x2", "desc": "冲一次耗多少精力", "on": false},
		]},
	]},
	{"id": "stealth", "name": "隐蔽", "groups": [
		{"name": "隐蔽", "rows": [
			{"id": "noise_coef", "name": "噪音系数", "fmt": "x2", "desc": "干活声音多大", "on": false},
			{"id": "detect_dist", "name": "察觉距离", "fmt": "x2", "desc": "蹲伏被丧尸发现倍率", "on": true},
		]},
	]},
	{"id": "env", "name": "环境", "groups": [
		{"name": "环境", "rows": [
			{"id": "fog_resist", "name": "雾症抗性", "fmt": "pct", "desc": "雾里攒雾症慢多少（% 减）", "on": true},
			{"id": "fog_relief", "name": "雾症缓解", "fmt": "pct", "desc": "火边/家园外雾症消得快多少", "on": true},
			{"id": "cold_res", "name": "寒冷抗性", "fmt": "pct", "desc": "夜晚雨天抗性", "on": false},
			{"id": "wet_res", "name": "潮湿抗性", "fmt": "pct", "desc": "雨天潮湿抗性", "on": false},
			{"id": "food_poison", "name": "中毒抗性", "fmt": "pct", "desc": "吃坏东西风险", "on": false},
		]},
	]},
]

const ROWS_PER_PAGE := 8


## 某大类里的全部子项（按显示顺序，带 group 名）
static func rows_of(cat_idx: int) -> Array:
	var out: Array = []
	if cat_idx < 0 or cat_idx >= CATS.size():
		return out
	for g in (CATS[cat_idx]["groups"] as Array):
		for r in (g["rows"] as Array):
			var d: Dictionary = (r as Dictionary).duplicate()
			d["group"] = String(g["name"])
			out.append(d)
	return out


static func page_count(cat_idx: int) -> int:
	return maxi(1, int(ceil(float(rows_of(cat_idx).size()) / float(ROWS_PER_PAGE))))


## 全表所有子项 id（验收/词条校验用）
static func all_ids() -> Array:
	var out: Array = []
	for ci in CATS.size():
		for r in rows_of(ci):
			out.append(String(r["id"]))
	return out


## 面板里某个子项的显示文本（"int" 等走数值，"text" 走玩家 attr_text）
static func value_text(pl, row: Dictionary) -> String:
	if pl == null:
		return "?"
	var fmt := String(row.get("fmt", "int"))
	if fmt == "text":
		return String(pl.attr_text(String(row["id"])))
	if not bool(row.get("on", true)):
		return "—"
	var v: float = float(pl.get_attr(String(row["id"])))
	var unit := String(row.get("unit", ""))
	match fmt:
		"int": return "%d%s" % [int(round(v)), unit]
		"f0": return "%d%s" % [int(round(v)), unit]
		"f1": return "%.1f%s" % [v, unit]
		"f2": return "%.2f%s" % [v, unit]
		"pct": return "%d%%" % int(round(v))
		"x2": return "×%.2f" % v
	return str(v)
