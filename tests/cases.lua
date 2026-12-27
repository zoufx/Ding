-- tests/cases.lua
-- 用例：新技能池 / 区域数据 / 优先级 / 容器 / 动画 / 编辑模式 / 毒药 / CDM。

local READY_IDS = {
  1329283, 1329549, 14278, 14251, 14183, 14177, 408, 8643, 2842,
  703, 8631, 8632, 8633, 11289, 11290,
  1943, 8639, 8640, 11273, 11274, 11275,
  5171, 6774,
  1316709, 1325756, 1325757, 1325758,
  13877, 13750,
}

local function makeAreas()
  return {
    {
      id = "area_1", type = "skill", name = "重要",
      skills = {
        { skill = "strike", mode = "ready" },
        { skill = "ghostly_strike", mode = "ready" },
        { skill = "riposte", mode = "ready" },
        { skill = "premeditation", mode = "ready" },
        { skill = "cold_blood", mode = "ready" },
      },
    },
    {
      id = "area_2", type = "skill", name = "次要",
      skills = {
        { skill = "premeditation", mode = "cooldown" },
        { skill = "cold_blood", mode = "cooldown" },
        { skill = "ghostly_strike", mode = "cooldown" },
        { skill = "kidney_shot", mode = "cooldown" },
        { skill = "poison", mode = "missing" },
      },
    },
    {
      id = "area_3", type = "track", name = "追踪",
      skills = {
        { skill = "sap", mode = "selfbuff" },
        { skill = "gouge", mode = "selfbuff" },
        { skill = "blind", mode = "selfbuff" },
        { skill = "poison_needle", mode = "selfbuff" },
        { skill = "sprint", mode = "selfbuff" },
        { skill = "evasion", mode = "selfbuff" },
      },
    },
    {
      id = "area_4", type = "target", name = "目标",
      skills = {
        { skill = "cheap_shot", mode = "targetdebuff" },
        { skill = "kidney_shot", mode = "targetdebuff" },
      },
    },
  }
end

DingDB = { errorLog = {}, perf = {} }
DingCharacterDB = {
  nextAreaId = 5,
  areas = makeAreas(),
  areaLayout = {
    test = {
      area_1 = {
        position = { point = "CENTER", x = 0, y = -254.1919555664063 },
        maxCount = 2,
        align = "center",
      },
      area_2 = { align = "left" },
      area_3 = { align = "left" },
      area_4 = { align = "left" },
    },
  },
}

local function setLearned(ids, value)
  for _, id in ipairs(ids) do LEARNED[id] = value end
  NS.RefreshLearned()
end

local function setSkillLearned(skill, learned)
  for _, spellId in ipairs(skill.spells or {}) do LEARNED[spellId] = learned end
  if skill.learnedSpell then LEARNED[skill.learnedSpell] = learned end
  if skill.learnedTalent then
    local class = NS.GetClassRules()
    local talent = class and class.talents and class.talents[skill.learnedTalent]
    if talent then TRAIT_RANKS[talent.nodeID] = learned and 1 or 0 end
  end
end

local function visibleSkills(areaId)
  for _, entry in ipairs(NS.lastAreas or {}) do
    if entry.area.id == areaId then
      local ids = {}
      for _, item in ipairs(entry.skills or {}) do ids[#ids + 1] = item.skill.id end
      return ids
    end
  end
  return {}
end

local function contains(list, id)
  for _, v in ipairs(list) do if v == id then return true end end
  return false
end

local function countShownCustomIcons()
  local n = 0
  for _, frame in ipairs(FRAMES) do
    if frame.skill and frame.cooldown and frame.shown then n = n + 1 end
  end
  return n
end

local function resetState()
  UNITS = {}
  AURAS = {}
  TIMERS = {}
  IN_COMBAT = false
  CAN_ATTACK = true
  IS_FRIEND = false
  TARGET_DEAD = false
  CD_READY = false
  COOLDOWN_ACTIVE = {}
  GCD_ON = {}
  SPELL_USABLE = {}
  SPELL_NO_POWER = {}
  COMBO_POINTS = 0
  TRAIT_RANKS = { [105750] = 0, [105712] = 0 }
  for _, id in ipairs(READY_IDS) do LEARNED[id] = false end
  POISON_MAIN = { hasEnchant = true, enchantType = 3, timeLeft = 10 * 60 * 1000, charges = 100, enchantID = 623 }
  POISON_OFF = { hasEnchant = true, enchantType = 3, timeLeft = 10 * 60 * 1000, charges = 100, enchantID = 623 }
  POISON_MAIN_WEAPON, POISON_OFF_WEAPON = true, true
  setGarroteActive(false, true)
  setRuptureActive(false, true)
  setSliceAndDiceActive(false, true)
  TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60
  IN_GROUP, IN_RAID = false, false
  NS.poisonNeedsWarning = false
  NS.ResetCDMCache()
  NS.EditMode.editing = false
  NS.EditMode.currentLayout = nil
  NS.EditMode.staged = {}
  NS.EditMode.dirty = false
  NS.EditMode.savedDuringExit = false
  NS.UpdatePoisonState()
  NS.RefreshLearned()
  NS.RefreshDisplay()
end

local function findContainerByName(name)
  for _, c in ipairs(CONTAINERS) do
    if c.name == name then return c end
  end
end

local function areaSettings(proxy)
  return NS.EditMode.library.frameSettings[proxy] or {}
end

local function areaSetting(proxy, name)
  for _, setting in ipairs(areaSettings(proxy)) do
    if setting.name == name then return setting end
  end
end

local function resetNativeState(nativeDirty)
  EditModeManagerFrame.registeredSystemFrames = {}
  if nativeDirty then
    local sys = { hasActiveChanges = true }
    function sys:HasActiveChanges() return self.hasActiveChanges end
    EditModeManagerFrame.registeredSystemFrames[1] = sys
  end
  EditModeManagerFrame.activeChanges = true
  EditModeManagerFrame.setCalls = {}
end

for _, skill in ipairs(NS.Areas.Skills()) do
  setSkillLearned(skill, true)
end
fire("ADDON_LOADED", "Ding")

-- 1. 数据与技能池
check("加载：旧 ns.rules 已删除", NS.rules == nil)
check("加载：旧 ns.areas 已删除", NS.areas == nil)
check("加载：旧 ns.fixed 已删除", NS.fixed == nil)
check("加载：技能池按职业", NS.classRules.ROGUE ~= nil and NS.GetSkill("strike") ~= nil)
local skillCount = 0
for _ in pairs(NS.classRules.ROGUE.skills) do skillCount = skillCount + 1 end
check("加载：盗贼技能池 20 个技能", skillCount == 20, skillCount)
local ghostReadyRule = NS.GetSkill("ghostly_strike").modes.ready
check("加载：mode 文案使用 description/cdmWarning 字段，不再使用 cdmHint",
  ghostReadyRule.description == "冷却就绪，技能可用，战斗中，目标可攻击，目标没有绞喉时显示"
  and ghostReadyRule.cdmWarning == "需要在暴雪CDM配置绞喉监控才生效"
  and ghostReadyRule.cdmHint == nil)

-- 1a. mode / areaType 枚举：唯一有序定义，值仍是存档里的原字符串。
check("枚举：ModeDefs 顺序/标签派生 Mode 常量，旧顺序表已删除",
  NS.Mode ~= nil and NS.Mode.READY == "ready" and NS.Mode.COOLDOWN == "cooldown"
  and NS.Mode.MISSING == "missing" and NS.Mode.SELF_BUFF == "selfbuff"
  and NS.Mode.TARGET_DEBUFF == "targetdebuff"
  and #NS.ModeDefs == 5
  and NS.ModeDefs[1].key == "READY" and NS.ModeDefs[1].value == "ready" and NS.ModeDefs[1].label == "就绪"
  and NS.ModeDefs[2].key == "COOLDOWN" and NS.ModeDefs[2].value == "cooldown" and NS.ModeDefs[2].label == "冷却"
  and NS.ModeDefs[3].key == "MISSING" and NS.ModeDefs[3].value == "missing" and NS.ModeDefs[3].label == "空缺"
  and NS.ModeDefs[4].key == "SELF_BUFF" and NS.ModeDefs[4].value == "selfbuff" and NS.ModeDefs[4].label == "追踪"
  and NS.ModeDefs[5].key == "TARGET_DEBUFF" and NS.ModeDefs[5].value == "targetdebuff" and NS.ModeDefs[5].label == "目标"
  and NS.typeOrder == nil and NS.modeOrder == nil)
local areaDefsOk = NS.AreaType ~= nil and NS.AreaType.SKILL == "skill"
  and NS.AreaType.TRACK == "track" and NS.AreaType.TARGET == "target"
  and #NS.AreaTypeDefs == 3
  and NS.AreaTypeDefs[1].key == "SKILL" and NS.AreaTypeDefs[1].value == NS.AreaType.SKILL
  and NS.AreaTypeDefs[1].label == "技能"
  and NS.AreaTypeDefs[2].key == "TRACK" and NS.AreaTypeDefs[2].value == NS.AreaType.TRACK
  and NS.AreaTypeDefs[2].label == "追踪"
  and NS.AreaTypeDefs[3].key == "TARGET" and NS.AreaTypeDefs[3].value == NS.AreaType.TARGET
  and NS.AreaTypeDefs[3].label == "目标"
local skillAllowed, trackAllowed, targetAllowed = NS.AreaTypeDefs[1].allowedModes or {},
  NS.AreaTypeDefs[2].allowedModes or {}, NS.AreaTypeDefs[3].allowedModes or {}
local areaRelationsOk = #skillAllowed == 3 and skillAllowed[1] == NS.Mode.READY
  and skillAllowed[2] == NS.Mode.COOLDOWN and skillAllowed[3] == NS.Mode.MISSING
  and #trackAllowed == 1 and trackAllowed[1] == NS.Mode.SELF_BUFF
  and #targetAllowed == 1 and targetAllowed[1] == NS.Mode.TARGET_DEBUFF
  and NS.areaTypes[NS.AreaType.SKILL] and NS.areaTypes[NS.AreaType.SKILL].allowedModes == skillAllowed
  and NS.areaTypes[NS.AreaType.TRACK] and NS.areaTypes[NS.AreaType.TRACK].allowedModes == trackAllowed
  and NS.areaTypes[NS.AreaType.TARGET] and NS.areaTypes[NS.AreaType.TARGET].allowedModes == targetAllowed
check("枚举：AreaTypeDefs 的顺序/标签与 allowedModes 关联，areaTypes 由它派生", areaDefsOk and areaRelationsOk)
local enumValues, enumValuesOk = {}, true
for _, def in ipairs(NS.ModeDefs) do
  if enumValues[def.value] or NS.Mode[def.key] ~= def.value then enumValuesOk = false end
  enumValues[def.value] = true
end
for _, skill in ipairs(NS.Areas.Skills()) do
  for mode in pairs(skill.modes or {}) do
    if not enumValues[mode] then enumValuesOk = false end
  end
end
for _, def in ipairs(NS.AreaTypeDefs) do
  for _, mode in ipairs(def.allowedModes or {}) do
    if not enumValues[mode] then enumValuesOk = false end
  end
end
check("枚举：所有技能的 mode key 与 allowedModes 都在 Mode 枚举值内", enumValuesOk)

check("数据：区域配置为空则默认无区域", #NS.GetCharacterDB().areas == 4)
check("配置：旧 iconSize 字段不再使用", NS.db.iconSize == nil and NS.db.containerSpacing == nil)
check("配置：区域默认显示值", NS.defaults.areaDisplay.align == "left"
  and NS.defaults.areaDisplay.iconSize == 50 and NS.defaults.areaDisplay.spacing == 6
  and NS.defaults.areaDisplay.maxCount == 5)
check("配置：区域无记录时显示默认值", NS.GetAreaDisplay("test", "area_x").align == "left"
  and NS.GetAreaDisplay("test", "area_x").iconSize == 50 and NS.GetAreaDisplay("test", "area_x").spacing == 6
  and NS.GetAreaDisplay("test", "area_x").maxCount == 5)
check("配置：area_1 覆盖默认值", NS.GetAreaDisplay("test", "area_1").maxCount == 2
  and NS.GetAreaDisplay("test", "area_1").align == "center")
local conds = NS.GetClassRules("ROGUE").conditions
check("加载：特殊条件由职业规则声明，旧 skillSpecials 兼容表已删除",
  type(conds.strike_ready) == "table"
  and type(conds.premeditation_ready) == "table"
  and type(conds.garrote_absent) == "table"
  and type(conds.garrote_missing) == "table"
  and type(conds.rupture_ready) == "table"
  and type(conds.slice_and_dice_missing) == "table"
  and type(conds.death_mark_ready) == "table"
  and conds.cold_blood_ready == nil
  and type(conds.poison_missing) == "table"
  and NS.skillSpecials == nil)
local powerChannel = NS.Runtime.channels.power
check("运行：有连击点需求时 UNIT_POWER_FREQUENT 仅注册 player 的按需通道",
  NS.frame.events.UNIT_POWER_FREQUENT == nil
  and powerChannel and powerChannel.registered == true
  and powerChannel.frame.unitEvents.UNIT_POWER_FREQUENT.player == true
  and powerChannel.frame.unitEvents.UNIT_POWER_FREQUENT.target == nil)
check("死亡印记：有就绪模式，没有冷却模式",
  NS.GetSkill("death_mark").modes.ready ~= nil
  and NS.GetSkill("death_mark").modes.cooldown == nil)
check("监控类型：绞喉、割裂只有空缺模式，没有就绪模式",
  NS.GetSkill("garrote").modes.ready == nil and NS.GetSkill("garrote").modes.missing ~= nil
  and NS.GetSkill("rupture").modes.ready == nil and NS.GetSkill("rupture").modes.missing ~= nil)
local garroteMissing = NS.GetSkill("garrote").modes.missing
local ruptureMissing = NS.GetSkill("rupture").modes.missing
local sliceMissingRule = NS.GetSkill("slice_and_dice").modes.missing
check("配置：空缺模式显式声明 combat/needTarget/usable，没有旧字段",
  garroteMissing.combat == "combat" and garroteMissing.needTarget == "enemy"
  and garroteMissing.usable == true and garroteMissing.attackableTarget == nil
  and garroteMissing.special == "garrote_missing"
  and ruptureMissing.combat == "combat" and ruptureMissing.needTarget == "enemy"
  and ruptureMissing.usable == true and ruptureMissing.attackableTarget == nil
  and sliceMissingRule.combat == "combat" and sliceMissingRule.needTarget == "enemy"
  and sliceMissingRule.usable == true and sliceMissingRule.attackableTarget == nil
  and NS.GetSkill("ghostly_strike").modes.ready.special == "garrote_absent")
local strikeRule = NS.GetSkill("strike").modes.ready
local premeditationReady = NS.GetSkill("premeditation").modes.ready
local premeditationCooldown = NS.GetSkill("premeditation").modes.cooldown
local kidneyShotCooldown = NS.GetSkill("kidney_shot").modes.cooldown
check("配置：原就绪默认值与冷却条件全部改为显式配置",
  strikeRule.combat == "combat" and strikeRule.needTarget == "enemy" and strikeRule.usable == true
  and premeditationReady.combat == "all" and premeditationReady.needTarget == "enemy"
  and premeditationReady.usable == true
  and premeditationCooldown.combat == "out" and premeditationCooldown.needTarget == "enemy"
  and premeditationCooldown.usable == false
  and kidneyShotCooldown.combat == "all" and kidneyShotCooldown.needTarget == nil
  and kidneyShotCooldown.usable == false)

-- 1b. needTarget：enemy / friendly / all；all 也排除死亡或灵魂目标。
resetState()
setLearned({ 14251 }, true)
IN_COMBAT = true
setUnit("target", "GUID-NEED-TARGET", "NT")
CD_READY = true
local riposte = NS.GetSkill("riposte")
local riposteRule = riposte.modes.ready
local function riposteVisible()
  return NS.IsSkillModeVisible(riposte, "ready", riposteRule)
end
check("目标需求：enemy 可攻击时显示", riposteVisible() == true)
CAN_ATTACK = false
check("目标需求：enemy 对友方目标隐藏", riposteVisible() == false)
riposteRule.needTarget = "friendly"
IS_FRIEND = true
check("目标需求：friendly 友方目标显示", riposteVisible() == true)
IS_FRIEND = false
check("目标需求：friendly 非友方目标隐藏", riposteVisible() == false)
riposteRule.needTarget = "all"
check("目标需求：all 不限敌友", riposteVisible() == true)
TARGET_DEAD = true
check("目标需求：all 排除死亡/灵魂目标", riposteVisible() == false)
TARGET_DEAD = false
UNITS = {}
check("目标需求：all 仍需要有目标", riposteVisible() == false)
setUnit("target", "GUID-NEED-TARGET2", "NT2")
riposteRule.needTarget = nil
UNITS = {}
check("目标需求：不写 needTarget 不需要目标", riposteVisible() == true)
setUnit("target", "GUID-NEED-TARGET3", "NT3")
riposteRule.needTarget = "invalid"
check("目标需求：未知取值隐藏", riposteVisible() == false)
riposteRule.needTarget = "enemy"
resetState()
for _, skill in ipairs(NS.Areas.Skills()) do
  setSkillLearned(skill, true)
end
NS.RefreshLearned()
NS.RefreshDisplay()

-- 2. 角色/账号存储结构
check("存储：DingDB 无 editMode/hidden/areaLayout",
  NS.db.editMode == nil and NS.db.hidden == nil and NS.db.areaLayout == nil)
check("存储：DingCharacterDB 有 areas/areaLayout",
  type(NS.GetCharacterDB().areas) == "table" and type(NS.GetCharacterDB().areaLayout) == "table")

-- 3. 容器
local track = findContainerByName("DingArea_area_3")
local target = findContainerByName("DingArea_area_4")
check("track 容器存在", track ~= nil)
check("target 容器存在", target ~= nil)
if track then
  local ids = track.group.opts.candidateFilters.includeSpellIDs
  check("track 候选含闷棍 1324484", ids[1324484] == true)
  check("track 候选含毒针 1310703", ids[1310703] == true)
  check("track 候选含疾跑 8696", ids[8696] == true)
  check("track 候选含闪避 5277", ids[5277] == true)
  check("track 不含已移除的肾击", ids[1324474] == nil and ids[1324475] == nil)
  check("track 绑 player", track.unit == "player")
  check("track 使用硬绑定 filter", track.group.filter == "HELPFUL|INCLUDE_NAME_PLATE_ONLY")
  local b = track.buttons and track.buttons[1]
  check("track 按钮 size=50", b and b.size[1] == 50 and b.size[2] == 50)
  check("track 按钮不缩放", b and b.scale == 1)
  local layout = track.layout
  check("track 布局 50/6", layout and layout.elementWidth == 50 and layout.elementHeight == 50
    and layout.elementSpacing == 6 and layout.lineSpacing == 6)
  check("track 反向扫秒", b and b.durationCooldown and b.durationCooldown.reverse == true)
  check("track aura time", b and b.durationCooldown and b.durationCooldown.auraDisplayTime == true)
  check("track 默认图标限制为 5", track.maxFrameCount == 5, track.maxFrameCount)
end
if track then
  local sap = NS.GetSkill("sap")
  for _, id in ipairs(sap.spells or {}) do LEARNED[id] = false end
  NS.RefreshLearned()
  NS.RefreshDisplay()
  check("未学会：track 运行时候选忽略未学会技能",
    track.group.opts.candidateFilters.includeSpellIDs[1324484] == nil)
  for _, id in ipairs(sap.spells or {}) do LEARNED[id] = true end
  NS.RefreshLearned()
  NS.RefreshDisplay()
  check("学会后：track 运行时候选恢复",
    track.group.opts.candidateFilters.includeSpellIDs[1324484] == true)
end
if target then
  local ids = target.group.opts.candidateFilters.includeSpellIDs
  check("target 候选含偷袭 1833", ids[1833] == true)
  check("target 候选含肾击 408/8643", ids[408] == true and ids[8643] == true)
  check("target 绑 target", target.unit == "target")
  check("target 使用硬绑定 filter", target.group.filter == "HARMFUL|PLAYER")
  local targetArea = DingCharacterDB.areas[4]
  local originalTargetSkills = targetArea.skills
  local withDeathMark = {}
  for _, assoc in ipairs(originalTargetSkills) do withDeathMark[#withDeathMark + 1] = assoc end
  withDeathMark[#withDeathMark + 1] = { skill = "death_mark", mode = "targetdebuff" }
  targetArea.skills = withDeathMark
  NS.RefreshDisplay()
  local withDeathMarkIds = target.group.opts.candidateFilters.includeSpellIDs
  check("target：死亡印记 targetdebuff 加入现有目标组候选",
    withDeathMarkIds[1316709] == true and withDeathMarkIds[1325756] == true
    and withDeathMarkIds[1325757] == true and withDeathMarkIds[1325758] == true
    and withDeathMarkIds[1833] == true)
  check("target：死亡印记沿用普通目标组反向扫秒且不拆名额",
    target.buttons[1].durationCooldown.reverse == true and target.maxFrameCount == 5)
  targetArea.skills = originalTargetSkills
  NS.RefreshDisplay()
  check("target：移除死亡印记后候选清理",
    target.group.opts.candidateFilters.includeSpellIDs[1316709] == nil)
end

-- 4. 优先级与 maxCount（area_1: center, 最多 2）
resetState()
local MAIN_IDS = { 1329283, 1329549, 14278, 14251, 14183, 14177 }
setLearned(MAIN_IDS, true)
IN_COMBAT = true
setUnit("target", "GUID-M", "M")
CD_READY = true
NS.RefreshDisplay()
local main = visibleSkills("area_1")
check("area_1：最多 2 个", #main == 2, #main)
check("area_1：优先刺击、鬼魅", main[1] == "strike" and main[2] == "ghostly_strike", table.concat(main, ","))

COOLDOWN_ACTIVE[1329283] = true
COOLDOWN_ACTIVE[1329549] = true
NS.RefreshDisplay()
main = visibleSkills("area_1")
check("area_1：刺击冷却后轮到还击", main[1] == "ghostly_strike" and main[2] == "riposte", table.concat(main, ","))

COOLDOWN_ACTIVE[14278] = true
NS.RefreshDisplay()
main = visibleSkills("area_1")
check("area_1：鬼魅冷却后轮到预谋", main[1] == "riposte" and main[2] == "premeditation", table.concat(main, ","))

-- 5. ready 条件
resetState()
setLearned(MAIN_IDS, true)
IN_COMBAT = false
setUnit("target", "GUID-OUT", "OUT")
CD_READY = true
NS.RefreshDisplay()
main = visibleSkills("area_1")
check("area_1：战斗外只有预谋/冷血", #main == 2 and contains(main, "premeditation") and contains(main, "cold_blood"), table.concat(main, ","))

-- 6. area_2 冷却规则：按优先级固定顺序
resetState()
setLearned({ 14183, 14177, 14278 }, true)
IN_COMBAT = false
setUnit("target", "GUID-CD", "CD")
CAN_ATTACK = true
TARGET_DEAD = false
NS.RefreshDisplay()
local sub = visibleSkills("area_2")
check("area_2：冷却中显示预谋/冷血/鬼魅", #sub == 3 and sub[1] == "premeditation" and sub[2] == "cold_blood" and sub[3] == "ghostly_strike", table.concat(sub, ","))

IN_COMBAT = true
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2 冷却：战斗中隐藏", #sub == 0, table.concat(sub, ","))

IN_COMBAT = false
UNITS = {}
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2 冷却：无目标隐藏", #sub == 0, table.concat(sub, ","))

setUnit("target", "GUID-CD2", "CD2")
CAN_ATTACK = false
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2 冷却：友方目标隐藏", #sub == 0, table.concat(sub, ","))

CAN_ATTACK = true
COOLDOWN_ACTIVE[14183] = false
COOLDOWN_ACTIVE[14177] = false
COOLDOWN_ACTIVE[14278] = false
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2 冷却：就绪隐藏", #sub == 0, table.concat(sub, ","))

-- 肾击冷却没有战斗/目标限制
resetState()
setLearned({ 8643 }, true)
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2：肾击冷却中显示（无额外条件）", #sub == 1 and sub[1] == "kidney_shot", table.concat(sub, ","))

-- 固定优先级：premeditation 在 kidney_shot 前，poison 在最后
resetState()
setLearned({ 14183, 8643, 2842 }, true)
IN_COMBAT = false
setUnit("target", "GUID-PRI", "PRI")
POISON_MAIN = {}
NS.UpdatePoisonState()
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2：固定按 skills 数组顺序（预谋→肾击→毒药）",
  #sub == 3 and sub[1] == "premeditation" and sub[2] == "kidney_shot" and sub[3] == "poison", table.concat(sub, ","))
check("删除：运行时 areaOrder 不存在", NS.areaOrder == nil)

-- maxCount 截断（临时改 area_2）
DingCharacterDB.areaLayout.test.area_2.maxCount = 2
NS.RefreshDisplay()
sub = visibleSkills("area_2")
check("area_2：maxCount=2 保留优先级前两个", #sub == 2 and sub[1] == "premeditation" and sub[2] == "kidney_shot", table.concat(sub, ","))
DingCharacterDB.areaLayout.test.area_2.maxCount = nil

-- 7. 毒药
resetState()
setLearned({ 2842 }, true)
setUnit("target", "GUID-P", "P")
NS.UpdatePoisonState()
NS.RefreshDisplay()
check("毒药：正常不提示", NS.poisonNeedsWarning == false)
check("毒药：正常不显示", #visibleSkills("area_2") == 0)

POISON_MAIN.enchantID = 624
NS.UpdatePoisonState()
check("毒药：速效 V（624）已识别", NS.poisonNeedsWarning == false)
POISON_OFF.enchantID = 627
NS.UpdatePoisonState()
check("毒药：致命 IV（627）已识别", NS.poisonNeedsWarning == false)
for _, id in ipairs({ 7, 22, 35, 325, 625, 703, 2630, 7254, 7542, 7651 }) do
  POISON_MAIN.enchantID = id
  NS.UpdatePoisonState()
  check("毒药：数据表全量白名单 ID " .. id .. " 已识别", NS.poisonNeedsWarning == false)
end
POISON_MAIN.enchantID = 999
NS.UpdatePoisonState()
check("毒药：白名单外附魔 ID 视为缺毒", NS.poisonNeedsWarning == true)
NS.RefreshDisplay()
check("毒药：缺毒时显示在 area_2", contains(visibleSkills("area_2"), "poison"), table.concat(visibleSkills("area_2"), ","))

POISON_MAIN.enchantID = 623
POISON_OFF.enchantID = 623
POISON_MAIN.timeLeft = 5 * 60 * 1000 - 1
NS.UpdatePoisonState()
NS.RefreshDisplay()
check("毒药：低于 5 分钟提示", contains(visibleSkills("area_2"), "poison"))
POISON_MAIN.timeLeft = 10 * 60 * 1000
NS.UpdatePoisonState()
NS.RefreshDisplay()
check("毒药：恢复正常隐藏", not contains(visibleSkills("area_2"), "poison"))

POISON_MAIN.charges = 19
fire("PLAYER_EQUIPMENT_CHANGED", INVSLOT_MAINHAND, true)
advance(0.1)
check("毒药：装备事件触发检查", NS.poisonNeedsWarning == true and contains(visibleSkills("area_2"), "poison"))

local poisonChecks, refreshRequests = 0, 0
local origPoisonCheck = NS.UpdatePoisonState
local origRequestRefresh = NS.RefreshDisplay
NS.UpdatePoisonState = function()
  poisonChecks = poisonChecks + 1
  return origPoisonCheck()
end
NS.RequestRefresh = function()
  refreshRequests = refreshRequests + 1
  return origRequestRefresh()
end

-- 目标不满足条件：隐藏，不检测
UNITS = {}
poisonChecks, refreshRequests = 0, 0
fire("PLAYER_TARGET_CHANGED")
advance(0.1)
check("毒药：无目标隐藏（目标切换刷新）", not contains(visibleSkills("area_2"), "poison"))
check("毒药：目标不合格不检测", poisonChecks == 0, poisonChecks)
check("毒药：目标切换不请求全量刷新", refreshRequests == 0, refreshRequests)

-- 目标满足条件：立即检测并更新显示
poisonChecks, refreshRequests = 0, 0
POISON_MAIN.charges = 100
POISON_OFF.charges = 100
setUnit("target", "GUID-P2", "P2")
fire("PLAYER_TARGET_CHANGED")
check("毒药：目标切换立即检测", poisonChecks == 1, poisonChecks)
check("毒药：目标切换不请求全量刷新（合格目标）", refreshRequests == 0, refreshRequests)
advance(0.1)
check("毒药：目标变化触发检查后隐藏", NS.poisonNeedsWarning == false and not contains(visibleSkills("area_2"), "poison"))

-- BAG_UPDATE_DELAYED 已不再注册，不再触发毒药检测与刷新
poisonChecks, refreshRequests = 0, 0
POISON_MAIN.timeLeft = 5 * 60 * 1000 - 1
fire("BAG_UPDATE_DELAYED")
advance(0.1)
check("毒药：背包事件不再触发检测", poisonChecks == 0 and NS.poisonNeedsWarning == false,
  tostring(poisonChecks) .. "/" .. tostring(NS.poisonNeedsWarning))
check("毒药：背包事件不再请求刷新", refreshRequests == 0, refreshRequests)

-- 涂毒（附魔变化）：目标合格时立即检测，状态变化才请求刷新
poisonChecks, refreshRequests = 0, 0
fire("WEAPON_ENCHANT_CHANGED")
check("毒药：附魔变化立即检测", poisonChecks == 1, poisonChecks)
check("毒药：附魔变化状态改变也不请求全量刷新", refreshRequests == 0, refreshRequests)
advance(0.1)
check("毒药：附魔变化后更新显示", NS.poisonNeedsWarning == true and contains(visibleSkills("area_2"), "poison"))

-- 目标不合格时：附魔/装备变化不检测、不刷新
poisonChecks, refreshRequests = 0, 0
UNITS = {}
fire("WEAPON_ENCHANT_CHANGED")
fire("PLAYER_EQUIPMENT_CHANGED", INVSLOT_MAINHAND, true)
advance(0.1)
check("毒药：目标不合格时附魔/装备变化不检测", poisonChecks == 0, poisonChecks)
check("毒药：目标不合格时附魔/装备变化不请求刷新", refreshRequests == 0, refreshRequests)

-- 重新选中合格目标：立即检测
poisonChecks, refreshRequests = 0, 0
setUnit("target", "GUID-P3", "P3")
fire("PLAYER_TARGET_CHANGED")
check("毒药：重新选中敌人立即检测", poisonChecks == 1, poisonChecks)
advance(0.1)
check("毒药：重新选中敌人后按检测结果显示", NS.poisonNeedsWarning == true and contains(visibleSkills("area_2"), "poison"))

-- 状态没变时：装备/附魔变化不请求刷新
poisonChecks, refreshRequests = 0, 0
fire("PLAYER_EQUIPMENT_CHANGED", INVSLOT_MAINHAND, true)
fire("WEAPON_ENCHANT_CHANGED")
check("毒药：状态未变的装备/附魔变化仍立即检测", poisonChecks == 2, poisonChecks)
check("毒药：状态未变的装备/附魔变化不请求刷新", refreshRequests == 0, refreshRequests)

-- 涂上有效毒药：附魔变化 → 状态改变 → 请求刷新并隐藏
POISON_MAIN.timeLeft = 10 * 60 * 1000
POISON_MAIN.charges = 100
poisonChecks, refreshRequests = 0, 0
fire("WEAPON_ENCHANT_CHANGED")
check("毒药：涂毒后立即检测", poisonChecks == 1, poisonChecks)
check("毒药：涂毒后状态改变也不请求全量刷新", refreshRequests == 0, refreshRequests)
advance(0.1)
check("毒药：涂毒后隐藏", NS.poisonNeedsWarning == false and not contains(visibleSkills("area_2"), "poison"))

NS.UpdatePoisonState = origPoisonCheck
NS.RequestRefresh = nil
resetState()

-- 8. CDM 绞喉联动
resetState()
setLearned({ 14278 }, true)
IN_COMBAT = true
setUnit("target", "GUID-G", "G")
CD_READY = true
local ghostly = NS.GetSkill("ghostly_strike")
setGarroteActive(false, true)
NS.ResetCDMCache()
check("CDM：无绞喉时鬼魅就绪", NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
COMBO_POINTS = 5
check("CDM：连击点 5 且无绞喉时鬼魅仍就绪（不共用绞喉的连击点门槛）",
  NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
COMBO_POINTS = 0
setGarroteActive(true, true)
NS.ResetCDMCache()
check("CDM：有绞喉时鬼魅不就绪", NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == false)
setGarroteActive(false, false)
NS.ResetCDMCache()
check("CDM：找不到 frame 时鬼魅隐藏", NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == false)
setGarroteActive(false, true)
check("CDM：unavailable 重试间隔内仍隐藏", NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == false)
advance(0.6)
check("CDM：unavailable 重试后恢复读取", NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
setGarroteActive(true, true)
setGarroteUnit("nameplate1")
NS.ResetCDMCache()
check("CDM：非 target 的 active frame 不算绞喉", NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
setGarroteUnit("target")
NS.ResetCDMCache()
setGarroteActive(false, true)
fireHook("SetLayoutData")
check("CDM：保存钩子重置缓存", NS.GetCDMState() == "unknown")
advance(0.2)

local buffBarGarroteFrame
for _, frame in ipairs(BuffBarCooldownViewer.itemFramePool.items) do
  if frame.cooldownID == 200242 then buffBarGarroteFrame = frame end
end
buffBarGarroteFrame.isActive = true
buffBarGarroteFrame.auraDataUnit = nil
NS.ResetCDMCache()
check("CDM：BuffBar 的 isActive=true 但 auraDataUnit=nil 不算绞喉",
  NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
buffBarGarroteFrame.isActive = false
buffBarGarroteFrame.auraDataUnit = "target"
NS.ResetCDMCache()
check("CDM：BuffBar 的 auraDataUnit=target 算绞喉，统一不看 isActive",
  NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == false)
setGarroteActive(false, true)
NS.ResetCDMCache()

-- 8b. Essential/Utility 技能 frame：isActive 不是 debuff 状态，auraDataUnit 才是
do
  local essentialViewer, utilityViewer = EssentialCooldownViewer, UtilityCooldownViewer
  local oldEssentialItems, oldUtilityItems = essentialViewer.itemFramePool.items, utilityViewer.itemFramePool.items
  local linked = { 703, 8631, 8632, 8633, 11289, 11290 }
  local essentialFrame = {
    cooldownID = 200461,
    cooldownInfo = { spellID = 11290, linkedSpellIDs = linked, category = 0 },
    isActive = true,
    auraDataUnit = nil,
  }
  essentialViewer.itemFramePool.items = { essentialFrame }
  NS.ResetCDMCache()
  check("CDM：Essential 技能 frame 的 isActive 不代表绞喉 debuff",
    NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
  essentialFrame.auraDataUnit = "target"
  NS.ResetCDMCache()
  check("CDM：Essential 技能 frame 的 auraDataUnit=target 算绞喉",
    NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == false)
  essentialViewer.itemFramePool.items = oldEssentialItems

  local utilityFrame = {
    cooldownID = 200462,
    cooldownInfo = { spellID = 11290, linkedSpellIDs = linked, category = 1 },
    isActive = true,
    auraDataUnit = nil,
  }
  utilityViewer.itemFramePool.items = { utilityFrame }
  NS.ResetCDMCache()
  check("CDM：Utility 技能 frame 的 isActive 不代表绞喉 debuff",
    NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == true)
  utilityFrame.auraDataUnit = "target"
  NS.ResetCDMCache()
  check("CDM：Utility 技能 frame 的 auraDataUnit=target 算绞喉",
    NS.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready) == false)
  utilityViewer.itemFramePool.items = oldUtilityItems
  NS.ResetCDMCache()
end

-- 9. 通用 usable：还击
resetState()
setLearned({ 14251 }, true)
IN_COMBAT = true
setUnit("target", "GUID-RIP", "RIP")
CD_READY = true
SPELL_USABLE[14251] = false
NS.RefreshDisplay()
check("还击：不可用时隐藏", not contains(visibleSkills("area_1"), "riposte"))
SPELL_USABLE[14251] = true
NS.RefreshDisplay()
check("还击：可用时就绪", contains(visibleSkills("area_1"), "riposte"))

-- 9b. 死亡印记：连击点、双流血（场景分类/组队状态不影响显示）
resetState()
setLearned({ 1316709 }, true)
IN_COMBAT = true
setUnit("target", "GUID-DM", "DM")
CD_READY = true
setGarroteActive(true, true)
setRuptureActive(true, true)
NS.ResetCDMCache()
local deathMark = NS.GetSkill("death_mark")
for points = 0, 3 do
  COMBO_POINTS = points
  check("死亡印记：连击点 " .. points .. " 不就绪",
    NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
end
COMBO_POINTS = 4
check("死亡印记：连击点 4 就绪",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
COMBO_POINTS = 5
check("死亡印记：连击点 5 就绪",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
SPELL_USABLE[1316709] = false
check("死亡印记：当前不可施放时隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
SPELL_USABLE[1316709] = nil
setGarroteActive(false, true)
NS.ResetCDMCache()
check("死亡印记：目标没有绞喉时隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
setGarroteActive(true, true)
setRuptureActive(false, true)
NS.ResetCDMCache()
check("死亡印记：目标没有割裂时隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
setRuptureActive(true, true)
setGarroteActive(true, false)
NS.ResetCDMCache()
check("死亡印记：绞喉 CDM 缺失时隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
setGarroteActive(true, true)
setRuptureActive(true, false)
NS.ResetCDMCache()
check("死亡印记：割裂 CDM 缺失时隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
setRuptureActive(true, true)
NS.ResetCDMCache()
for _, classification in ipairs({ "normal", "trivial", "minus", "rare" }) do
  TARGET_CLASSIFICATION = classification
  check("死亡印记：单人 " .. classification .. " 仍按技能条件显示",
    NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
end
for _, classification in ipairs({ "elite", "rareelite", "worldboss" }) do
  TARGET_CLASSIFICATION = classification
  check("死亡印记：单人 " .. classification .. " 仍按技能条件显示",
    NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
end
IN_GROUP = true
TARGET_CLASSIFICATION = "elite"
TARGET_IS_BOSS = false
TARGET_LEVEL = 60
check("死亡印记：小队非首领不再隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
TARGET_IS_BOSS = true
check("死亡印记：小队首领仍按技能条件显示",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
IN_GROUP, IN_RAID = false, true
TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60
check("死亡印记：团队普通目标不再隐藏",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == true)
IN_GROUP, IN_RAID = false, false
TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60
IN_COMBAT = false
check("死亡印记：战斗外不就绪",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
IN_COMBAT = true
CAN_ATTACK = false
check("死亡印记：友方目标不就绪",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
CAN_ATTACK = true
COOLDOWN_ACTIVE[1316709] = true
check("死亡印记：冷却中不就绪",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
COOLDOWN_ACTIVE[1316709] = false
CD_READY = true
local realUnitPower, realIsSecret = UnitPower, issecretvalue
UnitPower = function() return "secret" end
issecretvalue = function(v) return v == "secret" end
check("死亡印记：机密连击点按不就绪处理",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
UnitPower = function() error("blocked") end
issecretvalue = realIsSecret
check("死亡印记：读取连击点报错按不就绪处理",
  NS.IsSkillModeVisible(deathMark, "ready", deathMark.modes.ready) == false)
UnitPower, issecretvalue = realUnitPower, realIsSecret

-- 9c. 绞喉：复用可用性与无绞喉判定
resetState()
setLearned({ 11289 }, true)
IN_COMBAT = true
setUnit("target", "GUID-GAR", "GAR")
CD_READY = true
SPELL_USABLE[11289] = true
local garrote = NS.GetSkill("garrote")
setGarroteActive(false, true)
NS.ResetCDMCache()
for points = 0, 3 do
  COMBO_POINTS = points
  check("绞喉：连击点 " .. points .. " 且目标无绞喉时显示",
    NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == true)
end
for points = 4, 5 do
  COMBO_POINTS = points
  check("绞喉：连击点 " .. points .. " 时隐藏（与预谋一致 <=3）",
    NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
end
COMBO_POINTS = 0
local realUnitPower, realIsSecret = UnitPower, issecretvalue
UnitPower = function() return "secret" end
issecretvalue = function(v) return v == "secret" end
check("绞喉：连击点 secret 时隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
UnitPower = function() error("blocked") end
issecretvalue = realIsSecret
check("绞喉：读取连击点报错时隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
UnitPower, issecretvalue = realUnitPower, realIsSecret
setGarroteActive(true, true)
NS.ResetCDMCache()
check("绞喉：目标有绞喉时隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
setGarroteActive(false, true)
NS.ResetCDMCache()
SPELL_USABLE[11289] = false
check("绞喉：技能不可用时隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
SPELL_USABLE[11289] = true
SPELL_NO_POWER[11289] = true
check("绞喉：能量不足时隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
SPELL_NO_POWER[11289] = nil
IN_COMBAT = false
check("绞喉：战斗外隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
IN_COMBAT = true
UNITS = {}
check("绞喉：无目标隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
setUnit("target", "GUID-GAR2", "GAR2")
CAN_ATTACK = false
check("绞喉：友方目标隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
CAN_ATTACK = true
setGarroteActive(true, false)
NS.ResetCDMCache()
check("绞喉：CDM 找不到条目时隐藏",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == false)
setGarroteActive(true, true)
setGarroteUnit("nameplate1")
NS.ResetCDMCache()
check("绞喉：非 target 的 active frame 不算绞喉",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == true)
setGarroteUnit("target")
setGarroteActive(false, true)
NS.ResetCDMCache()

-- 空缺模式不考虑 GCD，也不检查技能冷却。
GCD_ON[11289] = true
CD_READY = false
SPELL_USABLE[11289] = true
fire("SPELL_UPDATE_COOLDOWN")
advance(0.1)
check("绞喉空缺：GCD 中仍显示、不检查技能冷却",
  NS.IsSkillModeVisible(garrote, "missing", garrote.modes.missing) == true)
GCD_ON[11289] = nil

-- 9c2. 割裂：CDM 缺失隐藏、无割裂（场景分类/组队状态不影响显示）
resetState()
setLearned({ 11275, 11290 }, true)
IN_COMBAT = true
setUnit("target", "GUID-RUP", "RUP")
CD_READY = true
local rupture = NS.GetSkill("rupture")
setRuptureActive(false, true)
NS.ResetCDMCache()
for points = 0, 3 do
  COMBO_POINTS = points
  check("割裂：连击点 " .. points .. " 不就绪",
    NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == false)
end
COMBO_POINTS = 4
check("割裂：4 连击点且无割裂时就绪",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
COMBO_POINTS = 5
check("割裂：连击点 5 就绪",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
COMBO_POINTS = 4
setRuptureActive(true, true)
NS.ResetCDMCache()
check("割裂：目标已有割裂时隐藏",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == false)
setRuptureActive(false, false)
NS.ResetCDMCache()
check("割裂：CDM 找不到条目时隐藏",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == false)
setRuptureActive(false, true)
NS.ResetCDMCache()
for _, classification in ipairs({ "normal", "trivial", "minus", "rare" }) do
  TARGET_CLASSIFICATION = classification
  check("割裂：单人 " .. classification .. " 仍按技能条件显示",
    NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
end
for _, classification in ipairs({ "elite", "rareelite", "worldboss" }) do
  TARGET_CLASSIFICATION = classification
  check("割裂：单人 " .. classification .. " 仍按技能条件显示",
    NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
end
IN_GROUP = true
TARGET_CLASSIFICATION = "elite"
TARGET_IS_BOSS = false
TARGET_LEVEL = 60
check("割裂：小队非首领不再隐藏",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
TARGET_IS_BOSS = true
check("割裂：小队首领仍按技能条件显示",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
TARGET_IS_BOSS = false
TARGET_LEVEL = -1
check("割裂：小队骷髅等级精英仍按技能条件显示",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
TARGET_LEVEL = 60
TARGET_CLASSIFICATION = "worldboss"
check("割裂：小队 worldboss 仍按技能条件显示",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
IN_GROUP, IN_RAID = false, true
TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60
check("割裂：团队普通目标不再隐藏",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
TARGET_CLASSIFICATION = "elite"
TARGET_IS_BOSS = true
check("割裂：团队首领仍按技能条件显示",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60
IN_GROUP, IN_RAID = false, false

-- 割裂空缺同样不考虑 GCD，也不检查技能冷却。
resetState()
setLearned({ 11275 }, true)
IN_COMBAT = true
setUnit("target", "GUID-RUP-GCD", "RUPGCD")
CD_READY = false
COMBO_POINTS = 4
SPELL_USABLE[11275] = true
setRuptureActive(false, true)
NS.ResetCDMCache()
GCD_ON[11275] = true
fire("SPELL_UPDATE_COOLDOWN")
advance(0.1)
check("割裂空缺：GCD 中仍显示、不检查技能冷却",
  NS.IsSkillModeVisible(rupture, "missing", rupture.modes.missing) == true)
GCD_ON[11275] = nil

-- 毒药空缺仍不影响它的既有规则：不要求 GCD 或客户端可用。
resetState()
setLearned({ 2842 }, true)
setUnit("target", "GUID-POISON-GCD", "P")
POISON_MAIN.enchantID = 999
NS.UpdatePoisonState()
NS.RefreshDisplay()
CD_READY = false
GCD_ON[2842] = true
SPELL_USABLE[2842] = false
fire("SPELL_UPDATE_COOLDOWN")
advance(0.1)
check("毒药空缺：不受 GCD 与客户端可用性影响",
  contains(visibleSkills("area_2"), "poison") == true)
check("毒药空缺：不订阅冷却与可用性高频事件",
  NS.Runtime.channels.cooldown_update.registered == false
  and NS.Runtime.channels.cooldown_actionbar.registered == false
  and NS.Runtime.channels.usable_spell.registered == false
  and NS.Runtime.channels.usable_actionbar.registered == false)

-- 9c3. 切割：空缺模式，显式要求战斗中/目标/可用，连击点 >=1（场景分类/组队状态不影响显示）。
resetState()
setLearned({ 5171 }, true)
IN_COMBAT = true
setUnit("target", "GUID-SND", "SND")
CD_READY = true
SPELL_USABLE[5171] = true
COMBO_POINTS = 1
setSliceAndDiceActive(false, true)
NS.ResetCDMCache()
local slice = NS.GetSkill("slice_and_dice")
local function sliceMissing()
  return NS.IsSkillModeVisible(slice, "missing", slice.modes.missing)
end
check("切割：规则只有空缺模式，法术 5171/6774",
  slice.modes.ready == nil and slice.modes.missing ~= nil
  and #slice.spells == 2 and slice.spells[1] == 5171 and slice.spells[2] == 6774)
check("切割：1 连击点且无切割时显示", sliceMissing() == true)
COMBO_POINTS = 0
check("切割：0 连击点隐藏", sliceMissing() == false)
local origUnitPower, origIsSecret = UnitPower, issecretvalue
UnitPower = function() return "secret" end
issecretvalue = function(v) return v == "secret" end
check("切割：机密连击点隐藏", sliceMissing() == false)
UnitPower = function() error("blocked") end
issecretvalue = origIsSecret
check("切割：连击点读取报错隐藏", sliceMissing() == false)
UnitPower, issecretvalue = origUnitPower, origIsSecret
COMBO_POINTS = 1
SPELL_USABLE[5171] = false
check("切割：客户端不可用隐藏", sliceMissing() == false)
SPELL_USABLE[5171] = true
SPELL_NO_POWER[5171] = true
check("切割：noPower 隐藏", sliceMissing() == false)
SPELL_NO_POWER[5171] = nil
IN_COMBAT = false
check("切割：战斗外隐藏", sliceMissing() == false)
IN_COMBAT = true
UNITS = {}
check("切割：无目标隐藏", sliceMissing() == false)
setUnit("target", "GUID-SND2", "SND2")
CAN_ATTACK = false
check("切割：友方目标隐藏", sliceMissing() == false)
CAN_ATTACK = true
for _, classification in ipairs({ "normal", "trivial", "minus", "rare" }) do
  TARGET_CLASSIFICATION = classification
  check("切割：单人 " .. classification .. " 仍按技能条件显示", sliceMissing() == true)
end
for _, classification in ipairs({ "elite", "rareelite", "worldboss" }) do
  TARGET_CLASSIFICATION = classification
  check("切割：单人 " .. classification .. " 仍按技能条件显示", sliceMissing() == true)
end
IN_GROUP = true
TARGET_CLASSIFICATION = "elite"
TARGET_IS_BOSS = false
TARGET_LEVEL = 60
check("切割：小队非首领不再隐藏", sliceMissing() == true)
TARGET_IS_BOSS = true
check("切割：小队首领仍按技能条件显示", sliceMissing() == true)
TARGET_IS_BOSS = false
TARGET_LEVEL = -1
check("切割：小队骷髅等级精英仍按技能条件显示", sliceMissing() == true)
TARGET_LEVEL = 60
TARGET_CLASSIFICATION = "worldboss"
check("切割：小队 worldboss 仍按技能条件显示", sliceMissing() == true)
IN_GROUP, IN_RAID = false, true
TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60
check("切割：团队普通目标不再隐藏", sliceMissing() == true)
TARGET_CLASSIFICATION = "elite"
TARGET_IS_BOSS = true
check("切割：团队首领仍按技能条件显示", sliceMissing() == true)
IN_GROUP, IN_RAID = false, false
TARGET_CLASSIFICATION, TARGET_IS_BOSS, TARGET_LEVEL = "normal", false, 60

setSliceAndDiceActive(true, true)
NS.ResetCDMCache()
check("切割：CDM 读到自身有切割时隐藏", sliceMissing() == false)
setSliceAndDiceActive(false, true)
setSliceAndDiceUnit("target")
NS.ResetCDMCache()
check("切割：CDM 的 target 单位不算自身有切割", sliceMissing() == true)
setSliceAndDiceActive(true, true)
setSliceAndDiceUnit(nil)
NS.ResetCDMCache()
check("切割：isActive=true 但 auraDataUnit 为空不算自身有切割", sliceMissing() == true)
setSliceAndDiceActive(false, false)
NS.ResetCDMCache()
check("切割：CDM 找不到条目时隐藏", sliceMissing() == false)
setSliceAndDiceActive(false, true)
NS.ResetCDMCache()
GCD_ON[5171] = true
CD_READY = false
fire("SPELL_UPDATE_COOLDOWN")
advance(0.1)
check("切割：GCD 中仍显示、不检查技能冷却", sliceMissing() == true)
GCD_ON[5171] = nil

-- 9d. 连击点刷新事件：仅 player + COMBO_POINTS
resetState()
advance(0.2)
setLearned({ 14183 }, true)
NS.RefreshDisplay()
local comboFlushCount = 0
local origFlush = NS.Runtime.Flush
NS.Runtime.Flush = function(self)
  comboFlushCount = comboFlushCount + 1
  return origFlush(self)
end
fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
advance(0.1)
check("刷新：ENERGY 载荷不触发", comboFlushCount == 0, comboFlushCount)
fire("UNIT_POWER_FREQUENT", "target", "COMBO_POINTS")
advance(0.1)
check("刷新：非 player 不触发", comboFlushCount == 0, comboFlushCount)
fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
advance(0.1)
check("刷新：player 的 COMBO_POINTS 只触发一次相关批处理", comboFlushCount == 1, comboFlushCount)
NS.Runtime.Flush = origFlush

-- 10. 就绪默认 usable 与冷血去重
resetState()
setLearned({ 14177 }, true)
IN_COMBAT = true
setUnit("target", "GUID-CB", "CB")
CD_READY = true
local coldBlood = NS.GetSkill("cold_blood")
local origColdBloodUsable = C_Spell.IsSpellUsable
local coldBloodUsableCalls = 0
C_Spell.IsSpellUsable = function(id)
  if id == 14177 then coldBloodUsableCalls = coldBloodUsableCalls + 1 end
  return origColdBloodUsable(id)
end
SPELL_USABLE[14177] = false
check("冷血：不可用时隐藏",
  NS.IsSkillModeVisible(coldBlood, "ready", coldBlood.modes.ready) == false)
check("冷血：不可用时只调用一次 IsSpellUsable", coldBloodUsableCalls == 1, coldBloodUsableCalls)
coldBloodUsableCalls = 0
SPELL_USABLE[14177] = true
check("冷血：可用时显示",
  NS.IsSkillModeVisible(coldBlood, "ready", coldBlood.modes.ready) == true)
check("冷血：可用时只调用一次 IsSpellUsable", coldBloodUsableCalls == 1, coldBloodUsableCalls)
C_Spell.IsSpellUsable = origColdBloodUsable

resetState()
setLearned({ 1329283 }, true)
IN_COMBAT = true
setUnit("target", "GUID-STRIKE", "STRIKE")
CD_READY = true
local strike = NS.GetSkill("strike")
SPELL_USABLE[1329283] = false
check("就绪默认 usable：刺击不可用时隐藏",
  NS.IsSkillModeVisible(strike, "ready", strike.modes.ready) == false)
SPELL_USABLE[1329283] = true
check("就绪默认 usable：刺击可用时显示",
  NS.IsSkillModeVisible(strike, "ready", strike.modes.ready) == true)
SPELL_USABLE[1329283] = false
check("就绪默认 usable：显式 usable=false 可关闭",
  NS.IsSkillModeVisible(strike, "ready", { usable = false }) == true)

-- 9b. 刺击：靴中剑 5/5 时额外要求连击点 <= 3
resetState()
setLearned({ 1329549 }, true)
IN_COMBAT = true
setUnit("target", "GUID-STRIKE-BOOT", "STRIKE-BOOT")
CD_READY = true
local strikeBoot = NS.GetSkill("strike")
TRAIT_RANKS[105750] = 5
for cp = 0, 3 do
  COMBO_POINTS = cp
  check("刺击：靴中剑5级+" .. cp .. "连击点显示",
    NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == true)
end
for cp = 4, 5 do
  COMBO_POINTS = cp
  check("刺击：靴中剑5级+" .. cp .. "连击点隐藏",
    NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == false)
end
COMBO_POINTS = 5
TRAIT_RANKS[105750] = 4
check("刺击：靴中剑4级不加连击点条件",
  NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == true)
TRAIT_RANKS[105750] = 0
check("刺击：无靴中剑时不加连击点条件",
  NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == true)
TRAIT_RANKS[105750] = 5
COMBO_POINTS = 5
local realNodeInfo = C_Traits.GetNodeInfo
C_Traits.GetNodeInfo = function() error("blocked") end
check("刺击：靴中剑等级读取失败按未点满处理",
  NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == true)
C_Traits.GetNodeInfo = realNodeInfo
local realStrikeUnitPower, realStrikeIsSecret = UnitPower, issecretvalue
UnitPower = function(unit, powerType)
  if powerType == Enum.PowerType.ComboPoints then return "secret" end
  return realStrikeUnitPower(unit, powerType)
end
issecretvalue = function(v) return v == "secret" end
check("刺击：靴中剑5级+机密连击点隐藏",
  NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == false)
UnitPower = function() error("blocked") end
issecretvalue = realStrikeIsSecret
check("刺击：靴中剑5级+读取连击点报错隐藏",
  NS.IsSkillModeVisible(strikeBoot, "ready", strikeBoot.modes.ready) == false)
UnitPower, issecretvalue = realStrikeUnitPower, realStrikeIsSecret
COMBO_POINTS = 5
NS.RefreshDisplay()
check("刺击：5连击点+靴中剑5级时默认不显示",
  not contains(visibleSkills("area_1"), "strike"))
TRAIT_RANKS[105750] = 0
fire("PLAYER_TALENT_UPDATE")
advance(0.1)
check("刺击：切走靴中剑后恢复显示", contains(visibleSkills("area_1"), "strike"))
TRAIT_RANKS[105750] = 5
fire("TRAIT_CONFIG_UPDATED")
advance(0.1)
check("刺击：切回靴中剑5级后隐藏", not contains(visibleSkills("area_1"), "strike"))

resetState()
setLearned({ 14183 }, true)
IN_COMBAT = false
setUnit("target", "GUID-PRE", "PRE")
SPELL_USABLE[14183] = false
local premeditation = NS.GetSkill("premeditation")
COMBO_POINTS = 5
check("冷却模式不受就绪默认 usable 影响",
  NS.IsSkillModeVisible(premeditation, "cooldown", premeditation.modes.cooldown) == true)

-- 9c. 预谋：就绪模式额外要求连击点 <= 3，复用刺击的连击点判定；冷却模式不受影响
resetState()
setLearned({ 14183 }, true)
IN_COMBAT = false
setUnit("target", "GUID-PRE-READY", "PRE-READY")
CD_READY = true
SPELL_USABLE[14183] = true
local premeditationReady = NS.GetSkill("premeditation")
check("预谋：就绪模式使用专用连击点条件",
  premeditationReady.modes.ready.special == "premeditation_ready")
for cp = 0, 3 do
  COMBO_POINTS = cp
  check("预谋：非战斗 " .. cp .. " 连击点显示",
    NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == true)
end
IN_COMBAT = true
COMBO_POINTS = 3
check("预谋：战斗中 3 连击点仍显示",
  NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == true)
for cp = 4, 5 do
  COMBO_POINTS = cp
  check("预谋：" .. cp .. " 连击点隐藏",
    NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == false)
end
IN_COMBAT = false
COMBO_POINTS = 0
TRAIT_RANKS[105750] = 0
check("预谋：连击点条件与靴中剑天赋无关",
  NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == true)
SPELL_USABLE[14183] = false
check("预谋：技能不可用时隐藏",
  NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == false)
SPELL_USABLE[14183] = true
local realPreUnitPower, realPreIsSecret = UnitPower, issecretvalue
UnitPower = function(unit, powerType)
  if powerType == Enum.PowerType.ComboPoints then return "secret" end
  return realPreUnitPower(unit, powerType)
end
issecretvalue = function(v) return v == "secret" end
check("预谋：连击点 secret 时隐藏",
  NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == false)
UnitPower = function() error("blocked") end
issecretvalue = realPreIsSecret
check("预谋：连击点读取报错时隐藏",
  NS.IsSkillModeVisible(premeditationReady, "ready", premeditationReady.modes.ready) == false)
UnitPower, issecretvalue = realPreUnitPower, realPreIsSecret
COMBO_POINTS = 5
CD_READY = false
SPELL_USABLE[14183] = false
check("预谋：冷却模式不加连击点条件",
  NS.IsSkillModeVisible(premeditationReady, "cooldown", premeditationReady.modes.cooldown) == true)

-- 9d. 剑刃乱舞 / 冲动 / 闪避 / 疾跑：就绪、冷却复用预谋的通用逻辑，但不要求目标、不看连击点
local selfSkillCases = {
  { id = "blade_flurry", name = "剑刃乱舞", spell = 13877, auras = { 13877 },
    group = 11573, order = 2 },
  { id = "adrenaline_rush", name = "冲动", spell = 13750, auras = { 13750 },
    group = 11573, order = 3 },
  { id = "evasion", name = "闪避", spell = 5277, auras = { 5277 },
    group = "general", order = 4 },
  { id = "sprint", name = "疾跑", spell = 2983, auras = { 2983, 8696, 11305 },
    group = "general", order = 5 },
}
for _, case in ipairs(selfSkillCases) do
  local skill = NS.GetSkill(case.id)
  local readyData, cooldownData = skill.modes.ready, skill.modes.cooldown
  local auraIds = skill.modes.selfbuff and skill.modes.selfbuff.auraIDs or {}
  local aurasOk = #auraIds == #case.auras
  for i, auraId in ipairs(case.auras) do
    if auraIds[i] ~= auraId then aurasOk = false end
  end
  local modeCount = 0
  for _ in pairs(skill.modes) do modeCount = modeCount + 1 end
  check(case.name .. "：归属、三模式与追踪光环静态规则",
    skill.name == case.name and skill.group == case.group and skill.order == case.order
    and skill.spells[1] == case.spell and modeCount == 3
    and skill.modes.ready ~= nil and skill.modes.cooldown ~= nil and skill.modes.selfbuff ~= nil
    and skill.modes.missing == nil and skill.modes.targetdebuff == nil and aurasOk
    and readyData.combat == "all" and readyData.usable == true
    and readyData.needTarget == nil and readyData.special == nil
    and cooldownData.combat == "out" and cooldownData.usable == false
    and cooldownData.needTarget == nil and cooldownData.special == nil)
  resetState()
  setLearned(skill.spells, true)
  local function readyVisible()
    return NS.IsSkillModeVisible(skill, "ready", readyData)
  end
  local function cooldownVisible()
    return NS.IsSkillModeVisible(skill, "cooldown", cooldownData)
  end
  IN_COMBAT, UNITS = false, {}
  CD_READY = true
  COOLDOWN_ACTIVE[case.spell] = nil
  SPELL_USABLE[case.spell] = true
  COMBO_POINTS = 5
  check(case.name .. "：非战斗、无目标、5 连击点时仍就绪", readyVisible() == true)
  IN_COMBAT = true
  check(case.name .. "：战斗中仍就绪", readyVisible() == true)
  setUnit("target", "GUID-FRIEND", "FRIEND")
  IS_FRIEND, CAN_ATTACK, TARGET_DEAD = true, false, true
  check(case.name .. "：友方死亡目标不影响就绪", readyVisible() == true)
  UNITS = {}
  IS_FRIEND, CAN_ATTACK, TARGET_DEAD = false, true, false
  SPELL_USABLE[case.spell] = false
  check(case.name .. "：不可用时隐藏就绪", readyVisible() == false)
  SPELL_USABLE[case.spell] = true
  SPELL_NO_POWER[case.spell] = true
  check(case.name .. "：noPower 时隐藏就绪", readyVisible() == false)
  SPELL_NO_POWER[case.spell] = nil
  CD_READY = false
  check(case.name .. "：冷却中隐藏就绪", readyVisible() == false)
  check(case.name .. "：战斗中隐藏冷却", cooldownVisible() == false)
  IN_COMBAT = false
  SPELL_USABLE[case.spell] = false
  COMBO_POINTS = 5
  check(case.name .. "：非战斗冷却中显示，不检查可用、不看连击点", cooldownVisible() == true)
  setUnit("target", "GUID-FRIEND", "FRIEND")
  IS_FRIEND, CAN_ATTACK, TARGET_DEAD = true, false, true
  check(case.name .. "：友方死亡目标不影响冷却", cooldownVisible() == true)
  UNITS = {}
  IS_FRIEND, CAN_ATTACK, TARGET_DEAD = false, true, false
  CD_READY = true
  check(case.name .. "：冷却结束后隐藏冷却", cooldownVisible() == false)
  resetState()
  setLearned(skill.spells, false)
  CD_READY = true
  check(case.name .. "：未学会时就绪、冷却都隐藏",
    readyVisible() == false and cooldownVisible() == false)
end

-- 11. 同帧事件合并
resetState()
advance(0.2)
setUnit("target", "GUID-R", "R")
setLearned({ 14251 }, true)
IN_COMBAT = true
CD_READY = true
NS.RefreshDisplay()
local flushCount = 0
local origRefreshFlush = NS.Runtime.Flush
NS.Runtime.Flush = function(self)
  flushCount = flushCount + 1
  return origRefreshFlush(self)
end
IN_COMBAT = false
fire("PLAYER_TARGET_CHANGED")
fire("PLAYER_REGEN_ENABLED")
advance(0.1)
NS.Runtime.Flush = origRefreshFlush
check("刷新：同一帧多个事件只合并处理一次", flushCount == 1, flushCount)

-- 12. 无动画：skill 区域图标直接显示/隐藏
resetState()
setLearned(MAIN_IDS, true)
IN_COMBAT = true
setUnit("target", "GUID-A", "A")
CD_READY = true
FADE_IN, FADE_OUT = 0, 0
NS.RefreshDisplay()
check("无动画：area_1 出现不调用淡入", FADE_IN == 0, FADE_IN)
check("无动画：area_1 出现后图标立即可见", countShownCustomIcons() == NS.areaCount and NS.areaCount > 0, countShownCustomIcons())
COOLDOWN_ACTIVE[1329283] = true
COOLDOWN_ACTIVE[1329549] = true
COOLDOWN_ACTIVE[14278] = true
COOLDOWN_ACTIVE[14251] = true
COOLDOWN_ACTIVE[14183] = true
COOLDOWN_ACTIVE[14177] = true
NS.RefreshDisplay()
check("无动画：area_1 消失不调用淡出", FADE_OUT == 0, FADE_OUT)
check("无动画：area_1 消失立即生效", countShownCustomIcons() == NS.areaCount, countShownCustomIcons())
advance(0.2)

resetState()
setLearned({ 14183 }, true)
IN_COMBAT = false
setUnit("target", "GUID-A2", "A2")
FADE_IN = 0
NS.RefreshDisplay()
check("无动画：area_2 冷却出现不调用淡入", FADE_IN == 0, FADE_IN)

-- 13. 容器 maxCount / 显隐
DingCharacterDB.areaLayout.test.area_3.maxCount = 3
NS.RefreshDisplay()
track = findContainerByName("DingArea_area_3")
check("容器：maxCount 映射到组 maxFrameCount", track and track.maxFrameCount == 3, track and track.maxFrameCount)
DingCharacterDB.areaLayout.test.area_3.maxCount = nil
NS.RefreshDisplay()
check("容器：maxCount=nil 回到默认 5", track and track.maxFrameCount == 5)

-- 14. EditMode 基础
for _, skill in ipairs(NS.Areas.Skills()) do
  setSkillLearned(skill, true)
end
NS.RefreshLearned()
NS.EditMode.RefreshPreviews()
check("EditMode：初始化成功", NS.EditMode.ready == true)
local p1 = NS.EditMode.GetProxy("area_1")
local p2 = NS.EditMode.GetProxy("area_2")
local p3 = NS.EditMode.GetProxy("area_3")
local p4 = NS.EditMode.GetProxy("area_4")
check("EditMode：四个动态代理已建", p1 ~= nil and p2 ~= nil and p3 ~= nil and p4 ~= nil)
check("EditMode：旧 main/sub 代理不存在", NS.EditMode.GetProxy("main") == nil and NS.EditMode.GetProxy("sub") == nil)
local defaults1 = NS.EditMode.library.frameDefaults[p1]
check("EditMode：显示名拼接 Ding 前缀", defaults1 and defaults1.label == "Ding: 重要", defaults1 and defaults1.label)
check("EditMode：预览宽按 maxCount 截断", p1 ~= nil and p1.size[1] == 2 * 50 + 6, p1 and p1.size[1])

local editDialog = NS.EditMode.library.internal.dialog
check("EditMode：撤销按钮钩子已挂载", editDialog ~= nil and editDialog._dingUndoHooked == true)
local configNames = { "对齐方式", "图标尺寸", "图标间距", "图标限制" }
local configsSame = true
for _, proxy in ipairs({ p1, p2, p3, p4 }) do
  local settings = areaSettings(proxy)
  if #settings ~= 4 then configsSame = false end
  for i, name in ipairs(configNames) do
    if not settings[i] or settings[i].name ~= name then configsSame = false end
  end
end
check("EditMode：四个区域都注册相同四项配置", configsSame)
check("EditMode：配置读取当前布局的显示值",
  areaSetting(p1, "图标限制").get("test") == 2
  and areaSetting(p1, "对齐方式").get("test") == "center"
  and areaSetting(p1, "图标尺寸").get("test") == 50
  and areaSetting(p1, "图标间距").get("test") == 6
  and areaSetting(p3, "图标限制").get("test") == 5)
check("EditMode：图标限制是 1–20 的滑块、默认 5",
  areaSetting(p1, "图标限制").kind == NS.EditMode.library.SettingType.Slider
  and areaSetting(p1, "图标限制").minValue == 1
  and areaSetting(p1, "图标限制").maxValue == 20
  and areaSetting(p1, "图标限制").valueStep == 1
  and areaSetting(p1, "图标限制").default == 5)
check("EditMode：预览先显示实际配置的图标",
  p1.preview ~= nil and #p1.preview.textures == 2
  and p1.preview.textures[1].texture == 100000 + 1329283
  and p1.preview.textures[2].texture == 100000 + 14278)
local function previewHasCdmBorder(preview)
  local overlayFrame = preview and preview._overlayFrame
  if not preview or not overlayFrame or #preview.textures == 0
      or #(overlayFrame.textures or {}) ~= #preview.textures then return false end
  for i, iconTex in ipairs(preview.textures) do
    local maskInfo = iconTex.masks and iconTex.masks[1]
    local overlay = overlayFrame.textures[i]
    if not (maskInfo and maskInfo.atlas == "UI-HUD-CoolDownManager-Mask"
        and maskInfo.allPoints == iconTex) then return false end
    if not (overlay and overlay.atlas == "UI-HUD-CoolDownManager-IconOverlay"
        and overlay.points and #overlay.points == 2
        and overlay.points[1].point == "TOPLEFT"
        and overlay.points[1].relativeTo == iconTex
        and overlay.points[1].x == -9 and overlay.points[1].y == 8
        and overlay.points[2].point == "BOTTOMRIGHT"
        and overlay.points[2].relativeTo == iconTex
        and overlay.points[2].x == 9 and overlay.points[2].y == -8) then return false end
  end
  return true
end
check("EditMode：预览图标统一套 CDM 同款图标遮罩与外框",
  previewHasCdmBorder(p1.preview) and previewHasCdmBorder(p3.preview) and previewHasCdmBorder(p4.preview))
local function previewEffectFor(list, skillId)
  for _, item in ipairs(list or {}) do
    if item._dingSkillId == skillId then return item end
  end
end
local p1Glows = p1.preview._glowHosts or {}
local p1Cooldowns = p1.preview._cooldownFrames or {}
local p1StrikeGlow = previewEffectFor(p1Glows, "strike")
check("EditMode：就绪技能预览发光（同运行时 ProcGlow 参数）、不加冷却刷",
  #p1Glows == 2 and #p1Cooldowns == 0
  and p1StrikeGlow ~= nil and p1StrikeGlow._dingMode == "ready"
  and p1StrikeGlow._procGlow and p1StrikeGlow._procGlow.startAnim == false
  and p1StrikeGlow._procGlow.duration == 1)
local p2Glows = p2.preview._glowHosts or {}
local p2Cooldowns = p2.preview._cooldownFrames or {}
local p2PremedCd = previewEffectFor(p2Cooldowns, "premeditation")
check("EditMode：技能区「冷却」预览加冷却刷/倒计时，「空缺」毒药仍发光",
  #p2Cooldowns == 4 and #p2Glows == 1
  and previewEffectFor(p2Glows, "poison") ~= nil
  and previewEffectFor(p2Cooldowns, "cold_blood") ~= nil
  and previewEffectFor(p2Cooldowns, "poison") == nil)
check("EditMode：技能区冷却刷反向与运行时一致（reverse=false），5 秒倒计时",
  p2PremedCd ~= nil and p2PremedCd.reverse == false
  and p2PremedCd.auraDisplayTime == true
  and p2PremedCd.hideCountdownNumbers == false
  and p2PremedCd.swipeTexture == "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"
  and p2PremedCd.clearAllPointsCalls == 1
  and p2PremedCd.cooldownSet == true
  and p2PremedCd.cooldownStart == GetTime() and p2PremedCd.cooldownDuration == 5)
local p3Cooldowns = p3.preview._cooldownFrames or {}
local p4Cooldowns = p4.preview._cooldownFrames or {}
local p3SapCd = previewEffectFor(p3Cooldowns, "sap")
check("EditMode：track 预览全部是反向冷却刷，无发光",
  #p3Cooldowns == 5 and #(p3.preview._glowHosts or {}) == 0
  and p3SapCd ~= nil and p3SapCd._dingMode == "selfbuff"
  and p3SapCd.reverse == true and p3SapCd.auraDisplayTime == true
  and p3SapCd.cooldownDuration == 5)
check("EditMode：target 预览全部是反向冷却刷，无发光",
  #p4Cooldowns == 2 and #(p4.preview._glowHosts or {}) == 0
  and p4Cooldowns[1]._dingMode == "targetdebuff" and p4Cooldowns[1].reverse == true)
local savedNOW = NOW
NOW = savedNOW + 5
p2.preview:GetScript("OnUpdate")(p2.preview, 0)
check("EditMode：预览倒计时每 5 秒重开一轮",
  p2PremedCd.cooldownStart == NOW and p2PremedCd.cooldownDuration == 5
  and p2.preview._nextCooldownReset == NOW + 5)
NOW = savedNOW
local stopsBeforeRebuild = #GLOW_STUB.stopped
local oldGlowHosts = p1.preview._glowHosts
NS.EditMode.RefreshPreviews()
check("EditMode：重建预览会停掉旧发光并重新应用",
  #GLOW_STUB.stopped > stopsBeforeRebuild and oldGlowHosts[1]._procGlow == nil
  and #p1.preview._glowHosts == 2 and p1.preview._glowHosts[1]._procGlow ~= nil)
check("EditMode：默认限制 5 的 track 预览只显示前 5 条配置技能，不按 auraIDs 展开",
  p3.preview ~= nil and #p3.preview.textures == 5
  and p3.preview.textures[1].texture == NS.GetSkillTexture(NS.GetSkill("sap"))
  and p3.preview.textures[5].texture == NS.GetSkillTexture(NS.GetSkill("sprint"))
  and p3.preview.textures[6] == nil)
check("EditMode：默认限制 5 的 target 预览按 2 条配置技能逐条显示",
  p4.preview ~= nil and #p4.preview.textures == 2
  and p4.preview.textures[1].texture == NS.GetSkillTexture(NS.GetSkill("cheap_shot"))
  and p4.preview.textures[2].texture == NS.GetSkillTexture(NS.GetSkill("kidney_shot")))
local function UndoButtonFor(proxy)
  editDialog:Update({ parent = proxy })
  for _, button in ipairs({ editDialog.Buttons:GetChildren() }) do
    if button.layoutIndex == 1 then return button end
  end
end
NS.EditMode.staged = {}
check("EditMode：无未提交变更时撤销按钮灰", UndoButtonFor(p1).enabled == false)
NS.EditMode.staged = { area_1 = { position = { point = "CENTER", x = 1, y = 1 } } }
check("EditMode：有未提交变更时撤销按钮亮", UndoButtonFor(p1).enabled == true)
NS.EditMode.staged = {}
NS.EditMode.dirty = false
editDialog.selection = nil

-- 15. 保存 / 撤销 / 回滚
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
NS.EditMode.staged = { area_1 = { position = { point = "CENTER", x = 99, y = 88 } } }
NS.EditMode.dirty = true
NS.EditMode.SavePosition("area_1", "test", "CENTER", 5, 6)
check("保存前：staged 有位置，存档未改", NS.EditMode.staged.area_1.position.x == 5
  and DingCharacterDB.areaLayout.test.area_1.position.x == 0)
NS.EditMode.OnNativeSave()
check("保存：提交 position 到 areaLayout", DingCharacterDB.areaLayout.test.area_1.position.x == 5
  and DingCharacterDB.areaLayout.test.area_1.position.y == 6)
check("保存：staged 清空/dirty=false", next(NS.EditMode.staged) == nil and NS.EditMode.dirty == false)

-- 单区域撤销：全部非 hidden 字段回滚到存档
DingCharacterDB.areaLayout.test.area_1.maxCount = 3
DingCharacterDB.areaLayout.test.area_1.align = "right"
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
NS.EditMode.staged = { area_1 = { position = { point = "CENTER", x = 99, y = 88 }, maxCount = 5, align = "center", iconSize = 40, spacing = 2 } }
NS.EditMode.dirty = true
NS.EditMode.UndoRegion("area_1")
check("撤销：staged 清空该区域", NS.EditMode.staged.area_1 == nil)
check("撤销：dirty 重算为 false", NS.EditMode.dirty == false)
local mainPos = p1.lastPoint
check("撤销：代理落回存档坐标", mainPos ~= nil and mainPos.point == "CENTER" and mainPos.x == 5 and mainPos.y == 6)
local d1 = NS.GetAreaDisplay("test", "area_1")
check("撤销：显示字段保持存档值（不采用 staged）", d1.maxCount == 3 and d1.align == "right" and d1.iconSize == 50 and d1.spacing == 6)
DingCharacterDB.areaLayout.test.area_1.maxCount = 2
DingCharacterDB.areaLayout.test.area_1.align = "center"

-- 无存档位置时回退到统一默认位置 CENTER 0,0
DingCharacterDB.areaLayout.test.area_4.position = nil
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
NS.EditMode.staged = { area_4 = { position = { point = "CENTER", x = 7, y = 8 } } }
NS.EditMode.dirty = true
NS.EditMode.UndoRegion("area_4")
local targetPos = p4.lastPoint
check("撤销：无存档记录时回退默认位置", targetPos ~= nil and targetPos.x == 0 and targetPos.y == 0)

-- 退出未保存回滚
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
NS.EditMode.staged = { area_1 = { position = { point = "CENTER", x = 33, y = 44 } } }
NS.EditMode.dirty = true
NS.EditMode.SavePosition("area_1", "test", "CENTER", 33, 44)
NS.EditMode.OnExit()
advance(0.1)
check("退出：未保存变更回滚到存档", p1.lastPoint.x == 5 and p1.lastPoint.y == 6)
check("退出：editing/staged 清空", NS.EditMode.editing == false and next(NS.EditMode.staged) == nil)

-- 编辑模式期间切换布局：立即按新布局的已保存位置和显示配置重摆代理、重建预览
DingCharacterDB.areaLayout["星"] = {
  area_1 = {
    position = { point = "CENTER", x = 111, y = 222 },
    maxCount = 4, align = "right", iconSize = 44, spacing = 3,
  },
}
local oldActiveGet = NS.EditMode.library.GetActiveLayoutName
NS.EditMode.library.GetActiveLayoutName = function() return "星" end
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
NS.EditMode.staged = {}
NS.EditMode.dirty = false
NS.EditMode.OnLayout("星")
check("切换布局：编辑中立即刷新代理坐标", p1.lastPoint.x == 111 and p1.lastPoint.y == 222)
check("切换布局：编辑中预览按新布局刷新",
  #p1.preview.textures == 4 and p1.preview.textures[1].size[1] == 44
  and p1.preview.textures[1].point.point == "RIGHT"
  and p1.size[1] == 4 * 44 + 3 * 3, p1.size[1])
check("切换布局：不改旧布局存档",
  DingCharacterDB.areaLayout.test.area_1.position.x == 5
  and DingCharacterDB.areaLayout.test.area_1.maxCount == 2
  and DingCharacterDB.areaLayout.test.area_1.align == "center")
NS.EditMode.OnExit()
advance(0.1)
check("切换布局：退出后仍保持最新活动布局", p1.lastPoint.x == 111 and p1.lastPoint.y == 222
  and #p1.preview.textures == 4)

-- 不保存切换：先丢弃旧布局暂存，再按新布局刷新坐标与预览
NS.EditMode.library.GetActiveLayoutName = oldActiveGet
NS.EditMode.editing = false
NS.EditMode.currentLayout = nil
NS.EditMode.ApplyLayout("test")
DingCharacterDB.areaLayout["星"] = {
  area_1 = {
    position = { point = "CENTER", x = 333, y = 444 },
    maxCount = 1, align = "left", iconSize = 30, spacing = 4,
  },
}
NS.EditMode.library.GetActiveLayoutName = function() return "星" end
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
local pendingStaged = { area_1 = { maxCount = 5 } }
NS.EditMode.staged = pendingStaged
NS.EditMode.dirty = true
NS.EditMode.OnLayout("星")
check("切换布局：丢弃旧暂存后刷新新布局坐标与预览",
  next(NS.EditMode.staged) == nil and NS.EditMode.dirty == false
  and p1.lastPoint.x == 333 and p1.lastPoint.y == 444
  and #p1.preview.textures == 1 and p1.preview.textures[1].size[1] == 30
  and DingCharacterDB.areaLayout.test.area_1.position.x == 5
  and DingCharacterDB.areaLayout["星"].area_1.maxCount == 1)
NS.EditMode.OnExit()
advance(0.1)
NS.EditMode.library.GetActiveLayoutName = oldActiveGet
DingCharacterDB.areaLayout["星"] = nil
NS.EditMode.ApplyLayout("test")
NS.EditMode.currentLayout = nil

-- 16. 原生保存/撤销标志（ReleaseNativeDirty / reassert）
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
resetNativeState(false)
NS.EditMode.staged = { area_1 = { position = { point = "CENTER", x = 99, y = 88 } } }
NS.EditMode.dirty = true
NS.EditMode.UndoRegion("area_1")
check("原生标志：我们无变更且原生无脏时熄灭", EditModeManagerFrame.setCalls[#EditModeManagerFrame.setCalls] == false)

resetNativeState(false)
NS.EditMode.staged = {
  area_1 = { position = { point = "CENTER", x = 99, y = 88 } },
  area_2 = { position = { point = "CENTER", x = 77, y = 66 } },
}
NS.EditMode.dirty = true
NS.EditMode.UndoRegion("area_1")
check("原生标志：我们仍有变更时点亮", EditModeManagerFrame.setCalls[#EditModeManagerFrame.setCalls] == true)

NS.EditMode.editing = true
NS.EditMode.dirty = true
NS.EditMode.staged = { area_1 = { position = { point = "CENTER", x = 99, y = 88 } } }
EditModeManagerFrame.editModeActive = true
EditModeManagerFrame.activeChanges = false
fireHook("SetHasActiveChanges", EditModeManagerFrame, false)
check("原生标志：编辑模式内被熄时补回", EditModeManagerFrame.activeChanges == true)

NS.EditMode.dirty = false
NS.EditMode.staged = {}
EditModeManagerFrame.activeChanges = false
fireHook("SetHasActiveChanges", EditModeManagerFrame, false)
check("原生标志：我们无变更时不补亮", EditModeManagerFrame.activeChanges == false)
EditModeManagerFrame.editModeActive = false
NS.EditMode.editing = false
NS.EditMode.currentLayout = nil
NS.EditMode.staged = {}
NS.EditMode.dirty = false

-- 17. 显隐：即时存档 + 渲染门控
resetState()
setLearned(MAIN_IDS, true)
IN_COMBAT = true
setUnit("target", "GUID-H", "H")
CD_READY = true
NS.RefreshDisplay()
check("显隐：默认不隐藏", NS.IsAreaHidden("area_1") == false and NS.IsAreaHidden("area_3") == false)
check("显隐：默认 area_1 有图标", #visibleSkills("area_1") > 0)
NS.EditMode.staged = {}
NS.EditMode.dirty = false
local savedSetCalls = #(EditModeManagerFrame.setCalls or {})
NS.SetAreaHidden("area_1", true)
advance(0.1)
check("显隐：立即写 areaLayout.hidden", DingCharacterDB.areaLayout.test.area_1.hidden == true)
check("显隐：隐藏后 area_1 无图标", #visibleSkills("area_1") == 0)
check("显隐：隐藏不写 staged", next(NS.EditMode.staged) == nil)
check("显隐：隐藏不改 dirty", NS.EditMode.dirty == false)
check("显隐：隐藏不点原生保存/撤销按钮", #(EditModeManagerFrame.setCalls or {}) == savedSetCalls)
check("显隐：隐藏后代理框隐藏", p1.shown == false)

NS.SetAreaHidden("area_3", true)
advance(0.1)
check("显隐：track 容器随之隐藏", track ~= nil and track.shown == false)
NS.SetAreaHidden("area_3", false)
advance(0.1)
check("显隐：track 容器恢复显示", track ~= nil and track.shown == true)
NS.SetAreaHidden("area_1", false)
advance(0.1)
check("显隐：取消隐藏后 area_1 恢复", #visibleSkills("area_1") > 0 and p1.shown == true)

-- 其他布局互不影响
NS.SetAreaHidden("area_4", true)
local origLayoutName = NS.EditMode.library.GetActiveLayoutName
NS.EditMode.library.GetActiveLayoutName = function() return "other" end
check("显隐：其他布局各记各的", NS.IsAreaHidden("area_4") == false)
NS.EditMode.library.GetActiveLayoutName = origLayoutName
check("显隐：原布局仍隐藏", NS.IsAreaHidden("area_4") == true)
NS.SetAreaHidden("area_4", false)
advance(0.1)
check("显隐：取消隐藏移除 hidden 标记", NS.GetAreaLayout("test", "area_4").hidden == nil)

-- 17b. 编辑模式四项显示配置：预览、暂存、保存、撤销
resetState()
setLearned(MAIN_IDS, true)
NS.EditMode.RefreshPreviews()
NS.EditMode.editing = true
NS.EditMode.currentLayout = "test"
NS.EditMode.staged = {}
NS.EditMode.dirty = false
local setMaxCount = areaSetting(p1, "图标限制")
local setAlign = areaSetting(p1, "对齐方式")
local setIconSize = areaSetting(p1, "图标尺寸")
local setSpacing = areaSetting(p1, "图标间距")
editDialog:Update({ parent = p1 })
EditModeManagerFrame.setCalls = {}
setMaxCount.set("test", 8, false)
check("配置：图标限制进入 staged，存档未改",
  NS.EditMode.staged.area_1.maxCount == 8 and DingCharacterDB.areaLayout.test.area_1.maxCount == 2)
check("配置：当前布局读取暂存后的显示值",
  NS.GetAreaDisplay("test", "area_1").maxCount == 8
  and areaSetting(p1, "图标限制").get("test") == 8)
check("配置：已配置图标少于 maxCount 时只画实际配置的 5 枚，不再补位",
  p1.preview ~= nil and #p1.preview.textures == 5)
check("配置：预览全部是实际配置的图标，不再混入客户端占位图标",
  p1.preview.textures[1].texture == 100000 + 1329283
  and p1.preview.textures[5].texture == 100000 + 14177
  and p1.preview.textures[6] == nil)
check("配置：代理宽度按实际 5 枚计算（不再按 maxCount=8 撑开）",
  p1.size[1] == 5 * 50 + 4 * 6, p1.size[1])
check("配置：其他布局不采用当前布局的暂存",
  NS.GetAreaDisplay("other", "area_1").maxCount == 5
  and NS.GetAreaDisplay("other", "area_1").align == "left")
local setUndoAfterConfig = nil
for _, button in ipairs({ editDialog.Buttons:GetChildren() }) do
  if button.layoutIndex == 1 then setUndoAfterConfig = button end
end
check("配置：改设置立即点亮原生保存标志与单区域撤销",
  EditModeManagerFrame.activeChanges == true
  and setUndoAfterConfig ~= nil and setUndoAfterConfig.enabled == true)

setAlign.set("test", "right", false)
check("配置：对齐暂存并同步预览方向",
  NS.EditMode.staged.area_1.align == "right"
  and NS.GetAreaDisplay("test", "area_1").align == "right"
  and p1.preview.textures[1].point.point == "RIGHT"
  and p1.preview.textures[2].point.x == -(50 + 6))

setIconSize.set("test", 40, false)
check("配置：图标尺寸立即重算预览图标与代理宽度",
  p1.preview.textures[1].size[1] == 40
  and p1.size[1] == 5 * 40 + 4 * 6, p1.size[1])

setSpacing.set("test", 2, false)
check("配置：间距立即重算预览位置与代理宽度",
  p1.preview.textures[2].point.x == -(40 + 2)
  and p1.size[1] == 5 * 40 + 4 * 2, p1.size[1])

local trackMax = areaSetting(p3, "图标限制")
local trackAlign = areaSetting(p3, "对齐方式")
local trackSize = areaSetting(p3, "图标尺寸")
local trackSpacing = areaSetting(p3, "图标间距")
trackMax.set("test", 2, false)
trackAlign.set("test", "right", false)
trackSize.set("test", 40, false)
trackSpacing.set("test", 5, false)
NS.RefreshDisplay()
local trackDisplay
for _, entry in ipairs(NS.lastAreas or {}) do
  if entry.area.id == "area_3" then trackDisplay = entry.display end
end
check("配置：实际渲染读到四项暂存值",
  NS.lastAreas[1].display.maxCount == 8
  and NS.lastAreas[1].display.align == "right"
  and NS.lastAreas[1].display.iconSize == 40
  and NS.lastAreas[1].display.spacing == 2)
check("配置：容器同步尺寸、间距、数量上限与锚点",
  trackDisplay ~= nil and trackDisplay.maxCount == 2 and trackDisplay.align == "right"
  and track.layout.elementWidth == 40 and track.layout.elementSpacing == 5
  and track.maxFrameCount == 2 and track.lastPoint.point == "TOPRIGHT")
check("配置：容器预览不反转内部顺序",
  p3.preview ~= nil and #p3.preview.textures == 2
  and p3.preview.textures[1].point.point == "LEFT")

for _, setting in ipairs(areaSettings(p1)) do
  setting.set("test", setting.default, true)
end
check("配置：恢复默认写入暂存",
  NS.EditMode.staged.area_1.maxCount == 5
  and NS.EditMode.staged.area_1.align == "left"
  and NS.EditMode.staged.area_1.iconSize == 50
  and NS.EditMode.staged.area_1.spacing == 6)
check("配置：恢复默认后图标限制回到 5 和配置图标",
  NS.GetAreaDisplay("test", "area_1").maxCount == 5
  and #p1.preview.textures == 5
  and p1.preview.textures[1].point.point == "LEFT")
NS.EditMode.UndoRegion("area_3")
NS.EditMode.OnNativeSave()
check("配置：保存提交 4 项，图标限制写入默认值 5",
  DingCharacterDB.areaLayout.test.area_1.maxCount == 5
  and DingCharacterDB.areaLayout.test.area_1.align == "left"
  and DingCharacterDB.areaLayout.test.area_1.iconSize == 50
  and DingCharacterDB.areaLayout.test.area_1.spacing == 6
  and next(NS.EditMode.staged) == nil and NS.EditMode.dirty == false)

setAlign.set("test", "right", false)
setMaxCount.set("test", 3, false)
check("配置：保存后新调整仍只进暂存",
  NS.EditMode.staged.area_1.maxCount == 3
  and DingCharacterDB.areaLayout.test.area_1.maxCount == 5
  and #p1.preview.textures == 3)
NS.EditMode.UndoRegion("area_1")
check("配置：单区域撤销恢复存档值、预览和数量",
  NS.EditMode.staged.area_1 == nil
  and NS.GetAreaDisplay("test", "area_1").align == "left"
  and NS.GetAreaDisplay("test", "area_1").maxCount == 5
  and #p1.preview.textures == 5 and p1.preview.textures[1].point.point == "LEFT")

setAlign.set("test", "right", false)
setIconSize.set("test", 40, false)
areaSetting(p2, "对齐方式").set("test", "right", false)
NS.EditMode.OnNativeRevert()
check("配置：全部撤销恢复所有区域的存档显示值",
  next(NS.EditMode.staged) == nil
  and NS.GetAreaDisplay("test", "area_1").align == "left"
  and NS.GetAreaDisplay("test", "area_1").iconSize == 50
  and NS.GetAreaDisplay("test", "area_2").align == "left"
  and p1.preview.textures[1].size[1] == 50
  and p1.preview.textures[1].point.point == "LEFT")

setAlign.set("test", "right", false)
setMaxCount.set("test", 4, false)
check("配置：退出前暂存已影响预览", #p1.preview.textures == 4)
NS.EditMode.OnExit()
advance(0.1)
check("配置：未保存退出恢复存档显示、预览与数量",
  NS.EditMode.editing == false and next(NS.EditMode.staged) == nil
  and NS.GetAreaDisplay("test", "area_1").align == "left"
  and NS.GetAreaDisplay("test", "area_1").maxCount == 5
  and #p1.preview.textures == 5 and p1.preview.textures[1].point.point == "LEFT")

-- 18. 布局生命周期：数据操作与原生钩子/回调
local lifecycleOrigActive = NS.EditMode.library.GetActiveLayoutName
local lifecycleOrigTest = DingCharacterDB.areaLayout.test
local lifecycleAreas = NS.GetCharacterDB().areas
local lifecycleArea1 = lifecycleAreas[1]
local lifecycleSkills = lifecycleArea1.skills
local lifecycleSource = {
  area_1 = {
    position = { point = "CENTER", x = 321, y = -45 },
    maxCount = 2, align = "center", iconSize = 44, spacing = 5, hidden = true,
    extra = { tags = { "a", "b" } },
  },
  area_2 = { align = "right" },
}
DingCharacterDB.areaLayout["来源"] = lifecycleSource
DingCharacterDB.areaLayout["目标"] = {
  area_1 = { maxCount = 99 },
  area_4 = { align = "right" },
}
check("布局数据：复制返回成功", NS.LayoutData.Copy("来源", "目标") == true)
local copiedLayout = DingCharacterDB.areaLayout["目标"]
check("布局数据：复制覆盖旧目标并带全部字段",
  copiedLayout.area_4 == nil and copiedLayout.area_1.maxCount == 2
  and copiedLayout.area_1.hidden == true and copiedLayout.area_2.align == "right"
  and copiedLayout.area_1.extra.tags[2] == "b")
check("布局数据：复制深拷贝嵌套表",
  copiedLayout ~= lifecycleSource and copiedLayout.area_1 ~= lifecycleSource.area_1
  and copiedLayout.area_1.position ~= lifecycleSource.area_1.position
  and copiedLayout.area_1.extra ~= lifecycleSource.area_1.extra)
copiedLayout.area_1.maxCount = 1
copiedLayout.area_1.position.x = 1
check("布局数据：改副本不影响来源",
  lifecycleSource.area_1.maxCount == 2 and lifecycleSource.area_1.position.x == 321)
DingCharacterDB.areaLayout["空目标"] = { area_1 = { maxCount = 77 } }
NS.LayoutData.Copy(nil, "空目标")
check("布局数据：无来源时清空目标", DingCharacterDB.areaLayout["空目标"] == nil)
NS.LayoutData.Copy("不存在", "空目标不存在")
check("布局数据：来源无记录时不创建空表", DingCharacterDB.areaLayout["空目标不存在"] == nil)

local movingLayout = { area_1 = { position = { point = "CENTER", x = 456, y = 0 } } }
DingCharacterDB.areaLayout["旧名"] = movingLayout
DingCharacterDB.areaLayout["新名"] = { area_1 = { maxCount = 88 } }
check("布局数据：重命名返回成功", NS.LayoutData.Rename("旧名", "新名") == true)
check("布局数据：重命名迁移整份并覆盖陈旧目标",
  DingCharacterDB.areaLayout["旧名"] == nil
  and DingCharacterDB.areaLayout["新名"] == movingLayout
  and movingLayout.area_1.maxCount == nil)
DingCharacterDB.areaLayout["无来源的新名"] = { area_1 = { maxCount = 71 } }
NS.LayoutData.Rename("没有旧名", "无来源的新名")
check("布局数据：旧名无记录时清掉目标陈旧记录", DingCharacterDB.areaLayout["无来源的新名"] == nil)
NS.LayoutData.Delete("新名")
check("布局数据：删除只清指定布局",
  DingCharacterDB.areaLayout["新名"] == nil and DingCharacterDB.areaLayout["来源"] == lifecycleSource)
check("布局数据：不动区域/技能/账号数据",
  NS.GetCharacterDB().areas == lifecycleAreas and lifecycleAreas[1].skills == lifecycleSkills
  and DingDB.areaLayout == nil)

DingCharacterDB.areaLayout.test = {
  area_1 = {
    position = { point = "CENTER", x = 321, y = -45 },
    maxCount = 2, align = "center", iconSize = 44, spacing = 5,
  },
  area_2 = { align = "left" }, area_3 = { align = "left" }, area_4 = { align = "left" },
}
NATIVE_LAYOUTS = { { layoutName = "test" }, { layoutName = "来源" } }
NS.EditMode.library.GetActiveLayoutName = function() return "test" end
NS.EditMode.editing = false
NS.EditMode.currentLayout = nil
NS.EditMode.ApplyLayout("test")
local lifecycleStaged = { area_1 = { maxCount = 8 } }
NS.EditMode.staged = lifecycleStaged
NS.EditMode.dirty = true
local lifecycleSetCalls = #(EditModeManagerFrame.setCalls or {})

-- 普通新建：来源 = 打开对话框时的当前布局；覆盖目标陈旧数据。
DingCharacterDB.areaLayout["新建"] = { area_1 = { maxCount = 99 }, staleOnly = { align = "right" } }
fireHook("ShowNewLayoutDialog", EditModeManagerFrame)
NATIVE_LAYOUTS[#NATIVE_LAYOUTS + 1] = { layoutName = "新建" }
NS.EditMode.library.GetActiveLayoutName = function() return "新建" end
p1.lastPoint = nil
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "新建" }, 0, "新建", false)
local ordinaryNew = DingCharacterDB.areaLayout["新建"]
check("布局新建：复制当前布局并覆盖目标陈旧数据",
  ordinaryNew ~= nil and ordinaryNew.staleOnly == nil
  and ordinaryNew.area_1.maxCount == 2 and ordinaryNew.area_1.iconSize == 44
  and ordinaryNew.area_1.position.x == 321 and ordinaryNew.area_1.hidden == nil)
check("布局新建：新布局是当前布局时补应用", p1.lastPoint ~= nil and p1.lastPoint.x == 321)
check("布局新建：来源布局仍独立",
  DingCharacterDB.areaLayout.test.area_1.position.x == 321
  and ordinaryNew ~= DingCharacterDB.areaLayout.test
  and ordinaryNew.area_1 ~= DingCharacterDB.areaLayout.test.area_1)

-- 显式复制：来源覆盖当前布局；目标旧记录被清掉。
lifecycleSource.area_1.maxCount = 4
lifecycleSource.area_1.position.x = 555
DingCharacterDB.areaLayout["复制品"] = { area_1 = { maxCount = 77 }, area_4 = { align = "right" } }
NS.EditMode.library.GetActiveLayoutName = function() return "新建" end
fireHook("ShowNewLayoutDialog", EditModeManagerFrame, { layoutName = "来源" })
NATIVE_LAYOUTS[#NATIVE_LAYOUTS + 1] = { layoutName = "复制品" }
NS.EditMode.library.GetActiveLayoutName = function() return "复制品" end
p1.lastPoint = nil
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "复制品" }, 0, "复制品", false)
local duplicatedLayout = DingCharacterDB.areaLayout["复制品"]
check("布局复制：显式来源优先于当前布局",
  duplicatedLayout ~= nil and duplicatedLayout.area_1.maxCount == 4
  and duplicatedLayout.area_1.position.x == 555 and duplicatedLayout.area_4 == nil)
check("布局复制：新布局成为当前后应用新数据", p1.lastPoint ~= nil and p1.lastPoint.x == 555)

-- 取消不留下来源：下一次普通新建必须重新取当时活动布局。
NS.EditMode.library.GetActiveLayoutName = function() return "新建" end
fireHook("ShowNewLayoutDialog", EditModeManagerFrame, { layoutName = "来源" })
NS.EditMode.library.GetActiveLayoutName = function() return "test" end
fireHook("ShowNewLayoutDialog", EditModeManagerFrame)
NATIVE_LAYOUTS[#NATIVE_LAYOUTS + 1] = { layoutName = "取消后新" }
NS.EditMode.library.GetActiveLayoutName = function() return "取消后新" end
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "取消后新" }, 0, "取消后新", false)
local afterCancel = DingCharacterDB.areaLayout["取消后新"]
check("布局新建：取消后下一次打开重新取当前布局",
  afterCancel ~= nil and afterCancel.area_1.maxCount == 2
  and afterCancel.area_1.position.x == 321)

-- 导入分支不复制 Ding 数据；同名旧记录也必须清掉，导入数据留给第 4 条。
DingCharacterDB.areaLayout["导入物"] = { area_1 = { maxCount = 77 }, area_4 = { align = "right" } }
NATIVE_LAYOUTS[#NATIVE_LAYOUTS + 1] = { layoutName = "导入物" }
NS.EditMode.library.GetActiveLayoutName = function() return "导入物" end
p1.lastPoint = nil
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "导入物" }, 0, "导入物", true)
check("布局导入：不复制任何 Ding 数据并清掉同名旧记录", DingCharacterDB.areaLayout["导入物"] == nil)
check("布局导入：新布局按默认值应用", p1.lastPoint ~= nil and p1.lastPoint.x == 0 and p1.lastPoint.y == 0)

-- 来源没有 areaLayout：目标清空，走默认值。
DingCharacterDB.areaLayout["空来源新"] = { area_1 = { maxCount = 55 } }
NS.EditMode.library.GetActiveLayoutName = function() return "空来源" end
fireHook("ShowNewLayoutDialog", EditModeManagerFrame)
NATIVE_LAYOUTS[#NATIVE_LAYOUTS + 1] = { layoutName = "空来源新" }
NS.EditMode.library.GetActiveLayoutName = function() return "空来源新" end
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "空来源新" }, 0, "空来源新", false)
check("布局新建：来源没有记录时不给目标留陈旧数据", DingCharacterDB.areaLayout["空来源新"] == nil)

-- 原生布局尚未出现在列表：不做猜测写入。
DingCharacterDB.areaLayout["尚未出现"] = { area_1 = { maxCount = 66 } }
fireHook("ShowNewLayoutDialog", EditModeManagerFrame)
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "尚未出现" }, 0, "尚未出现", false)
check("布局新建：原生查不到新布局时不写入", DingCharacterDB.areaLayout["尚未出现"].area_1.maxCount == 66)

-- 重命名：按库回调迁移；成为当前布局时由 layout 回调应用。
DingCharacterDB.areaLayout["新建"].area_1.position.x = 222
DingCharacterDB.areaLayout["改名后"] = { area_1 = { maxCount = 88 } }
NS.EditMode.library.GetActiveLayoutName = function() return "新建" end
local renamedLayout = DingCharacterDB.areaLayout["新建"]
fireLibCallback("rename", "新建", "改名后", 2)
check("布局重命名：旧名清掉、新名接管原数据并覆盖陈旧记录",
  DingCharacterDB.areaLayout["新建"] == nil and DingCharacterDB.areaLayout["改名后"] == renamedLayout
  and renamedLayout.area_1.maxCount == 2 and renamedLayout.area_1.position.x == 222)
check("布局重命名：回调早于 layout 回调时也立即应用迁移数据", p1.lastPoint ~= nil and p1.lastPoint.x == 222)
NS.EditMode.library.GetActiveLayoutName = function() return "改名后" end
NS.EditMode.OnLayout("改名后")
advance(0.1)
check("布局重命名：随后到达的 layout 回调仍落在新名", p1.lastPoint ~= nil and p1.lastPoint.x == 222)
DingCharacterDB.areaLayout["旧名不在"] = { area_1 = { maxCount = 71 } }
fireLibCallback("rename", "没有的旧名", "旧名不在", 2)
check("布局重命名：旧名没有记录时清掉目标陈旧数据", DingCharacterDB.areaLayout["旧名不在"] == nil)

-- 删除：清当前名；之后同名新建只能用来源数据，不会复活旧记录。
local untouchedLayout = DingCharacterDB.areaLayout["取消后新"]
fireLibCallback("delete", "改名后")
check("布局删除：只清被删布局的 Ding 数据",
  DingCharacterDB.areaLayout["改名后"] == nil
  and DingCharacterDB.areaLayout["取消后新"] == untouchedLayout)
NATIVE_LAYOUTS = { { layoutName = "test" }, { layoutName = "来源" }, { layoutName = "取消后新" } }
NS.EditMode.library.GetActiveLayoutName = function() return "test" end
NS.EditMode.currentLayout = nil
NS.EditMode.OnLayout("test")
fireHook("ShowNewLayoutDialog", EditModeManagerFrame)
NATIVE_LAYOUTS[#NATIVE_LAYOUTS + 1] = { layoutName = "改名后" }
NS.EditMode.library.GetActiveLayoutName = function() return "改名后" end
fireHook("MakeNewLayout", EditModeManagerFrame, { layoutName = "改名后" }, 0, "改名后", false)
local recreatedLayout = DingCharacterDB.areaLayout["改名后"]
check("布局同名重建：从来源取值，不复用删除前的记录",
  recreatedLayout ~= nil and recreatedLayout.area_1.position.x == 321
  and recreatedLayout.area_1.maxCount == 2 and recreatedLayout.area_1.position.x ~= 222)

check("布局生命周期：不碰 staged/dirty/原生保存标志",
  NS.EditMode.staged == lifecycleStaged and NS.EditMode.dirty == true
  and #(EditModeManagerFrame.setCalls or {}) == lifecycleSetCalls)
check("布局生命周期：全程不动区域/技能/账号数据",
  NS.GetCharacterDB().areas == lifecycleAreas and lifecycleAreas[1].skills == lifecycleSkills
  and DingDB.areaLayout == nil)

-- 还原普通回归所需的状态。
local lifecycleKeys = {}
for key in pairs(DingCharacterDB.areaLayout) do lifecycleKeys[#lifecycleKeys + 1] = key end
for _, key in ipairs(lifecycleKeys) do DingCharacterDB.areaLayout[key] = nil end
DingCharacterDB.areaLayout.test = lifecycleOrigTest
NATIVE_LAYOUTS = { { layoutName = "test" } }
NS.EditMode.library.GetActiveLayoutName = lifecycleOrigActive
NS.EditMode.currentLayout = nil
NS.EditMode.editing = false
NS.EditMode.staged = {}
NS.EditMode.dirty = false
NS.EditMode.ApplyLayout("test")
advance(0.1)

-- 19. 命令不报错
do
  local paladinCases = {
    { id = "holy_strike", name = "神圣打击", group = "general", order = 1,
      spells = { 678, 679, 680, 1866, 2495, 5569, 10332, 10333 } },
    { id = "judgement", name = "审判", group = "general", order = 2, spells = { 20271 } },
    { id = "consecration", name = "奉献", group = "general", order = 3,
      spells = { 20116, 20922, 20923, 20924, 26573 } },
    { id = "hammer_of_justice", name = "制裁之锤", group = "general", order = 6,
      spells = { 853, 5588, 5589, 10308 } },
    { id = "swift_judgement", name = "迅捷审判", group = 11541, order = 1, spells = { 1310994 } },
    { id = "holy_shield", name = "神圣之盾", group = 11541, order = 2,
      spells = { 20925, 20927, 20928, 1239570 } },
  }
  local paladin = NS.classRules.PALADIN
  local count = 0
  if paladin and paladin.skills then
    for _ in pairs(paladin.skills) do count = count + 1 end
  end
  check("圣骑士：静态技能池 9 个", count == 9, count)
  local function sameList(a, b)
    if type(a) ~= "table" or #a ~= #b then return false end
    for i, v in ipairs(b) do if a[i] ~= v then return false end end
    return true
  end
  for _, case in ipairs(paladinCases) do
    local skill = paladin and paladin.skills and paladin.skills[case.id]
    local ready = skill and skill.modes and skill.modes.ready
    local modeCount = 0
    if skill then for _ in pairs(skill.modes or {}) do modeCount = modeCount + 1 end end
    check("圣骑士：" .. case.name .. " 静态数据与分组",
      skill ~= nil and skill.id == case.id and skill.name == case.name
      and skill.group == case.group and skill.order == case.order
      and modeCount == 1 and skill.modes.cooldown == nil
      and skill.modes.missing == nil and skill.modes.selfbuff == nil
      and skill.modes.targetdebuff == nil and sameList(skill.spells, case.spells))
    check("圣骑士：" .. case.name .. " 就绪条件为战斗中/敌方目标/可用",
      ready ~= nil and ready.combat == "combat" and ready.needTarget == "enemy"
      and ready.usable == true and ready.special == nil
      and ready.description == "冷却就绪，技能可用，战斗中，目标可攻击时显示")

    resetState()
    for _, spellId in ipairs(case.spells) do LEARNED[spellId] = true end
    NS.skillLearned[case.id] = true
    IN_COMBAT = true
    setUnit("target", "GUID-PALADIN", "圣骑士目标")
    CD_READY = true
    SPELL_USABLE[case.spells[1]] = true
    local function visible()
      return NS.IsSkillModeVisible(skill, "ready", ready)
    end
    check("圣骑士：" .. case.name .. " 条件满足时显示", visible() == true)
    IN_COMBAT = false
    check("圣骑士：" .. case.name .. " 非战斗隐藏", visible() == false)
    IN_COMBAT = true
    UNITS = {}
    check("圣骑士：" .. case.name .. " 无目标隐藏", visible() == false)
    setUnit("target", "GUID-PALADIN", "圣骑士目标")
    CAN_ATTACK = false
    check("圣骑士：" .. case.name .. " 非敌对目标隐藏", visible() == false)
    CAN_ATTACK = true
    SPELL_USABLE[case.spells[1]] = false
    check("圣骑士：" .. case.name .. " 不可用时隐藏", visible() == false)
    SPELL_USABLE[case.spells[1]] = true
    SPELL_NO_POWER[case.spells[1]] = true
    check("圣骑士：" .. case.name .. " noPower 时隐藏", visible() == false)
    SPELL_NO_POWER[case.spells[1]] = nil
    CD_READY = false
    check("圣骑士：" .. case.name .. " 冷却中隐藏", visible() == false)
    CD_READY = true
    for _, spellId in ipairs(case.spells) do LEARNED[spellId] = false end
    NS.skillLearned[case.id] = nil
    check("圣骑士：" .. case.name .. " 未学会时隐藏", visible() == false)
    for _, spellId in ipairs(case.spells) do LEARNED[spellId] = nil end
    NS.skillLearned[case.id] = nil
  end
  resetState()
  for _, skill in ipairs(NS.Areas.Skills()) do
    setSkillLearned(skill, true)
  end
  NS.RefreshLearned()
  NS.RefreshDisplay()
end

do
  local paladin = NS.classRules.PALADIN
  local skill = paladin and paladin.skills and paladin.skills.righteous_fury
  local mode = skill and skill.modes and skill.modes.missing
  local modeCount = 0
  if skill then for _ in pairs(skill.modes or {}) do modeCount = modeCount + 1 end end
  local spellsOk = skill ~= nil and type(skill.spells) == "table"
    and #skill.spells == 1 and skill.spells[1] == 25780
  check("圣骑士：正义之怒静态数据与防护分组",
    skill ~= nil and skill.id == "righteous_fury" and skill.name == "正义之怒"
    and skill.group == 11541 and skill.order == 3 and modeCount == 1 and spellsOk)
  check("圣骑士：正义之怒空缺条件",
    mode ~= nil and mode.combat == "all" and mode.needTarget == "enemy"
    and mode.usable == false and mode.special == "righteous_fury_missing"
    and mode.description == "目标可攻击，自身没有正义之怒时显示"
    and mode.cdmWarning == "需要在暴雪CDM配置正义之怒监控才生效")
  local cdmDef = paladin and paladin.cdmAuras and paladin.cdmAuras.righteous_fury
  check("圣骑士：正义之怒 CDM 定义",
    cdmDef ~= nil and cdmDef.cooldownID == 200289
    and cdmDef.unit == "player" and type(cdmDef.ids) == "table"
    and #cdmDef.ids == 1 and cdmDef.ids[1] == 25780)
  local condition = paladin and paladin.conditions and paladin.conditions.righteous_fury_missing
  check("圣骑士：正义之怒空缺声明",
    condition ~= nil and type(condition.cdm) == "table" and #condition.cdm == 1
    and condition.cdm[1].name == "righteous_fury" and condition.cdm[1].present == false)

  resetState()
  local originalUnitClass = UnitClass
  UnitClass = function() return "Paladin", "PALADIN", 2 end
  LEARNED[25780] = true
  NS.skillLearned.righteous_fury = nil
  local furyFrame = {
    cooldownID = 200289,
    cooldownInfo = { spellID = 25780, linkedSpellIDs = { 25780 } },
    isActive = false,
    auraDataUnit = nil,
  }
  table.insert(BuffBarCooldownViewer.itemFramePool.items, furyFrame)
  NS.ResetCDMCache()
  local function visible()
    return NS.IsSkillModeVisible(skill, "missing", mode)
  end

  IN_COMBAT = true
  setUnit("target", "GUID-FURY", "正义之怒目标")
  SPELL_USABLE[25780] = false
  SPELL_NO_POWER[25780] = true
  CD_READY = false
  check("圣骑士：正义之怒 CDM 明确无、有敌人时显示，不检查可用性", visible() == true)
  IN_COMBAT = false
  check("圣骑士：正义之怒脱战仍显示", visible() == true)
  IN_COMBAT = true
  UNITS = {}
  check("圣骑士：正义之怒无目标隐藏", visible() == false)
  setUnit("target", "GUID-FURY", "正义之怒目标")
  CAN_ATTACK = false
  check("圣骑士：正义之怒非敌对目标隐藏", visible() == false)
  CAN_ATTACK = true
  TARGET_DEAD = true
  check("圣骑士：正义之怒死亡目标隐藏", visible() == false)
  TARGET_DEAD = false

  furyFrame.auraDataUnit = "player"
  NS.ResetCDMCache()
  check("圣骑士：正义之怒自身存在时隐藏", visible() == false)
  furyFrame.auraDataUnit = "target"
  NS.ResetCDMCache()
  check("圣骑士：正义之怒 target 单位不算自身存在", visible() == true)
  for i, frame in ipairs(BuffBarCooldownViewer.itemFramePool.items) do
    if frame == furyFrame then
      table.remove(BuffBarCooldownViewer.itemFramePool.items, i)
      break
    end
  end
  NS.ResetCDMCache()
  check("圣骑士：正义之怒 CDM 读不到时隐藏", visible() == false)
  LEARNED[25780] = false
  NS.skillLearned.righteous_fury = nil
  check("圣骑士：正义之怒未学会时隐藏", visible() == false)
  LEARNED[25780] = nil
  NS.skillLearned.righteous_fury = nil
  UnitClass = originalUnitClass

  resetState()
  for _, rogueSkill in ipairs(NS.Areas.Skills()) do
    setSkillLearned(rogueSkill, true)
  end
  NS.RefreshLearned()
  NS.RefreshDisplay()
end

do
  local paladin = NS.classRules.PALADIN
  local skill = paladin and paladin.skills and paladin.skills.blessings
  local mode = skill and skill.modes and skill.modes.missing
  local expected = {
    19740, 19742, 19834, 19835, 19836, 19837, 19838, 19850, 19852, 19853, 19854,
    20217, 25290, 25291, 25782, 25894, 25898, 25916, 25918,
  }
  local function sameList(a, b)
    if type(a) ~= "table" or #a ~= #b then return false end
    for i, v in ipairs(b) do if a[i] ~= v then return false end end
    return true
  end
  local modeCount = 0
  if skill then for _ in pairs(skill.modes or {}) do modeCount = modeCount + 1 end end
  check("祝福：静态数据与通用分组",
    skill ~= nil and skill.id == "blessings" and skill.name == "祝福"
    and skill.group == "general" and skill.order == 4 and skill.texture == 135995
    and skill.learnedSpell == nil and modeCount == 1
    and sameList(skill.spells, expected))
  check("祝福：只在非战斗、敌方目标下空缺提醒",
    mode ~= nil and mode.combat == "out" and mode.needTarget == "enemy"
    and mode.usable == false and mode.special == "blessings_missing"
    and mode.description == "非战斗，目标可攻击，自身没有力量祝福、王者祝福、智慧祝福时显示"
    and mode.cdmWarning == nil)
  local condition = paladin and paladin.conditions and paladin.conditions.blessings_missing
  local auraCheck = condition and condition.auras and condition.auras[1]
  check("祝福：空缺声明为 player 的 19 个法术都不存在",
    auraCheck ~= nil and auraCheck.unit == "player" and auraCheck.present == false
    and sameList(auraCheck.ids, expected))
  check("祝福：不依赖 CDM",
    paladin ~= nil and paladin.cdmAuras ~= nil and paladin.cdmAuras.blessings == nil)

  local function resetBlessingLearned()
    for _, spellId in ipairs(expected) do LEARNED[spellId] = false end
    NS.skillLearned.blessings = nil
  end
  resetBlessingLearned()
  check("祝福：全部未学会时未学会", NS.IsSkillLearned(skill) == false)
  LEARNED[25898] = true
  check("祝福：只学会强效王者也算已学会", NS.IsSkillLearned(skill) == true)
  LEARNED[25898] = false
  LEARNED[19740] = true
  check("祝福：只学会力量祝福 1 级也算已学会", NS.IsSkillLearned(skill) == true)
  resetBlessingLearned()

  resetState()
  local originalUnitClass = UnitClass
  UnitClass = function() return "Paladin", "PALADIN", 2 end
  LEARNED[19740] = true
  NS.skillLearned.blessings = nil
  UNIT_AURAS = {}
  AURAS_ARE_SECRET = false
  IN_COMBAT = false
  setUnit("target", "GUID-BLESS", "祝福目标")
  CAN_ATTACK, IS_FRIEND, TARGET_DEAD = true, false, false
  SPELL_USABLE[19740] = false
  SPELL_NO_POWER[19740] = true
  local originalGetAura = C_UnitAuras.GetUnitAuraBySpellID
  local auraReads = 0
  C_UnitAuras.GetUnitAuraBySpellID = function(unit, spellId)
    auraReads = auraReads + 1
    return originalGetAura(unit, spellId)
  end
  local function visible()
    return NS.IsSkillModeVisible(skill, "missing", mode)
  end

  check("祝福：非战斗、敌方目标、无祝福时显示，不检查可用性", visible() == true)
  local readsBeforeCombat = auraReads
  IN_COMBAT = true
  check("祝福：战斗中隐藏", visible() == false)
  check("祝福：战斗中不读取自身光环", auraReads == readsBeforeCombat)
  IN_COMBAT = false
  UNITS = {}
  check("祝福：无目标隐藏", visible() == false)
  setUnit("target", "GUID-BLESS", "祝福目标")
  CAN_ATTACK = false
  check("祝福：非敌对目标隐藏", visible() == false)
  CAN_ATTACK = true
  TARGET_DEAD = true
  check("祝福：死亡目标隐藏", visible() == false)
  TARGET_DEAD = false

  UNIT_AURAS = { player = { [20217] = {} } }
  check("祝福：普通王者存在时隐藏", visible() == false)
  UNIT_AURAS = { player = { [25898] = {} } }
  check("祝福：强效王者存在时隐藏", visible() == false)
  UNIT_AURAS = { player = { [25916] = {} } }
  check("祝福：强效力量存在时隐藏", visible() == false)
  UNIT_AURAS = { player = { [25918] = {} } }
  check("祝福：强效智慧存在时隐藏", visible() == false)
  UNIT_AURAS = { player = {}, target = { [20217] = {} } }
  check("祝福：只看 player 光环，目标身上的祝福不算", visible() == true)
  UNIT_AURAS = {}

  AURAS_ARE_SECRET = true
  local readsBeforeSecret = auraReads
  check("祝福：光环受限时隐藏", visible() == false)
  check("祝福：受限时不调用 GetUnitAuraBySpellID", auraReads == readsBeforeSecret)
  AURAS_ARE_SECRET = false

  C_UnitAuras.GetUnitAuraBySpellID = function() error("boom") end
  check("祝福：光环读取报错时隐藏", visible() == false)
  C_UnitAuras.GetUnitAuraBySpellID = nil
  check("祝福：光环 API 不可用时隐藏", visible() == false)
  C_UnitAuras.GetUnitAuraBySpellID = originalGetAura

  LEARNED[19740] = false
  NS.skillLearned.blessings = nil
  check("祝福：未学会时隐藏", visible() == false)

  for _, spellId in ipairs(expected) do LEARNED[spellId] = nil end
  NS.skillLearned.blessings = nil
  UNIT_AURAS = {}
  AURAS_ARE_SECRET = false
  UnitClass = originalUnitClass
  resetState()
  for _, rogueSkill in ipairs(NS.Areas.Skills()) do
    setSkillLearned(rogueSkill, true)
  end
  NS.RefreshLearned()
  NS.RefreshDisplay()
end

do
  local paladin = NS.classRules.PALADIN
  local skill = paladin and paladin.skills and paladin.skills.seals
  local mode = skill and skill.modes and skill.modes.missing
  local expected = {
    20154, 20162, 20163, 20164, 20165, 20166, 20287, 20288, 20289, 20290, 20291,
    20292, 20293, 20305, 20306, 20307, 20308, 20347, 20348, 20349, 20356, 20357,
    20375, 20419, 20421, 20422, 20423, 20915, 20918, 20919, 20920, 21082, 21084,
    407798, 407799, 1311649, 1311656,
  }
  local function sameList(a, b)
    if type(a) ~= "table" or #a ~= #b then return false end
    for i, v in ipairs(b) do if a[i] ~= v then return false end end
    return true
  end
  local modeCount = 0
  if skill then for _ in pairs(skill.modes or {}) do modeCount = modeCount + 1 end end
  check("圣印：静态数据与通用分组",
    skill ~= nil and skill.id == "seals" and skill.name == "圣印"
    and skill.group == "general" and skill.order == 5 and skill.texture == 1030100
    and skill.learnedSpell == nil and modeCount == 1
    and sameList(skill.spells, expected))
  check("圣印：只在空缺模式、目标可攻击时提醒",
    mode ~= nil and mode.combat == "all" and mode.needTarget == "enemy"
    and mode.usable == false and mode.special == "seals_missing"
    and mode.description == "目标可攻击，自身没有圣印时显示"
    and mode.cdmWarning == "需要在暴雪CDM配置圣印监控才生效")
  local cdmDef = paladin and paladin.cdmAuras and paladin.cdmAuras.seals
  check("圣印：CDM 定义使用通用圣印条目",
    cdmDef ~= nil and cdmDef.cooldownID == 200340
    and cdmDef.unit == "player" and type(cdmDef.ids) == "table"
    and #cdmDef.ids == 1 and cdmDef.ids[1] == 1323522)
  local condition = paladin and paladin.conditions and paladin.conditions.seals_missing
  check("圣印：空缺声明为 CDM 圣印条目明确不存在",
    condition ~= nil and type(condition.cdm) == "table" and #condition.cdm == 1
    and condition.cdm[1].name == "seals" and condition.cdm[1].present == false
    and condition.auras == nil)

  local function resetSealLearned()
    for _, spellId in ipairs(expected) do LEARNED[spellId] = false end
    NS.skillLearned.seals = nil
  end
  resetSealLearned()
  check("圣印：全部未学会时未学会", NS.IsSkillLearned(skill) == false)
  LEARNED[20154] = true
  check("圣印：只学会正义圣印 1 级也算已学会", NS.IsSkillLearned(skill) == true)
  LEARNED[20154] = false
  LEARNED[1311649] = true
  check("圣印：只学会新增的愤怒圣印等级也算已学会", NS.IsSkillLearned(skill) == true)
  resetSealLearned()

  resetState()
  local originalUnitClass = UnitClass
  UnitClass = function() return "Paladin", "PALADIN", 2 end
  LEARNED[20154] = true
  NS.skillLearned.seals = nil
  local sealFrame = {
    cooldownID = 200340,
    cooldownInfo = { spellID = 1323522, linkedSpellIDs = { 1323522, 20165, 20166 } },
    isActive = false,
    auraDataUnit = nil,
  }
  table.insert(BuffIconCooldownViewer.itemFramePool.items, sealFrame)
  NS.ResetCDMCache()
  local function visible()
    return NS.IsSkillModeVisible(skill, "missing", mode)
  end

  IN_COMBAT = true
  setUnit("target", "GUID-SEALS", "圣印目标")
  SPELL_USABLE[20154] = false
  SPELL_NO_POWER[20154] = true
  CD_READY = false
  check("圣印：CDM 明确无、有敌人时显示，不检查可用性", visible() == true)
  IN_COMBAT = false
  check("圣印：脱战仍显示", visible() == true)
  IN_COMBAT = true
  UNITS = {}
  check("圣印：无目标隐藏", visible() == false)
  setUnit("target", "GUID-SEALS", "圣印目标")
  CAN_ATTACK = false
  check("圣印：非敌对目标隐藏", visible() == false)
  CAN_ATTACK = true
  TARGET_DEAD = true
  check("圣印：死亡目标隐藏", visible() == false)
  TARGET_DEAD = false

  sealFrame.auraDataUnit = "player"
  NS.ResetCDMCache()
  check("圣印：任意圣印存在时隐藏", visible() == false)
  sealFrame.auraDataUnit = "target"
  NS.ResetCDMCache()
  check("圣印：target 单位不算自身存在", visible() == true)
  sealFrame.auraDataUnit = nil
  NS.ResetCDMCache()
  check("圣印：auraDataUnit 清空后恢复空缺提醒", visible() == true)
  for i, frame in ipairs(BuffIconCooldownViewer.itemFramePool.items) do
    if frame == sealFrame then
      table.remove(BuffIconCooldownViewer.itemFramePool.items, i)
      break
    end
  end
  NS.ResetCDMCache()
  check("圣印：CDM 读不到时隐藏", visible() == false)

  local essentialFrame = {
    cooldownID = 200339,
    cooldownInfo = { spellID = 1323522, linkedSpellIDs = { 1323522, 20165, 20166 } },
    isActive = true,
    auraDataUnit = "player",
  }
  table.insert(EssentialCooldownViewer.itemFramePool.items, essentialFrame)
  NS.ResetCDMCache()
  check("圣印：命中 category 0 条目时同样按 auraDataUnit 判存在", visible() == false)
  essentialFrame.auraDataUnit = nil
  NS.ResetCDMCache()
  check("圣印：category 0 条目无自身光环时显示空缺提醒", visible() == true)
  for i, frame in ipairs(EssentialCooldownViewer.itemFramePool.items) do
    if frame == essentialFrame then
      table.remove(EssentialCooldownViewer.itemFramePool.items, i)
      break
    end
  end
  NS.ResetCDMCache()

  LEARNED[20154] = false
  NS.skillLearned.seals = nil
  check("圣印：未学会时隐藏", visible() == false)

  for _, spellId in ipairs(expected) do LEARNED[spellId] = nil end
  NS.skillLearned.seals = nil
  NS.ResetCDMCache()
  UnitClass = originalUnitClass
  resetState()
  for _, rogueSkill in ipairs(NS.Areas.Skills()) do
    setSkillLearned(rogueSkill, true)
  end
  NS.RefreshLearned()
  NS.RefreshDisplay()
end

do
  local warlock = NS.classRules.WARLOCK
  local skill = warlock and warlock.skills and warlock.skills.shadow_trance
  local mode = skill and skill.modes and skill.modes.selfbuff
  local talent = warlock and warlock.talents and warlock.talents.nightfall
  local modeCount = 0
  if skill then for _ in pairs(skill.modes or {}) do modeCount = modeCount + 1 end end
  check("术士：暗影冥思静态数据与痛苦分组",
    skill ~= nil and skill.id == "shadow_trance" and skill.name == "暗影冥思" and skill.group == 11629
    and skill.order == 1 and skill.learnedTalent == "nightfall"
    and modeCount == 1 and skill.modes.ready == nil and skill.modes.cooldown == nil
    and skill.modes.missing == nil and skill.modes.targetdebuff == nil
    and skill.spells == nil and skill.learnedSpell == nil and skill.texture == nil)
  local aurasOk = mode ~= nil and type(mode.auraIDs) == "table"
    and #mode.auraIDs == 1 and mode.auraIDs[1] == 17941
  check("术士：暗影冥思只追踪自身光环 17941",
    aurasOk and mode.description == "获得暗影冥思效果时显示，暗影箭施放或效果结束即消失")
  check("术士：夜幕天赋节点",
    talent ~= nil and talent.treeID == 1116 and talent.nodeID == 105914
    and talent.maxRank == 2)

  local originalUnitClass = UnitClass
  local originalGetNodeInfo = C_Traits.GetNodeInfo
  UnitClass = function() return "Warlock", "WARLOCK", 9 end
  TRAIT_RANKS[105914] = 0
  check("术士：夜幕天赋 0 级时未学会", NS.IsSkillLearned(skill) == false)
  TRAIT_RANKS[105914] = 1
  check("术士：夜幕天赋 1 级时已学会", NS.IsSkillLearned(skill) == true)
  TRAIT_RANKS[105914] = 2
  check("术士：夜幕天赋 2 级时已学会", NS.IsSkillLearned(skill) == true)
  C_Traits.GetNodeInfo = function() error("boom") end
  check("术士：夜幕天赋读取报错时未学会", NS.IsSkillLearned(skill) == false)
  C_Traits.GetNodeInfo = originalGetNodeInfo
  local savedTraits = C_Traits
  C_Traits = nil
  check("术士：C_Traits 不可用时夜幕未学会", NS.IsSkillLearned(skill) == false)
  C_Traits = savedTraits
  TRAIT_RANKS[105914] = nil
  UnitClass = originalUnitClass
end

do
  local rogue = NS.classRules.ROGUE
  local skill = rogue and rogue.skills and rogue.skills.poison_needle
  local talent = rogue and rogue.talents and rogue.talents.poison_needle
  local mode = skill and skill.modes and skill.modes.selfbuff
  local modeCount = 0
  if skill then for _ in pairs(skill.modes or {}) do modeCount = modeCount + 1 end end
  check("盗贼：毒针静态规则改为按天赋识别",
    skill ~= nil and skill.learnedTalent == "poison_needle"
    and skill.learnedSpell == nil and skill.spells == nil and skill.texture == nil
    and skill.group == 11580 and skill.order == 2 and modeCount == 1
    and mode ~= nil and type(mode.auraIDs) == "table" and #mode.auraIDs == 1
    and mode.auraIDs[1] == 1310703 and mode.description == "获得毒针效果时显示，效果结束即消失")
  check("盗贼：毒针不配 spells 时图标回退到追踪光环 1310703",
    NS.GetSkillTexture(skill) == 100000 + 1310703)
  check("盗贼：毒针天赋节点（树 1111、节点 105712、满级 1）",
    talent ~= nil and talent.treeID == 1111 and talent.nodeID == 105712 and talent.maxRank == 1)

  local originalUnitClass = UnitClass
  local originalGetNodeInfo = C_Traits.GetNodeInfo
  UnitClass = function() return "Rogue", "ROGUE", 4 end
  LEARNED[1329328] = false
  TRAIT_RANKS[105712] = 0
  check("盗贼：毒针天赋 0 点且法术书未学时未学会", NS.IsSkillLearned(skill) == false)
  TRAIT_RANKS[105712] = 1
  check("盗贼：毒针法术书未学但天赋 1 点时已学会", NS.IsSkillLearned(skill) == true)
  TRAIT_RANKS[105712] = 0
  LEARNED[1329328] = true
  check("盗贼：毒针只让法术书判定为已学会、天赋 0 点时仍未学会", NS.IsSkillLearned(skill) == false)
  C_Traits.GetNodeInfo = function() error("boom") end
  check("盗贼：毒针天赋读取报错时未学会", NS.IsSkillLearned(skill) == false)
  C_Traits.GetNodeInfo = originalGetNodeInfo
  local savedTraits = C_Traits
  C_Traits = nil
  check("盗贼：C_Traits 不可用时毒针未学会", NS.IsSkillLearned(skill) == false)
  C_Traits = savedTraits
  UnitClass = originalUnitClass

  resetState()
  TRAIT_RANKS[105712] = 0
  LEARNED[1329328] = false
  NS.RefreshLearned()
  NS.RefreshDisplay()
  local track = findContainerByName("DingArea_area_3")
  local ids = track and track.group.opts.candidateFilters.includeSpellIDs
  check("盗贼：毒针未点天赋时追踪候选不含 1310703", ids ~= nil and ids[1310703] == nil)
  TRAIT_RANKS[105712] = 1
  NS.RefreshLearned()
  NS.RefreshDisplay()
  track = findContainerByName("DingArea_area_3")
  ids = track and track.group.opts.candidateFilters.includeSpellIDs
  check("盗贼：毒针天赋 1 点时追踪候选包含 1310703", ids ~= nil and ids[1310703] == true)
end

SlashCmdList["DING"]("test")
SlashCmdList["DING"]("debug")
check("命令：/ding test、debug 不报错", true)

print(string.format("SUMMARY: %d passed, %d failed", PASS, FAIL))
return PASS, FAIL
