-- Ding/Rules.lua
-- 职业技能/天赋静态规则与区域类型声明。
-- 角色配置只记录选了哪些技能 + mode；光环 ID 等静态数据在职业规则里。
local addonName, ns = ...

-- Mode / AreaType 的唯一枚举定义：数组顺序就是顺序，allowedModes 在这里声明关联。
ns.ModeDefs = {
  { key = "READY", value = "ready", label = "就绪" },
  { key = "COOLDOWN", value = "cooldown", label = "冷却" },
  { key = "MISSING", value = "missing", label = "缺失" },
  { key = "SELF_BUFF", value = "selfbuff", label = "追踪" },
  { key = "TARGET_DEBUFF", value = "targetdebuff", label = "目标" },
}
ns.Mode = {}
for _, def in ipairs(ns.ModeDefs) do ns.Mode[def.key] = def.value end

ns.AreaTypeDefs = {
  { key = "SKILL", value = "skill", label = "技能", allowedModes = { ns.Mode.READY, ns.Mode.COOLDOWN, ns.Mode.MISSING } },
  { key = "TRACK", value = "track", label = "追踪", allowedModes = { ns.Mode.SELF_BUFF } },
  { key = "TARGET", value = "target", label = "目标", allowedModes = { ns.Mode.TARGET_DEBUFF } },
}
ns.AreaType = {}
ns.areaTypes = {}
for _, def in ipairs(ns.AreaTypeDefs) do
  ns.AreaType[def.key] = def.value
  ns.areaTypes[def.value] = { allowedModes = def.allowedModes }
end

local PALADIN_BLESSING_IDS = {
  19740, 19742, 19834, 19835, 19836, 19837, 19838, 19850, 19852, 19853, 19854,
  20217, 25290, 25291, 25782, 25894, 25898, 25916, 25918,
}

-- 圣骑士可学的全部圣印各等级；只用于「任意一个已学会即算已学会」。
-- 来自 1.60.1.71619/71542 客户端 DB2 圣骑士技能线里名为 Seal of… 的法术。
local PALADIN_SEAL_IDS = {
  20154, 20162, 20163, 20164, 20165, 20166, 20287, 20288, 20289, 20290, 20291,
  20292, 20293, 20305, 20306, 20307, 20308, 20347, 20348, 20349, 20356, 20357,
  20375, 20419, 20421, 20422, 20423, 20915, 20918, 20919, 20920, 21082, 21084,
  407798, 407799, 1311649, 1311656,
}

-- 职业技能与天赋的静态规则统一按职业 token 收纳；职业无关的枚举留在外面。
ns.classRules = {
  ROGUE = {
    talents = {
      -- 敏锐天赋「靴中剑」：节点满级时刺击才附加连击点条件。
      boot_knife = { treeID = 1111, nodeID = 105750, maxRank = 5 },
      -- 奇袭天赋「毒针」：点出即学会，不能按法术书判定。
      poison_needle = { treeID = 1111, nodeID = 105712, maxRank = 1 },
    },
    -- 技能特殊判定的声明。通用求值器按字段读取输入并判定，新增技能复用这些条件；
    -- 新机制才需要新增求值类型。运行层也从同一份声明推导需要订阅的输入。
    conditions = {
      strike_ready = {
        talent = "boot_knife",
        requireMaxRank = true,
        comboMax = 3,
      },
      premeditation_ready = { comboMax = 3 },
      garrote_absent = {
        cdm = { { name = "garrote", present = false } },
      },
      garrote_missing = {
        comboMax = 3,
        cdm = { { name = "garrote", present = false } },
      },
      rupture_ready = {
        comboMin = 4,
        cdm = { { name = "rupture", present = false } },
      },
      slice_and_dice_missing = {
        comboMin = 1,
        cdm = { { name = "slice_and_dice", present = false } },
      },
      death_mark_ready = {
        comboMin = 4,
        cdm = {
          { name = "garrote", present = true },
          { name = "rupture", present = true },
        },
      },
      poison_missing = { poison = true },
    },
    -- CDM 条目定义属于职业数据；Core 只提供通用的查找、读取、缓存和失效逻辑。
    cdmAuras = {
      garrote = {
        cooldownID = 200242,
        ids = { 703, 8631, 8632, 8633, 11289, 11290 },
        unit = "target",
      },
      rupture = {
        cooldownID = 200247,
        ids = { 1943, 8639, 8640, 11273, 11274, 11275 },
        unit = "target",
      },
      slice_and_dice = {
        cooldownID = 200249,
        ids = { 5171, 6774 },
        unit = "player",
      },
    },
    primaryCDM = "garrote",
    -- 武器附魔 ID 不是法术 ID；tools/ids.py poison 从客户端 DB2 关系链生成。
    poison = {
      learnedSpell = 2842,
      lowTimeMs = 5 * 60 * 1000,
      lowCharges = 20,
      enchantIDs = {
        7, 8, 22, 23, 35, 323, 324, 325, 603, 623, 624, 625, 626, 627,
        643, 703, 704, 705, 706, 2630, 7254, 7255, 7256, 7542, 7651,
      },
    },
    -- 技能按上面 ModeDefs 中最先出现的监控类型分组；多监控类型的技能归入其首个类型。
    skills = {
      strike = {
        name = "刺击",
        group = "general",
        order = 2,
        spells = { 1329283, 1329549 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            special = "strike_ready",
            description = "冷却就绪，技能可用，战斗中，目标可攻击；敏锐天赋「靴中剑」点满 5 级时，连击点小于等于 3 时显示",
          },
        },
      },
  
      ghostly_strike = {
        name = "鬼魅攻击",
        group = 11572,
        order = 3,
        spells = { 14278 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            special = "garrote_absent",
            description = "冷却就绪，技能可用，战斗中，目标可攻击，目标没有绞喉时显示",
            cdmWarning = "需要在暴雪CDM配置绞喉监控才生效",
          },
          [ns.Mode.COOLDOWN] = { combat = "out", needTarget = "enemy", usable = false, description = "冷却中，非战斗，目标可攻击时显示" },
        },
      },
  
      death_mark = {
        name = "死亡印记",
        group = 11572,
        order = 5,
        spells = { 1316709, 1325756, 1325757, 1325758 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            special = "death_mark_ready",
            description = "冷却就绪，技能可用，战斗中，目标可攻击，目标有绞喉和割裂，连击点 4/5 时显示",
            cdmWarning = "需要在暴雪CDM配置绞喉和割裂监控才生效",
          },
          [ns.Mode.TARGET_DEBUFF] = {
            auraIDs = { 1316709, 1325756, 1325757, 1325758 },
            description = "你施加给当前目标的死亡印记效果存在时显示，切换目标或效果结束即消失",
          },
        },
      },
  
      riposte = {
        name = "还击",
        group = 11573,
        order = 1,
        spells = { 14251 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },

      blade_flurry = {
        name = "剑刃乱舞",
        group = 11573,
        order = 2,
        spells = { 13877 },
        modes = {
          [ns.Mode.READY] = { combat = "all", usable = true, description = "冷却就绪，技能可用时显示" },
          [ns.Mode.COOLDOWN] = { combat = "out", usable = false, description = "冷却中，非战斗时显示" },
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 13877 },
            description = "获得剑刃乱舞效果时显示，效果结束即消失",
          },
        },
      },

      adrenaline_rush = {
        name = "冲动",
        group = 11573,
        order = 3,
        spells = { 13750 },
        modes = {
          [ns.Mode.READY] = { combat = "all", usable = true, description = "冷却就绪，技能可用时显示" },
          [ns.Mode.COOLDOWN] = { combat = "out", usable = false, description = "冷却中，非战斗时显示" },
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 13750 },
            description = "获得冲动效果时显示，效果结束即消失",
          },
        },
      },
  
      premeditation = {
        name = "预谋",
        group = 11572,
        order = 4,
        spells = { 14183 },
        modes = {
          [ns.Mode.READY] = { combat = "all", needTarget = "enemy", usable = true, special = "premeditation_ready", description = "冷却就绪，技能可用，目标可攻击，连击点小于等于 3 时显示" },
          [ns.Mode.COOLDOWN] = { combat = "out", needTarget = "enemy", usable = false, description = "冷却中，非战斗，目标可攻击时显示" },
        },
      },
  
      cold_blood = {
        name = "冷血",
        group = 11580,
        order = 1,
        spells = { 14177 },
        modes = {
          [ns.Mode.READY] = { combat = "all", needTarget = "enemy", usable = true, description = "冷却就绪，技能可用，目标可攻击时显示" },
          [ns.Mode.COOLDOWN] = { combat = "out", needTarget = "enemy", usable = false, description = "冷却中，非战斗，目标可攻击时显示" },
        },
      },
  
      kidney_shot = {
        name = "肾击",
        group = "general",
        order = 3,
        spells = { 408, 8643 },
        modes = {
          [ns.Mode.COOLDOWN] = { combat = "all", usable = false, description = "冷却中时显示" },
          [ns.Mode.TARGET_DEBUFF] = {
            auraIDs = { 408, 8643 },
            description = "你施加给当前目标的肾击效果存在时显示，切换目标或效果结束即消失",
          },
        },
      },
  
      garrote = {
        name = "绞喉",
        group = 11572,
        order = 1,
        spells = { 703, 8631, 8632, 8633, 11289, 11290 },
        modes = {
          [ns.Mode.MISSING] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            special = "garrote_missing",
            description = "战斗中，目标可攻击，客户端当前可施放，目标没有绞喉，连击点小于等于 3 时显示",
            cdmWarning = "需要在暴雪CDM配置绞喉监控才生效",
          },
        },
      },
  
      rupture = {
        name = "割裂",
        group = 11572,
        order = 2,
        spells = { 1943, 8639, 8640, 11273, 11274, 11275 },
        modes = {
          [ns.Mode.MISSING] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            special = "rupture_ready",
            description = "战斗中，目标可攻击，客户端当前可施放，目标没有割裂，连击点 4/5 时显示",
            cdmWarning = "需要在暴雪CDM配置割裂监控才生效",
          },
        },
      },
  
      slice_and_dice = {
        name = "切割",
        group = "general",
        order = 1,
        spells = { 5171, 6774 },
        modes = {
          [ns.Mode.MISSING] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            special = "slice_and_dice_missing",
            description = "战斗中，目标可攻击，客户端当前可施放，自身没有切割，连击点 1 及以上时显示",
            cdmWarning = "需要在暴雪CDM配置切割监控才生效",
          },
        },
      },
  
      poison = {
        name = "毒药",
        group = "general",
        order = 10,
        texture = 136242,
        learnedSpell = 2842,
        modes = {
          [ns.Mode.MISSING] = {
            combat = "all",
            needTarget = "enemy",
            usable = false,
            special = "poison_missing",
            description = "目标可攻击，任一已装备武器缺少有效毒药，或其毒药剩余时间不足 5 分钟、剩余次数不足 20 时显示",
          },
        },
      },
  
      sap = {
        name = "闷棍",
        group = "general",
        order = 6,
        spells = { 2070, 6770, 11297 },
        modes = {
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 1324482, 1324483, 1324484 },
            description = "对敌人释放闷棍后显示，切换目标不影响追踪，直到闷棍效果结束",
          },
        },
      },
  
      gouge = {
        name = "凿击",
        group = "general",
        order = 7,
        spells = { 1776, 1777, 8629, 11285, 11286 },
        modes = {
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 1324481 },
            description = "对敌人释放凿击后显示，切换目标不影响追踪，直到凿击效果结束",
          },
        },
      },
  
      blind = {
        name = "致盲",
        group = "general",
        order = 8,
        spells = { 2094 },
        modes = {
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 1324477 },
            description = "对敌人释放致盲后显示，切换目标不影响追踪，直到致盲效果结束",
          },
        },
      },
  
      poison_needle = {
        name = "毒针",
        group = 11580,
        order = 2,
        learnedTalent = "poison_needle",
        modes = {
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 1310703 },
            description = "获得毒针效果时显示，效果结束即消失",
          },
        },
      },
  
      sprint = {
        name = "疾跑",
        group = "general",
        order = 5,
        spells = { 2983, 8696, 11305 },
        modes = {
          [ns.Mode.READY] = { combat = "all", usable = true, description = "冷却就绪，技能可用时显示" },
          [ns.Mode.COOLDOWN] = { combat = "out", usable = false, description = "冷却中，非战斗时显示" },
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 2983, 8696, 11305 },
            description = "获得疾跑效果时显示，效果结束即消失",
          },
        },
      },
  
      evasion = {
        name = "闪避",
        group = "general",
        order = 4,
        spells = { 5277 },
        modes = {
          [ns.Mode.READY] = { combat = "all", usable = true, description = "冷却就绪，技能可用时显示" },
          [ns.Mode.COOLDOWN] = { combat = "out", usable = false, description = "冷却中，非战斗时显示" },
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 5277 },
            description = "获得闪避效果时显示，效果结束即消失",
          },
        },
      },
  
      cheap_shot = {
        name = "偷袭",
        group = "general",
        order = 9,
        spells = { 1833 },
        modes = {
          [ns.Mode.TARGET_DEBUFF] = {
            auraIDs = { 1833 },
            description = "你施加给当前目标的偷袭效果存在时显示，切换目标或效果结束即消失",
          },
        },
      },
    },
  },
  PALADIN = {
    conditions = {
      righteous_fury_missing = {
        cdm = { { name = "righteous_fury", present = false } },
      },
      blessings_missing = {
        auras = {
          { unit = "player", ids = PALADIN_BLESSING_IDS, present = false },
        },
      },
      seals_missing = {
        cdm = { { name = "seals", present = false } },
      },
    },
    cdmAuras = {
      righteous_fury = {
        cooldownID = 200289,
        ids = { 25780 },
        unit = "player",
      },
      seals = {
        cooldownID = 200340,
        ids = { 1323522 },
        unit = "player",
      },
    },
    skills = {
      holy_strike = {
        name = "神圣打击",
        group = "general",
        order = 1,
        spells = { 678, 679, 680, 1866, 2495, 5569, 10332, 10333 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },
      judgement = {
        name = "审判",
        group = "general",
        order = 2,
        spells = { 20271 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },
      consecration = {
        name = "奉献",
        group = "general",
        order = 3,
        spells = { 20116, 20922, 20923, 20924, 26573 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },
      blessings = {
        name = "祝福",
        group = "general",
        order = 4,
        texture = 135995,
        spells = PALADIN_BLESSING_IDS,
        modes = {
          [ns.Mode.MISSING] = {
            combat = "out",
            needTarget = "enemy",
            usable = false,
            special = "blessings_missing",
            description = "非战斗，目标可攻击，自身没有力量祝福、王者祝福、智慧祝福时显示",
          },
        },
      },
      seals = {
        name = "圣印",
        group = "general",
        order = 5,
        texture = 1030100,
        spells = PALADIN_SEAL_IDS,
        modes = {
          [ns.Mode.MISSING] = {
            combat = "all",
            needTarget = "enemy",
            usable = false,
            special = "seals_missing",
            description = "目标可攻击，自身没有圣印时显示",
            cdmWarning = "需要在暴雪CDM配置圣印监控才生效",
          },
        },
      },
      hammer_of_justice = {
        name = "制裁之锤",
        group = "general",
        order = 6,
        spells = { 853, 5588, 5589, 10308 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },
      swift_judgement = {
        name = "迅捷审判",
        group = 11541,
        order = 1,
        spells = { 1310994 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },
      holy_shield = {
        name = "神圣之盾",
        group = 11541,
        order = 2,
        spells = { 20925, 20927, 20928, 1239570 },
        modes = {
          [ns.Mode.READY] = {
            combat = "combat",
            needTarget = "enemy",
            usable = true,
            description = "冷却就绪，技能可用，战斗中，目标可攻击时显示",
          },
        },
      },
      righteous_fury = {
        name = "正义之怒",
        group = 11541,
        order = 3,
        spells = { 25780 },
        modes = {
          [ns.Mode.MISSING] = {
            combat = "all",
            needTarget = "enemy",
            usable = false,
            special = "righteous_fury_missing",
            description = "目标可攻击，自身没有正义之怒时显示",
            cdmWarning = "需要在暴雪CDM配置正义之怒监控才生效",
          },
        },
      },
    },
  },
  WARLOCK = {
    talents = {
      nightfall = { treeID = 1116, nodeID = 105914, maxRank = 2 },
    },
    skills = {
      shadow_trance = {
        name = "暗影冥思",
        group = 11629,
        order = 1,
        learnedTalent = "nightfall",
        modes = {
          [ns.Mode.SELF_BUFF] = {
            auraIDs = { 17941 },
            description = "获得暗影冥思效果时显示，暗影箭施放或效果结束即消失",
          },
        },
      },
    },
  },
}

for _, class in pairs(ns.classRules) do
  for id, skill in pairs(class.skills or {}) do
    skill.id = id
  end
end
