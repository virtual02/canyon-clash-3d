class_name Data
## 全部静态数值与地图数据（设计书第 5、7、8、9、10 节的可执行版本）。

# ============================================================ 常量与地图

const BLUE := 0
const RED := 1
const NEUTRAL := -1

const WORLD := 6000.0
const FOUNTAIN := [Vector2(760, 5240), Vector2(5240, 760)]
const CRYSTAL_POS := [Vector2(1200, 4800), Vector2(4800, 1200)]
const FOUNTAIN_R := 300.0
const BASE_R := 430.0
const LANE_HALF := 130.0
const RIVER_HALF := 160.0
const JUNGLE_HALF := 85.0

const TEAM_COLORS := [Color(0.23, 0.83, 1.0), Color(1.0, 0.35, 0.48)]
const GOLD_COLOR := Color(0.97, 0.84, 0.47)
const HEAL_COLOR := Color(0.49, 0.97, 0.77)
const NEUTRAL_COLOR := Color(0.78, 0.64, 0.29)

# 三条物理兵线（蓝方出发方向；红方走反方向）。0=左+上边线，1=对角中路，2=下+右边线
const LANES := [
	[Vector2(760, 5240), Vector2(700, 4600), Vector2(700, 700), Vector2(5240, 760)],
	[Vector2(760, 5240), Vector2(5240, 760)],
	[Vector2(760, 5240), Vector2(5300, 5300), Vector2(5240, 760)],
]

# 河道（副对角线）
const RIVER := [Vector2(700, 700), Vector2(5300, 5300)]

# 野区走廊（左上三角区；右下三角区由 180° 点对称自动生成）
const JUNGLE_SEGS := [
	[Vector2(700, 3100), Vector2(1900, 2600)],
	[Vector2(1900, 2600), Vector2(2900, 2200)],
	[Vector2(2900, 2200), Vector2(2900, 3160)],
	[Vector2(1900, 2600), Vector2(1150, 1750)],
	[Vector2(1150, 1750), Vector2(920, 820)],
	[Vector2(1900, 2600), Vector2(2100, 2100)],
	[Vector2(3700, 2300), Vector2(3400, 1800)],
	[Vector2(3400, 1800), Vector2(4400, 1300)],
	[Vector2(4400, 1300), Vector2(4400, 800)],
	[Vector2(3400, 1800), Vector2(2750, 1350)],
	[Vector2(2750, 1350), Vector2(2750, 800)],
	[Vector2(700, 3450), Vector2(1350, 3450)],
	[Vector2(1350, 3450), Vector2(1900, 4100)],
	[Vector2(1350, 3450), Vector2(1900, 2600)],
]

# 草丛（中心 + 尺寸）
const GRASS := [
	{"pos": Vector2(2900, 2200), "size": Vector2(220, 160)},
	{"pos": Vector2(3100, 3800), "size": Vector2(220, 160)},
	{"pos": Vector2(1350, 3450), "size": Vector2(200, 150)},
	{"pos": Vector2(4650, 2550), "size": Vector2(200, 150)},
	{"pos": Vector2(3250, 4650), "size": Vector2(200, 150)},
	{"pos": Vector2(2750, 1350), "size": Vector2(200, 150)},
]

# 野怪营地（kind: blue_buff / red_buff / small）
const CAMPS := [
	{"pos": Vector2(1900, 2600), "kind": "blue_buff"},
	{"pos": Vector2(2600, 4200), "kind": "red_buff"},
	{"pos": Vector2(1150, 1750), "kind": "small"},
	{"pos": Vector2(1600, 4700), "kind": "small"},
	{"pos": Vector2(4100, 3400), "kind": "blue_buff"},
	{"pos": Vector2(3400, 1800), "kind": "red_buff"},
	{"pos": Vector2(4850, 4250), "kind": "small"},
	{"pos": Vector2(4400, 1300), "kind": "small"},
]

# Boss（河道）
const BOSSES := [
	{"pos": Vector2(2100, 2100), "kind": "overlord", "name": "主宰", "first": 480.0, "respawn": 180.0},
	{"pos": Vector2(3900, 3900), "kind": "tyrant", "name": "暴君", "first": 240.0, "respawn": 150.0},
]

# 防御塔：lane 为物理兵线编号，tier 0=内塔 1=外塔
const TOWERS := [
	{"team": 0, "lane": 0, "tier": 0, "pos": Vector2(700, 3850)},
	{"team": 0, "lane": 0, "tier": 1, "pos": Vector2(700, 2650)},
	{"team": 0, "lane": 1, "tier": 0, "pos": Vector2(1550, 4450)},
	{"team": 0, "lane": 1, "tier": 1, "pos": Vector2(2260, 3740)},
	{"team": 0, "lane": 2, "tier": 0, "pos": Vector2(2150, 5300)},
	{"team": 0, "lane": 2, "tier": 1, "pos": Vector2(3350, 5300)},
	{"team": 1, "lane": 0, "tier": 0, "pos": Vector2(3850, 700)},
	{"team": 1, "lane": 0, "tier": 1, "pos": Vector2(2650, 700)},
	{"team": 1, "lane": 1, "tier": 0, "pos": Vector2(4450, 1550)},
	{"team": 1, "lane": 1, "tier": 1, "pos": Vector2(3740, 2260)},
	{"team": 1, "lane": 2, "tier": 0, "pos": Vector2(5300, 2150)},
	{"team": 1, "lane": 2, "tier": 1, "pos": Vector2(5300, 3350)},
]

# ============================================================ 小兵 / 建筑 / 野怪

const MINIONS := {
	"melee": {"name": "近战兵", "hp": 550.0, "atk": 26.0, "interval": 1.0, "range": 100.0, "ms": 200.0, "gold": 32, "xp": 62.0, "radius": 11.0, "melee": true},
	"ranged": {"name": "远程兵", "hp": 420.0, "atk": 34.0, "interval": 1.2, "range": 300.0, "ms": 200.0, "gold": 27, "xp": 48.0, "radius": 11.0, "melee": false},
	"cannon": {"name": "炮车", "hp": 1250.0, "atk": 55.0, "interval": 1.5, "range": 350.0, "ms": 180.0, "gold": 58, "xp": 92.0, "radius": 16.0, "melee": false},
	"super": {"name": "超级兵", "hp": 2200.0, "atk": 80.0, "interval": 1.2, "range": 120.0, "ms": 210.0, "gold": 45, "xp": 110.0, "radius": 15.0, "melee": true},
}

const TOWER_STATS := {
	"hp": [5000.0, 6000.0], "atk": [400.0, 450.0], "armor": 180.0, "interval": 1.2, "range": 700.0, "radius": 40.0, "gold": [250, 300], "xp": 80.0,
}

const CRYSTAL_STATS := {"hp": 9000.0, "atk": 500.0, "armor": 200.0, "mr": 200.0, "interval": 1.5, "range": 800.0, "radius": 48.0}

const MONSTERS := {
	"blue_buff": {"name": "蓝 BUFF", "hp": 2200.0, "atk": 60.0, "armor": 40.0, "interval": 1.2, "range": 200.0, "gold": 85, "xp": 90.0, "radius": 24.0, "respawn": 90.0},
	"red_buff": {"name": "红 BUFF", "hp": 2200.0, "atk": 70.0, "armor": 40.0, "interval": 1.2, "range": 200.0, "gold": 85, "xp": 90.0, "radius": 24.0, "respawn": 90.0},
	"small": {"name": "小野", "hp": 1100.0, "atk": 45.0, "armor": 20.0, "interval": 1.2, "range": 200.0, "gold": 45, "xp": 55.0, "radius": 20.0, "respawn": 70.0},
	"tyrant": {"name": "暴君", "hp": 8000.0, "atk": 180.0, "armor": 80.0, "interval": 1.4, "range": 320.0, "gold": 200, "xp": 300.0, "radius": 45.0},
	"overlord": {"name": "主宰", "hp": 12000.0, "atk": 220.0, "armor": 100.0, "interval": 1.4, "range": 320.0, "gold": 250, "xp": 320.0, "radius": 45.0},
}

# ============================================================ 英雄

const HERO_ORDER := ["tiebi", "yanshuang", "lingyu", "wuhen", "xi"]

# lane: 蓝方分路（0 上 / 1 中 / 2 下 / -1 打野）；红方按 2 - lane 镜像
const HEROES := {
	"tiebi": {
		"name": "铁壁", "role": "坦克", "lane": 0, "melee": true, "range": 130.0, "interval": 0.80,
		"color": Color(0.62, 0.74, 1.0), "summoner": "flash",
		"hp": 1150.0, "hp_g": 195.0, "atk": 58.0, "atk_g": 3.8, "armor": 42.0, "armor_g": 11.0,
		"mr": 32.0, "mr_g": 6.0, "ms": 340.0, "mp": 420.0, "mp_g": 70.0,
		"build": ["swift_boots", "honor", "thorn", "blood", "axe", "revive"],
		"tag": "前排开团 · 盾反",
	},
	"yanshuang": {
		"name": "炎霜", "role": "法师", "lane": 1, "melee": false, "range": 550.0, "interval": 0.75,
		"color": Color(1.0, 0.58, 0.28), "summoner": "flash",
		"hp": 820.0, "hp_g": 125.0, "atk": 52.0, "atk_g": 3.2, "armor": 24.0, "armor_g": 6.5,
		"mr": 30.0, "mr_g": 5.0, "ms": 350.0, "mp": 480.0, "mp_g": 80.0,
		"build": ["swift_boots", "hat", "staff", "nightmare", "blood", "revive"],
		"tag": "远程消耗 · 控场",
	},
	"lingyu": {
		"name": "翎羽", "role": "射手", "lane": 2, "melee": false, "range": 560.0, "interval": 0.75,
		"color": Color(0.48, 0.95, 0.68), "summoner": "flash",
		"hp": 860.0, "hp_g": 115.0, "atk": 72.0, "atk_g": 6.2, "armor": 20.0, "armor_g": 6.0,
		"mr": 24.0, "mr_g": 4.0, "ms": 355.0, "mp": 420.0, "mp_g": 70.0,
		"build": ["swift_boots", "dawn", "infinity", "edge", "axe", "revive"],
		"tag": "持续输出 · 推进",
	},
	"wuhen": {
		"name": "无痕", "role": "刺客", "lane": -1, "melee": true, "range": 130.0, "interval": 0.80,
		"color": Color(0.78, 0.58, 1.0), "summoner": "smite",
		"hp": 930.0, "hp_g": 140.0, "atk": 78.0, "atk_g": 6.8, "armor": 26.0, "armor_g": 7.0,
		"mr": 26.0, "mr_g": 4.5, "ms": 368.0, "mp": 420.0, "mp_g": 70.0,
		"build": ["swift_boots", "axe", "edge", "infinity", "dawn", "revive"],
		"tag": "野区节奏 · 切后排",
	},
	"xi": {
		"name": "曦", "role": "辅助", "lane": 2, "melee": false, "range": 500.0, "interval": 0.75,
		"color": Color(1.0, 0.86, 0.52), "summoner": "heal",
		"hp": 900.0, "hp_g": 135.0, "atk": 48.0, "atk_g": 3.0, "armor": 22.0, "armor_g": 6.5,
		"mr": 28.0, "mr_g": 5.5, "ms": 348.0, "mp": 460.0, "mp_g": 75.0,
		"build": ["swift_boots", "honor", "blood", "nightmare", "hat", "revive"],
		"tag": "治疗护盾 · 保人",
	},
}

# 每级自动加点顺序（下标 = 英雄等级 - 1）：1/2/3 分别对应 1 技能 / 2 技能 / 大招
const SKILL_ORDER := [0, 1, 0, 2, 0, 1, 0, 2, 0, 1, 0, 2, 1, 1, 1]
const SKILL_MAX := [6, 6, 3]
const SKILL_UNLOCK := [[1, 3, 5, 7, 9, 11], [1, 3, 5, 7, 9, 11], [4, 8, 12]]
const SKILL_KEYS := ["J", "K", "L"]
const SUMMONER_KEYS := ["D"]

# 技能表：cd = 各技能等级冷却；base + per × 技能等级 + ap × 法强
const SKILLS := {
	"tiebi": {
		"passive": {"name": "磐石", "desc": "每损失 10% 生命，获得 3% 减伤（最多 30%）。"},
		"s1": {"name": "盾击", "type": "dash_stun", "cd": [7.0, 6.6, 6.2, 5.8, 5.4, 5.0], "mana": 55.0, "base": 150.0, "per": 30.0, "ap": 0.0, "range": 220.0, "radius": 120.0, "stun": 0.8,
			"desc": "向前冲 220，眩晕 120 范围内敌人 0.8s，造成 150+30×技能等级 物理伤害。"},
		"s2": {"name": "铁壁", "type": "shield_reflect", "cd": [13.0, 12.5, 12.0, 11.5, 11.0, 10.5], "mana": 70.0, "base": 300.0, "per": 80.0, "ap": 0.2, "dur": 3.0,
			"desc": "获得 300+80×技能等级 护盾 3s，护盾期间反弹 20% 近战伤害。"},
		"ult": {"name": "不动如山", "type": "aoe_taunt", "cd": [60.0, 50.0, 40.0], "mana": 120.0, "base": 200.0, "per": 60.0, "ap": 0.1, "radius": 250.0, "dur": 3.0, "dr": 0.5, "taunt": 1.0,
			"desc": "3s 内减伤 50%，立刻嘲讽 250 范围敌人 1s；结束时造成 200+60×技能等级 法术伤害。"},
	},
	"yanshuang": {
		"passive": {"name": "灼烧", "desc": "技能命中叠 1 层灼烧，3 层爆炸造成 60+15×英雄等级 法术伤害。"},
		"s1": {"name": "火球", "type": "linear", "cd": [4.5, 4.2, 3.9, 3.6, 3.3, 3.0], "mana": 50.0, "base": 220.0, "per": 55.0, "ap": 0.35, "range": 900.0, "speed": 1100.0, "radius": 42.0, "slow": 0.25, "slow_dur": 1.5,
			"desc": "直线 900 火球，造成 220+55×技能等级 法术伤害并减速 25% / 1.5s。"},
		"s2": {"name": "火墙", "type": "wall", "cd": [10.0, 9.6, 9.2, 8.8, 8.4, 8.0], "mana": 80.0, "base": 90.0, "per": 22.0, "ap": 0.08, "range": 500.0, "length": 600.0, "thick": 220.0, "dur": 3.0, "slow": 0.30,
			"desc": "生成 220×600 火墙 3s，每秒 90+22×技能等级 法术伤害并减速 30%。"},
		"ult": {"name": "陨星", "type": "meteor", "cd": [55.0, 45.0, 35.0], "mana": 130.0, "base": 550.0, "per": 140.0, "ap": 0.5, "range": 650.0, "radius": 320.0, "delay": 1.0,
			"desc": "1.0s 预警后 320 范围落下，550+140×技能等级 法术伤害，中心 30% 区域 +30%。"},
	},
	"lingyu": {
		"passive": {"name": "连射", "desc": "连续攻击同一目标每次 +5% 攻速（最多 6 层），切换目标清零。"},
		"s1": {"name": "穿云箭", "type": "pierce", "cd": [6.0, 5.7, 5.4, 5.1, 4.8, 4.5], "mana": 45.0, "base": 200.0, "per": 45.0, "ap": 0.0, "range": 1000.0, "speed": 1600.0, "radius": 36.0, "falloff": 0.15,
			"desc": "直线穿透 1000，200+45×技能等级 物理伤害，每多穿一个目标伤害 −15%。"},
		"s2": {"name": "疾风步", "type": "haste", "cd": [11.0, 10.6, 10.2, 9.8, 9.4, 9.0], "mana": 60.0, "dur": 1.5, "speed": 0.35, "true_pct": 0.03, "cap": 150.0,
			"desc": "1.5s 移速 +35%，普攻附带目标 3% 最大生命真实伤害（单次上限 150）。"},
		"ult": {"name": "鹰眼", "type": "buff_self", "cd": [50.0, 42.0, 34.0], "mana": 100.0, "dur": 8.0, "range_add": 150.0, "aspd": 0.5, "crit": 0.2,
			"desc": "8s 内射程 +150、攻速 +50%、暴击率 +20%。"},
	},
	"wuhen": {
		"passive": {"name": "暗影", "desc": "从目标背后 120° 扇区攻击 +25% 伤害；击杀英雄回复 15% 最大生命。"},
		"s1": {"name": "影袭", "type": "dash_strike", "cd": [5.5, 5.2, 4.9, 4.6, 4.3, 4.0], "mana": 40.0, "base": 180.0, "per": 40.0, "ap": 0.0, "range": 320.0, "dash": 320.0, "bonus": 0.3,
			"desc": "向目标突进 320，180+40×技能等级 物理伤害，命中后 1.5s 内下次普攻 +30%。"},
		"s2": {"name": "隐匿", "type": "stealth", "cd": [13.0, 12.4, 11.8, 11.2, 10.6, 10.0], "mana": 65.0, "dur": 3.0, "speed": 0.20, "bonus": 0.5,
			"desc": "隐身 3s、移速 +20%，破隐一击 +50% 伤害。"},
		"ult": {"name": "斩杀", "type": "execute", "cd": [55.0, 45.0, 35.0], "mana": 110.0, "base": 350.0, "per": 90.0, "ap": 0.0, "range": 260.0,
			"desc": "对 260 内目标造成 350+90×技能等级 物理伤害；目标生命 <30% 时转为真实伤害并 +50%。"},
	},
	"xi": {
		"passive": {"name": "圣愈", "desc": "治疗与护盾效果 +20%；对生命 <40% 的友军再 +15%。"},
		"s1": {"name": "治疗波", "type": "heal", "cd": [9.0, 8.6, 8.2, 7.8, 7.4, 7.0], "mana": 70.0, "base": 200.0, "per": 50.0, "ap": 0.3, "range": 600.0,
			"desc": "治疗 600 内生命比例最低的友军 200+50×技能等级 生命。"},
		"s2": {"name": "圣盾", "type": "shield_ally", "cd": [12.0, 11.6, 11.2, 10.8, 10.4, 10.0], "mana": 75.0, "base": 280.0, "per": 60.0, "ap": 0.3, "range": 600.0, "dur": 3.0,
			"desc": "为 600 内友军提供 280+60×技能等级 护盾 3s，并解除减速。"},
		"ult": {"name": "群体庇护", "type": "aoe_bless", "cd": [65.0, 55.0, 45.0], "mana": 130.0, "base": 45.0, "per": 10.0, "ap": 0.05, "radius": 700.0, "dur": 3.0, "dr": 0.3,
			"desc": "700 范围内友军 3s 内减伤 30%，每秒回复 45+10×技能等级 生命。"},
	},
}

const SUMMONERS := {
	"flash": {"name": "闪现", "cd": 90.0, "type": "flash", "dist": 450.0, "desc": "朝鼠标方向位移 450。"},
	"heal": {"name": "治疗", "cd": 75.0, "type": "heal", "pct": 0.15, "speed": 0.30, "dur": 2.0, "desc": "回复 15% 最大生命，2s 移速 +30%。"},
	"smite": {"name": "惩击", "cd": 60.0, "type": "smite", "base": 800.0, "per": 40.0, "desc": "对野怪/Boss 造成 800+40×等级 真实伤害。"},
	"sprint": {"name": "疾跑", "cd": 90.0, "type": "sprint", "speed": 0.45, "dur": 6.0, "desc": "6s 移速 +45%，期间免疫减速。"},
}

# ============================================================ 装备

const ITEM_ORDER := ["sword", "cloth", "tome", "boots", "swift_boots", "axe", "infinity", "edge", "dawn", "hat", "staff", "nightmare", "thorn", "blood", "revive", "honor"]

const ITEMS := {
	"sword": {"name": "短剑", "price": 250, "atk": 15.0, "desc": "+15 攻击"},
	"cloth": {"name": "布甲", "price": 250, "armor": 22.0, "desc": "+22 护甲"},
	"tome": {"name": "法书", "price": 300, "ap": 25.0, "desc": "+25 法强"},
	"boots": {"name": "草鞋", "price": 400, "ms": 40.0, "desc": "+40 移速"},
	"swift_boots": {"name": "疾步之靴", "price": 900, "ms": 90.0, "desc": "+90 移速"},
	"axe": {"name": "暗影战斧", "price": 2600, "atk": 75.0, "hp": 150.0, "cdr": 0.10, "desc": "+75 攻击，+150 生命，+10% 冷却缩减"},
	"infinity": {"name": "无尽战刃", "price": 2900, "atk": 95.0, "crit": 0.25, "desc": "+95 攻击，+25% 暴击率"},
	"edge": {"name": "破军", "price": 3200, "atk": 130.0, "passive": "edge", "desc": "+130 攻击；对生命 <50% 的目标 +25% 伤害"},
	"dawn": {"name": "破晓", "price": 3100, "atk": 75.0, "aspd": 0.30, "crit": 0.15, "desc": "+75 攻击，+30% 攻速，+15% 暴击率"},
	"hat": {"name": "博学者之怒", "price": 3000, "ap": 180.0, "desc": "+180 法强"},
	"staff": {"name": "虚无法杖", "price": 2700, "ap": 120.0, "pen_pct": 0.35, "desc": "+120 法强，+35% 法术穿透"},
	"nightmare": {"name": "梦魇之牙", "price": 2600, "ap": 120.0, "spell_vamp": 0.15, "desc": "+120 法强，+15% 法术吸血"},
	"thorn": {"name": "反伤刺甲", "price": 2200, "armor": 180.0, "passive": "thorn", "desc": "+180 护甲；受到物理伤害时反弹 15% 真实伤害"},
	"blood": {"name": "血魔之怒", "price": 2700, "hp": 900.0, "passive": "blood", "desc": "+900 生命；生命 <30% 时 +20% 减伤"},
	"revive": {"name": "复活甲", "price": 2800, "armor": 120.0, "passive": "revive", "desc": "+120 护甲；死亡 3s 后原地复活并恢复 50% 生命（CD 180s）"},
	"honor": {"name": "近卫荣耀", "price": 2300, "hp": 500.0, "passive": "honor", "desc": "+500 生命；600 内友军 +80 护甲（光环）"},
}

# ============================================================ 对局节奏与难度

const WAVE_FIRST := 30.0
const BUFF_FIRST := 60.0
const DECISIVE_TIME := 1080.0
const HARD_CAP_TIME := 1200.0
const XP_NEED_BASE := 220.0
const XP_NEED_STEP := 130.0
const MAX_LEVEL := 15
const GOLD_PER_SEC := 2.5
const START_GOLD := 500

const DIFFICULTY := [
	{"name": "入门", "react": 0.30, "aim_err": 0.30, "dodge": 0.0, "retreat": 0.20, "boss": false, "skill_p": 0.55, "help_gold": 0},
	{"name": "标准", "react": 0.18, "aim_err": 0.15, "dodge": 0.5, "retreat": 0.30, "boss": true, "skill_p": 0.78, "help_gold": 0},
	{"name": "高手", "react": 0.10, "aim_err": 0.0, "dodge": 0.85, "retreat": 0.35, "boss": true, "skill_p": 0.95, "help_gold": 0},
]


# ============================================================ 工具函数

## 某阵营在物理兵线上的行进路径（红方为反向）
static func lane_path(team: int, lane: int) -> Array:
	var p: Array = LANES[lane].duplicate()
	if team == RED:
		p.reverse()
	return p


static func mirror(p: Vector2) -> Vector2:
	return Vector2(WORLD - p.x, WORLD - p.y)


## 全部野区走廊段（含镜像）
static func all_jungle_segs() -> Array:
	var out: Array = []
	for s in JUNGLE_SEGS:
		out.append([s[0], s[1]])
		out.append([mirror(s[0]), mirror(s[1])])
	return out


static func hero_lane(hero_id: String, team: int) -> int:
	var lane: int = int(HEROES[hero_id]["lane"])
	if lane < 0:
		return -1
	return lane if team == BLUE else 2 - lane


static func skill_cd(hero_id: String, slot: int, skill_lv: int) -> float:
	var arr: Array = SKILLS[hero_id][["s1", "s2", "ult"][slot]]["cd"]
	return float(arr[clampi(skill_lv - 1, 0, arr.size() - 1)])


static func skill_data(hero_id: String, slot: int) -> Dictionary:
	return SKILLS[hero_id][["s1", "s2", "ult"][slot]]