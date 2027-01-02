extends RefCounted
# v0.79 工作台制作数据（从 2D 版《废土孤影》station 系统搬来，按《明日之后》工作台口径改 3D 物资）
# 结构照 2D：设施 INFO(name / up_cost) + 分台配方 RECIPES({id,title,out/cost,time,req,desc})
# v0.79：按类型严格分台（每台只做自己这一类，不再混装）——
#   装备制作台 gear  = 武器 · 工具
#   弹药工作台 ammo  = 各类弹药
#   医药台     medic = 医药 · 绷带
#   修理台     repair= 保养 · 大修近战
# 制作口径（明日之后）：配方排进设施制作队列（最多 6 单 / 每单可排 1~N 份，排单当场扣料），
# 队头按份走时间，做完一份出一份进背包；Lv.2 解锁 req=2 的配方并让整台提速 25%。

const MAX_QUEUE := 6
const MAX_LEVEL := 2
const LV2_SPEED := 0.75
const MAX_K := 10

const ORDER := ["gear", "ammo", "medic", "repair"]

const INFO := {
	"gear": {
		"name": "装备制作台", "short": "装备台", "prompt": "装备台",
		"flavor": "武器 · 工具",
		"up_cost": {"parts": 6, "wood": 6},
		"desc": "打制武器和采集工具：石斧 / 石镐 / 撬棍 / 工兵铲 / 火把，升到 Lv.2 解锁柴刀",
	},
	"ammo": {
		"name": "弹药工作台", "short": "弹药台", "prompt": "弹药台",
		"flavor": "弹药",
		"up_cost": {"parts": 5, "stone": 4},
		"desc": "压装各类备弹：猎枪弹 / 步枪弹 / 手枪弹 / UZI 弹，升到 Lv.2 解锁高装药步枪弹",
	},
	"medic": {
		"name": "医药台", "short": "医药台", "prompt": "医药台",
		"flavor": "医药 · 绷带",
		"up_cost": {"cloth": 8, "wood": 4},
		"desc": "洗净卷好绷带：普通绷带，升到 Lv.2 解锁精制绷带 ×2",
	},
	"repair": {
		"name": "修理台", "short": "修理台", "prompt": "修理台",
		"flavor": "保养 · 大修近战",
		"up_cost": {"parts": 6, "stone": 4},
		"desc": "保养手上近战回满耐久，升到 Lv.2 解锁大修全部近战",
	},
}

const RECIPES := {
	"gear": [
		{"id": "g_axe", "title": "石斧", "out_tool": "stone_axe", "cost": {"wood": 3, "stone": 2}, "time": 1.6, "req": 1, "desc": "伐木 ×1.6 · 2 刀倒树"},
		{"id": "g_pick", "title": "石镐", "out_tool": "stone_pickaxe", "cost": {"wood": 3, "stone": 3}, "time": 1.6, "req": 1, "desc": "挖矿 ×1.5 · 3 镐碎矿"},
		{"id": "g_crowbar", "title": "撬棍", "out_tool": "crowbar", "cost": {"parts": 4}, "time": 2.2, "req": 1, "desc": "46 高伤近战 · 耐久 100"},
		{"id": "g_shovel", "title": "工兵铲", "out_tool": "shovel", "cost": {"wood": 2, "parts": 3}, "time": 2.2, "req": 1, "desc": "56 重击 · 擅长挖掘"},
		{"id": "g_torch", "title": "火把", "out_tool": "torch", "cost": {"wood": 2, "cloth": 2}, "time": 1.4, "req": 1, "desc": "照明 + 点燃灼烧 3 秒"},
		{"id": "g_machete", "title": "柴刀", "out_tool": "machete", "cost": {"wood": 2, "parts": 5}, "time": 3.0, "req": 2, "desc": "34 快斩 · Lv.2 解锁"},
	],
	"ammo": [
		{"id": "a_shells", "title": "猎枪弹 ×4", "ammo": {"shotgun": 4}, "cost": {"parts": 3}, "time": 1.5, "req": 1, "desc": "土制猎枪备弹"},
		{"id": "a_rifle", "title": "步枪弹 ×20", "ammo": {"rifle": 20}, "cost": {"parts": 3}, "time": 1.5, "req": 1, "desc": "步枪备弹补给"},
		{"id": "a_pistol", "title": "手枪弹 ×12", "ammo": {"pistol": 12}, "cost": {"parts": 2}, "time": 1.2, "req": 1, "desc": "手枪备弹补给"},
		{"id": "a_uzi", "title": "UZI 弹 ×32", "ammo": {"uzi": 32}, "cost": {"parts": 3}, "time": 1.5, "req": 1, "desc": "冲锋枪弹匣补给"},
		{"id": "a_rifle_hv", "title": "高装药步枪弹 ×30", "ammo": {"rifle": 30}, "cost": {"parts": 5, "stone": 2}, "time": 2.2, "req": 2, "desc": "多装一撮火药 · 一次出 30 发 · Lv.2 解锁"},
	],
	"medic": [
		{"id": "m_bandage", "title": "绷带 ×1", "out_kind": "bandage", "n": 1, "cost": {"cloth": 2}, "time": 1.0, "req": 1, "desc": "3.0s 恢复 40 生命"},
		{"id": "m_hbandage", "title": "精制绷带 ×2", "out_kind": "bandage", "n": 2, "cost": {"cloth": 3, "parts": 1}, "time": 2.4, "req": 2, "desc": "加固消毒 · 一次出 2 卷 · Lv.2 解锁"},
	],
	"repair": [
		{"id": "r_cur", "title": "保养当前近战", "repair_current": true, "cost": {"parts": 2}, "time": 1.2, "req": 1, "desc": "手上那把近战耐久回满"},
		{"id": "r_all", "title": "大修全部近战", "repair_all": true, "cost": {"parts": 4, "stone": 2}, "time": 2.6, "req": 2, "desc": "所有已拥有近战耐久回满 · Lv.2 解锁"},
	],
}

static func recipes_of(kind: String) -> Array:
	return RECIPES.get(kind, [])

static func info(kind: String) -> Dictionary:
	return INFO.get(kind, {})

static func recipe_icon(rec: Dictionary) -> String:
	if String(rec.get("out_tool", "")) != "":
		return String(rec["out_tool"])
	if String(rec.get("out_kind", "")) != "":
		return String(rec["out_kind"])
	if rec.get("ammo") is Dictionary:
		for ak in rec["ammo"].keys():
			return String(ak)
	if bool(rec.get("repair_current", false)):
		return "machete"
	if bool(rec.get("repair_all", false)):
		return "crowbar"
	return "parts"

# 配方归类（供分台校验：每台只放自己那一类的配方）
static func recipe_class(rec: Dictionary) -> String:
	if String(rec.get("out_tool", "")) != "":
		return "gear"
	if rec.get("ammo") is Dictionary:
		return "ammo"
	if String(rec.get("out_kind", "")) == "bandage":
		return "medic"
	if bool(rec.get("repair_current", false)) or bool(rec.get("repair_all", false)):
		return "repair"
	return "?"

static func cost_text(cost: Dictionary) -> String:
	var short_map := {"wood": "木板", "stone": "石头", "cloth": "布料", "parts": "零件", "crystal": "晶体"}
	var parts := PackedStringArray()
	for ck in cost.keys():
		parts.append("%s×%d" % [String(short_map.get(ck, ck)), int(cost[ck])])
	return " + ".join(parts)
