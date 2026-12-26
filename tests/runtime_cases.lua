-- tests/runtime_cases.lua
-- 运行层：配置推导、按需高频事件、毒药资格、预览遮挡与单区域更新。

local R = NS.Runtime

local function resetLearned()
  for _, skill in ipairs(NS.Areas.Skills()) do
    for _, id in ipairs(skill.spells or {}) do LEARNED[id] = false end
    if skill.learnedSpell then LEARNED[skill.learnedSpell] = false end
    if skill.learnedTalent then
      local class = NS.GetClassRules()
      local talent = class and class.talents and class.talents[skill.learnedTalent]
      if talent then TRAIT_RANKS[talent.nodeID] = 0 end
    end
  end
  NS.RefreshLearned()
end

local function resetCase(areas, layout)
  resetLearned()
  UNITS, AURAS, TIMERS = {}, {}, {}
  UNIT_AURAS, AURAS_ARE_SECRET = {}, false
  IN_COMBAT, CAN_ATTACK, IS_FRIEND, TARGET_DEAD = false, true, false, false
  CD_READY = true
  COOLDOWN_ACTIVE, GCD_ON, SPELL_USABLE, SPELL_NO_POWER = {}, {}, {}, {}
  COMBO_POINTS = 0
  NS.EditMode.editing, NS.EditMode.configPreviewOpen = false, false
  NS.EditMode.staged, NS.EditMode.dirty, NS.EditMode.savedDuringExit = {}, false, false
  DingCharacterDB = {
    nextAreaId = 20, areas = areas or {}, areaLayout = layout or {},
    activeScheme = "默认", otherSchemes = {},
  }
  NS.poisonNeedsWarning = false
  NS.ResetCDMCache()
  R.flushQueued = false
  R.active = true
  R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
end

local function area(id, areaType, skills)
  return { id = id, type = areaType, name = id, skills = skills or {} }
end

local function isRegistered(name)
  local rec = R.channels[name]
  return rec ~= nil and rec.registered == true
end

local function anyHotRegistered()
  for _, name in ipairs({
    "target", "aura_target", "aura_player", "power",
    "cooldown_update", "cooldown_actionbar", "usable_spell", "usable_actionbar",
  }) do
    if isRegistered(name) then return true end
  end
  return false
end

local function watcherKeys()
  local keys = {}
  for key in pairs(R.watchers) do keys[#keys + 1] = key end
  table.sort(keys)
  return table.concat(keys, ",")
end

local function visibleSkills(areaId)
  local out = {}
  for _, entry in ipairs(NS.lastAreas or {}) do
    if entry.area.id == areaId then
      for _, item in ipairs(entry.skills or {}) do out[#out + 1] = item.skill.id end
    end
  end
  return out
end

-- 1. 空配置：没有 Watcher、没有高频事件；常驻低通道仍在，事件不进入技能评估。
resetCase({})
check("运行：空配置没有 Watcher", next(R.watchers) == nil)
check("运行：空配置没有高频事件通道", not anyHotRegistered())
check("运行：主事件入口只保留低频通道",
  NS.frame.events.PLAYER_LOGIN == true and NS.frame.events.PLAYER_REGEN_ENABLED == true
  and NS.frame.events.PLAYER_TARGET_CHANGED == nil
  and NS.frame.events.UNIT_AURA == nil
  and NS.frame.events.UNIT_POWER_FREQUENT == nil
  and NS.frame.events.SPELL_UPDATE_COOLDOWN == nil
  and NS.frame.events.SPELL_UPDATE_USABLE == nil)
local evalCalls = 0
local origVisible = NS.IsSkillModeVisible
NS.IsSkillModeVisible = function(...)
  evalCalls = evalCalls + 1
  return origVisible(...)
end
fire("PLAYER_TARGET_CHANGED")
fire("UNIT_AURA", "player", nil, nil)
fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
fire("SPELL_UPDATE_COOLDOWN")
fire("SPELL_UPDATE_USABLE")
fire("PLAYER_REGEN_DISABLED")
advance(0.1)
NS.IsSkillModeVisible = origVisible
check("运行：空配置收到游戏事件也不做技能评估", evalCalls == 0, evalCalls)

-- 2. 只有毒药：只建一个 Watcher，只按需挂目标变化；低频附魔/装备不进入高频表。
resetCase({ area("area_rt_poison", "skill", { { skill = "poison", mode = "missing" } }) })
LEARNED[2842] = true
NS.RefreshLearned()
POISON_MAIN = { hasEnchant = false, enchantType = 0, timeLeft = 0, charges = 0, enchantID = 0 }
POISON_OFF = { hasEnchant = true, enchantType = 3, timeLeft = 600000, charges = 100, enchantID = 623 }
setUnit("target", "GUID-RT-POISON", "P")
local poisonCheckCalls = 0
local origUpdatePoison = NS.UpdatePoisonState
NS.UpdatePoisonState = function(...)
  poisonCheckCalls = poisonCheckCalls + 1
  return origUpdatePoison(...)
end
R:Reconcile({ allowPoisonCheck = false })
check("运行：只配置毒药时只有毒药 Watcher", watcherKeys() == "poison:missing", watcherKeys())
check("运行：初始化不主动检测毒药", poisonCheckCalls == 0, poisonCheckCalls)
check("运行：毒药只挂目标高频通道",
  isRegistered("target") and not isRegistered("power") and not isRegistered("aura_target")
  and not isRegistered("aura_player") and not isRegistered("cooldown_update")
  and not isRegistered("cooldown_actionbar") and not isRegistered("usable_spell")
  and not isRegistered("usable_actionbar"))
check("运行：毒药不依赖战斗、冷却、可用或连击点",
  R.inputUsers["combat:player"] == nil and R.inputUsers["cooldown:poison"] == nil
  and R.inputUsers["usable:poison"] == nil and R.inputUsers["combo:player"] == nil)
fire("PLAYER_TARGET_CHANGED")
advance(0.1)
check("运行：目标变化时毒药状态改变才重检", poisonCheckCalls == 1 and NS.poisonNeedsWarning == true, poisonCheckCalls)
local poisonVisible = visibleSkills("area_rt_poison")
check("运行：毒药 Watcher 结果驱动区域投影", #poisonVisible == 1 and poisonVisible[1] == "poison")

POISON_MAIN = { hasEnchant = true, enchantType = 3, timeLeft = 600000, charges = 100, enchantID = 623 }
local fullRefreshCalls = 0
local origRefreshDisplay = NS.RefreshDisplay
NS.RefreshDisplay = function(...)
  fullRefreshCalls = fullRefreshCalls + 1
  return origRefreshDisplay(...)
end
fire("WEAPON_ENCHANT_CHANGED")
advance(0.1)
check("运行：涂毒只走毒药输入，不触发全量刷新", poisonCheckCalls == 2 and fullRefreshCalls == 0,
  tostring(poisonCheckCalls) .. "/" .. tostring(fullRefreshCalls))
check("运行：毒药结果更新后图标消失", #visibleSkills("area_rt_poison") == 0)
NS.RefreshDisplay = origRefreshDisplay
NS.UpdatePoisonState = origUpdatePoison

DingCharacterDB.areas[1].skills = {}
R:Notify()
check("运行：移除最后一个毒药关联后 Watcher、目标和输入使用者消失",
  next(R.watchers) == nil and R.inputUsers["target:unit"] == nil and not isRegistered("target"))
check("运行：卸载运行需求不注销常驻附魔/装备事件",
  NS.frame.events.WEAPON_ENCHANT_CHANGED == true and NS.frame.events.PLAYER_EQUIPMENT_CHANGED == true
  and NS.frame.events.PLAYER_REGEN_ENABLED == true)

-- 3. 只有肾击冷却：只挂冷却事件，不挂目标/战斗/可用/连击点/光环。
resetCase({ area("area_rt_kidney", "skill", { { skill = "kidney_shot", mode = "cooldown" } }) })
LEARNED[8643] = true
NS.RefreshLearned()
CD_READY = false
R:Reconcile({ allowPoisonCheck = false })
check("运行：肾击冷却只有一个 Watcher", watcherKeys() == "kidney_shot:cooldown", watcherKeys())
check("运行：肾击冷却只挂两种冷却高频事件",
  isRegistered("cooldown_update") and isRegistered("cooldown_actionbar")
  and not isRegistered("target") and not isRegistered("power") and not isRegistered("aura_target")
  and not isRegistered("aura_player") and not isRegistered("usable_spell")
  and not isRegistered("usable_actionbar"))
advance(0.1)
local kidneyVisible = visibleSkills("area_rt_kidney")
check("运行：肾击冷却不依赖目标或战斗即可显示",
  #kidneyVisible == 1 and kidneyVisible[1] == "kidney_shot")

-- 3b. 切割自身 CDM：只挂 player 的 UNIT_AURA，不挂 target 光环通道。
resetCase({ area("area_rt_slice", "skill", { { skill = "slice_and_dice", mode = "missing" } }) })
LEARNED[5171] = true
NS.RefreshLearned()
IN_COMBAT, COMBO_POINTS = true, 1
SPELL_USABLE[5171] = true
setUnit("target", "GUID-RT-SLICE", "S")
setSliceAndDiceActive(false, true)
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
check("运行：切割挂 player 光环通道而不挂 target 光环通道",
  isRegistered("target") and isRegistered("aura_player") and not isRegistered("aura_target"))
local sliceNow = visibleSkills("area_rt_slice")
check("运行：切割缺失按配置显示", #sliceNow == 1 and sliceNow[1] == "slice_and_dice")
setSliceAndDiceActive(true, true)
fire("UNIT_AURA", "player", nil, nil)
advance(0.1)
check("运行：玩家光环事件只经自身 CDM 输入更新切割", #visibleSkills("area_rt_slice") == 0)

-- 3c. 剑刃乱舞 / 冲动 / 闪避 / 疾跑：就绪、冷却不依赖目标、光环与连击点。
resetCase({ area("area_rt_self", "skill", {
  { skill = "blade_flurry", mode = "ready" },
  { skill = "adrenaline_rush", mode = "cooldown" },
  { skill = "evasion", mode = "ready" },
  { skill = "sprint", mode = "cooldown" },
}) })
for _, id in ipairs({ 13877, 13750, 5277, 2983, 8696, 11305 }) do LEARNED[id] = true end
NS.RefreshLearned()
CD_READY = true
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
check("运行：四个技能就绪/冷却不挂目标、光环、连击点输入",
  R.watchers["blade_flurry:ready"] ~= nil and R.watchers["adrenaline_rush:cooldown"] ~= nil
  and R.watchers["evasion:ready"] ~= nil and R.watchers["sprint:cooldown"] ~= nil
  and R.inputUsers["target:unit"] == nil and not isRegistered("target")
  and not isRegistered("power") and not isRegistered("aura_target") and not isRegistered("aura_player"))
local bladeReadyInputs = R.watchers["blade_flurry:ready"].inputs
local rushCooldownInputs = R.watchers["adrenaline_rush:cooldown"].inputs
check("运行：就绪需要冷却和可用，冷却只额外需要战斗状态",
  bladeReadyInputs["cooldown:blade_flurry"] == true and bladeReadyInputs["usable:blade_flurry"] == true
  and bladeReadyInputs["target:unit"] == nil and bladeReadyInputs["combo:player"] == nil
  and rushCooldownInputs["cooldown:adrenaline_rush"] == true
  and rushCooldownInputs["usable:adrenaline_rush"] == nil
  and rushCooldownInputs["combat:player"] == true and rushCooldownInputs["target:unit"] == nil
  and rushCooldownInputs["combo:player"] == nil)

-- 4. 只有 track：不建 Watcher、不挂高频通道；容器仍拿候选。
resetCase({ area("area_rt_track", "track", { { skill = "sap", mode = "selfbuff" } }) })
LEARNED[2070] = true
NS.RefreshLearned()
R:Reconcile({ allowPoisonCheck = false })
local track
for _, c in ipairs(CONTAINERS) do if c.name == "DingArea_area_rt_track" then track = c end end
check("运行：只配置 track 不建 Watcher 和高频事件", next(R.watchers) == nil and not anyHotRegistered())
check("运行：track 由原生容器持有候选", track ~= nil
  and track.group.opts.candidateFilters.includeSpellIDs[1324484] == true)

-- 5. 配置窗口遮挡：运行时需求降为零；关闭后恢复同一个 Watcher 和按需事件。
resetCase({ area("area_rt_preview", "skill", { { skill = "poison", mode = "missing" } }) })
LEARNED[2842] = true
NS.RefreshLearned()
R:Reconcile({ allowPoisonCheck = false })
check("运行：预览前毒药 Watcher 存在", R.watchers["poison:missing"] ~= nil and isRegistered("target"))
NS.EditMode.SetConfigPreviewOpen(true)
check("运行：预览遮挡后 Watcher 和全部高频事件注销",
  next(R.watchers) == nil and not anyHotRegistered() and R.suppressed == true)
NS.EditMode.SetConfigPreviewOpen(false)
check("运行：关闭预览后 Watcher 与目标通道恢复",
  R.watchers["poison:missing"] ~= nil and isRegistered("target") and R.suppressed == false)

-- 6. 连击点结果只影响含对应 Watcher 的区域，不重绘另一个不依赖连击点的区域。
resetCase({
  area("area_rt_a", "skill", { { skill = "premeditation", mode = "ready" } }),
  area("area_rt_b", "skill", { { skill = "riposte", mode = "ready" } }),
}, { test = { area_rt_a = { maxCount = 2 }, area_rt_b = { maxCount = 2 } } })
for _, id in ipairs({ 14183, 14251 }) do LEARNED[id] = true end
NS.RefreshLearned()
IN_COMBAT = true
CD_READY = true
COMBO_POINTS = 0
setUnit("target", "GUID-RT-AREA", "T")
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
local seenDirty
local origApply = NS.ApplyRuntimeDisplay
NS.ApplyRuntimeDisplay = function(entries, dirty)
  seenDirty = dirty
  return origApply(entries, dirty)
end
COMBO_POINTS = 4
fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
advance(0.1)
NS.ApplyRuntimeDisplay = origApply
local afterA, afterB = visibleSkills("area_rt_a"), visibleSkills("area_rt_b")
check("运行：连击点结果变化只重算含依赖 Watcher 的区域",
  seenDirty ~= nil and seenDirty.area_rt_a == true and seenDirty.area_rt_b == nil,
  seenDirty and tostring(seenDirty.area_rt_a) .. "/" .. tostring(seenDirty.area_rt_b))
check("运行：单区域更新后本区重排、另一区保留",
  #afterA == 0 and #afterB == 1 and afterB[1] == "riposte",
  table.concat(afterA, ",") .. " | " .. table.concat(afterB, ","))

-- 7. 多职业隔离：静态加入其他职业规则不进入当前盗贼的运行计划。
resetCase({ area("area_rt_class", "skill", { { skill = "riposte", mode = "ready" } }) })
LEARNED[14251] = true
NS.RefreshLearned()
local realPaladinRules = NS.classRules.PALADIN
NS.classRules.PALADIN = {
  skills = {
    holy_test = {
      id = "holy_test", name = "圣光测试", spells = { 999001 }, group = "general", order = 1,
      modes = { ready = { combat = "all", usable = true, description = "测试" } },
    },
  },
  conditions = {},
  talents = {},
  cdmAuras = {},
}
R:Reconcile({ allowPoisonCheck = false })
check("运行：新增圣骑士规则不进入盗贼 Watcher 计划",
  watcherKeys() == "riposte:ready" and R.watchers["holy_test:ready"] == nil, watcherKeys())
check("运行：盗贼技能池仍只取当前职业",
  NS.GetSkill("holy_test") == nil and NS.GetSkill("riposte") ~= nil)
NS.classRules.PALADIN = realPaladinRules

-- 8. 隐藏区域释放独占输入；显隐变化走同一套对账，不重建无关 Watcher。
resetCase({
  area("area_rt_hidden", "skill", { { skill = "poison", mode = "missing" } }),
}, { test = { area_rt_hidden = { hidden = true } } })
LEARNED[2842] = true
NS.RefreshLearned()
R:Reconcile({ allowPoisonCheck = false })
check("运行：隐藏区域没有 Watcher、目标通道", next(R.watchers) == nil and not isRegistered("target"))
DingCharacterDB.areaLayout.test.area_rt_hidden.hidden = nil
NS.SetAreaHidden("area_rt_hidden", false)
check("运行：取消隐藏后重建 Watcher 与所需事件",
  R.watchers["poison:missing"] ~= nil and isRegistered("target"))
NS.SetAreaHidden("area_rt_hidden", true)
check("运行：再次隐藏后 Watcher 与目标通道移除",
  next(R.watchers) == nil and not isRegistered("target"))

-- 9. 天赋变化会更新依赖：靴中剑未满级不观察连击点，满级后才补上并重判。
resetCase({ area("area_rt_strike", "skill", { { skill = "strike", mode = "ready" } }) })
local strikeSkill = NS.GetSkill("strike")
for _, id in ipairs(strikeSkill.spells or {}) do LEARNED[id] = true end
NS.RefreshLearned()
TRAIT_RANKS[105750] = 4
IN_COMBAT, CD_READY, COMBO_POINTS = true, true, 0
setUnit("target", "GUID-RT-STRIKE", "S")
R:Reconcile({ allowPoisonCheck = false })
check("运行：靴中剑未满级时刺击不依赖连击点",
  R.watchers["strike:ready"] ~= nil
  and R.watchers["strike:ready"].inputs["combo:player"] == nil
  and not isRegistered("power"))
TRAIT_RANKS[105750] = 5
COMBO_POINTS = 4
fire("TRAIT_CONFIG_UPDATED")
advance(0.1)
check("运行：靴中剑满级后补上连击点输入与事件",
  R.watchers["strike:ready"].inputs["combo:player"] == true and isRegistered("power"))
check("运行：补上连击点后按新输入重判（4 点隐藏）",
  R.watchers["strike:ready"].value == false and #visibleSkills("area_rt_strike") == 0)

-- 10. auras 条件：按需订阅 player/target 光环，并在目标切换时重判。
do
  local rogue = NS.classRules.ROGUE
  local riposte = NS.GetSkill("riposte")
  local readyData = riposte.modes.ready
  local originalSpecial = readyData.special
  local originalCondition = rogue.conditions.rt_aura_test
  rogue.conditions.rt_aura_test = {
    auras = { { unit = "player", ids = { 20217 }, present = true } },
  }
  readyData.special = "rt_aura_test"

  resetCase({ area("area_rt_aura", "skill", { { skill = "riposte", mode = "ready" } }) })
  LEARNED[14251] = true
  NS.RefreshLearned()
  IN_COMBAT, CAN_ATTACK, TARGET_DEAD = true, true, false
  setUnit("target", "GUID-RT-AURA", "AURA")
  CD_READY = true
  UNIT_AURAS, AURAS_ARE_SECRET = {}, false
  R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
  check("运行：auras(player) 订阅 player 光环通道",
    R.watchers["riposte:ready"] ~= nil
    and R.watchers["riposte:ready"].inputs["aura:player"] == true
    and isRegistered("aura_player") and not isRegistered("aura_target"))

  UNIT_AURAS = { player = { [20217] = {} } }
  fire("UNIT_AURA", "player", nil, nil)
  advance(0.1)
  check("运行：player UNIT_AURA 后按光环存在重判",
    #visibleSkills("area_rt_aura") == 1 and visibleSkills("area_rt_aura")[1] == "riposte")
  UNIT_AURAS = {}
  fire("UNIT_AURA", "player", nil, nil)
  advance(0.1)
  check("运行：自身光环消失后隐藏", #visibleSkills("area_rt_aura") == 0)

  rogue.conditions.rt_aura_test.auras[1].unit = "target"
  R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
  check("运行：auras(target) 订阅 target 光环和切换目标通道",
    R.watchers["riposte:ready"].inputs["aura:target"] == true
    and isRegistered("aura_target") and isRegistered("target"))
  UNIT_AURAS = { target = { [20217] = {} } }
  fire("UNIT_AURA", "target", nil, nil)
  advance(0.1)
  check("运行：target UNIT_AURA 后按目标光环存在重判",
    #visibleSkills("area_rt_aura") == 1)
  UNIT_AURAS = {}
  fire("PLAYER_TARGET_CHANGED")
  advance(0.1)
  check("运行：换目标时重判 target 光环并隐藏",
    #visibleSkills("area_rt_aura") == 0)

  rogue.conditions.rt_aura_test = originalCondition
  readyData.special = originalSpecial
  UNIT_AURAS, AURAS_ARE_SECRET = {}, false
end

resetCase({})
