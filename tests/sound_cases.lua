-- tests/sound_cases.lua
-- 音效配置、方案生命周期、导入导出、运行触发与区域窗口交互。

local SND = NS.Sound
local S = NS.Schemes
local T = NS.Transfer
local C = NS.Config
local UI = C.ui
local R = NS.Runtime
local E = NS.EditMode

local function resetLearned()
  for _, skill in ipairs(NS.Areas.Skills()) do
    for _, spellId in ipairs(skill.spells or {}) do LEARNED[spellId] = false end
    if skill.learnedSpell then LEARNED[skill.learnedSpell] = false end
    if skill.learnedTalent then
      local class = NS.GetClassRules()
      local talent = class and class.talents and class.talents[skill.learnedTalent]
      if talent then TRAIT_RANKS[talent.nodeID] = 0 end
    end
  end
  NS.RefreshLearned()
end

local function learnSkills(ids)
  for _, id in ipairs(ids) do
    local skill = NS.GetSkill(id)
    for _, spellId in ipairs(skill.spells or {}) do LEARNED[spellId] = true end
    if skill.learnedSpell then LEARNED[skill.learnedSpell] = true end
    if skill.learnedTalent then
      local class = NS.GetClassRules()
      local talent = class and class.talents and class.talents[skill.learnedTalent]
      if talent then TRAIT_RANKS[talent.nodeID] = 1 end
    end
  end
  NS.RefreshLearned()
end

local function prepareRuntime(areas, layout)
  advance(1)
  resetLearned()
  UNITS, AURAS, TIMERS = {}, {}, {}
  IN_COMBAT, CAN_ATTACK, IS_FRIEND, TARGET_DEAD = false, true, false, false
  CD_READY = true
  COOLDOWN_ACTIVE, GCD_ON, SPELL_USABLE, SPELL_NO_POWER = {}, {}, {}, {}
  COMBO_POINTS = 0
  E.editing, E.configPreviewOpen = false, false
  E.staged, E.dirty, E.savedDuringExit = {}, false, false
  DingCharacterDB = {
    nextAreaId = 20, areas = areas or {}, areaLayout = layout or {},
    activeScheme = "默认", otherSchemes = {},
  }
  NS.GetCharacterDB()
  NS.poisonNeedsWarning = false
  NS.ResetCDMCache()
  R.flushQueued = false
  R.active = true
end

local SOUND_AREA_NAMES = { area_1 = "一号", area_2 = "二号", area_3 = "三号", area_4 = "四号" }
local function soundArea(id, skills)
  return { id = id, type = "skill", name = SOUND_AREA_NAMES[id] or "测试", skills = skills }
end

local function modeTile(list, skillId, mode)
  for _, tile in ipairs(list or {}) do
    if tile._skillId == skillId and tile._mode == mode then return tile end
  end
end

local function areaRow(id)
  for _, tab in ipairs(UI.tabs or {}) do
    if tab._areaId == id then return tab end
  end
end

local function modalHasText(needle)
  for _, item in ipairs(UI.modalPanel._dynamic or {}) do
    if type(item.GetText) == "function" then
      local text = item:GetText()
      if type(text) == "string" and string.find(text, needle, 1, true) then return true end
    end
  end
  return false
end

local function resetConfig(areas)
  C.Close()
  advance(0.2)
  E.editing, E.configPreviewOpen = false, false
  E.staged, E.dirty, E.savedDuringExit = {}, false, false
  DingCharacterDB = {
    nextAreaId = 20, areas = areas or {}, areaLayout = { test = {} },
    activeScheme = "默认", otherSchemes = {},
  }
  NS.GetCharacterDB()
  resetLearned()
  MENU_OPENED = {}
  SOUND_FILES_PLAYED = {}
  SOUND_PREVIEW_BUTTONS = {}
  advance(0)
  C.Open()
  C.view, C.selectedAreaId = "area", areas and areas[1] and areas[1].id or nil
  C.Refresh()
end

-- 1. 音效模块：白名单/配置/播放。
prepareRuntime({}, {})
check("音效：默认无音效配置", SND.Get("strike", "ready") == nil)
local options = SND.GetOptions()
check("音效：固定 6 个有序选项", #options == 6
  and options[1].id == "01_ding" and options[1].label == "01_ding"
  and options[5].id == "05_sale_chime" and options[5].label == "05_sale_chime"
  and options[6].id == "06_kalimba_pluck" and options[6].label == "06_kalimba_pluck")
check("音效：白名单校验与未知值拒绝",
  SND.IsValid("01_ding") and not SND.IsValid("unknown")
  and not SND.IsValid("05_sword_scrape")
  and SND.IsValid("05_sale_chime") and SND.IsValid("06_kalimba_pluck")
  and SND.Set("strike", "ready", "unknown") == false and SND.Get("strike", "ready") == nil)
SND.Set("strike", "ready", "02_sword_ring")
check("音效：当前方案按技能+模式保存", SND.Get("strike", "ready") == "02_sword_ring"
  and SND.Get("strike", "cooldown") == nil)
SOUND_FILES_PLAYED = {}
SND.Play("01_ding")
check("音效：播放走 Master 通道和正确资源路径",
  #SOUND_FILES_PLAYED == 1
  and SOUND_FILES_PLAYED[1].channel == "Master"
  and SOUND_FILES_PLAYED[1].path == "Interface\\AddOns\\Ding\\Media\\Audio\\01_ding.ogg")
SOUND_FILES_PLAYED = {}
SND.Play("unknown")
check("音效：未知值不会播放", #SOUND_FILES_PLAYED == 0)
SND.Clear("strike", "ready")
check("音效：设为无会清掉当前条目", SND.Get("strike", "ready") == nil)

-- 2. 运行层：条件从假变真响一次；被 maxCount 截掉也照响；隐藏区域/同步不响。
prepareRuntime({
  soundArea("area_1", {
    { skill = "evasion", mode = "ready" },
    { skill = "blade_flurry", mode = "ready" },
  }),
}, { test = { area_1 = { maxCount = 1 } } })
learnSkills({ "evasion", "blade_flurry" })
CD_READY = true
SPELL_USABLE[5277] = true
SPELL_USABLE[13877] = false
SND.Set("blade_flurry", "ready", "01_ding")
SOUND_FILES_PLAYED = {}
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
check("音效：初始化/对账不补响", #SOUND_FILES_PLAYED == 0)
SPELL_USABLE[13877] = true
fire("SPELL_UPDATE_USABLE")
advance(0.1)
local visible = NS.lastAreas[1] and NS.lastAreas[1].skills or {}
check("音效：Watcher 成立时即使被 maxCount 截掉也响一次",
  #SOUND_FILES_PLAYED == 1
  and SOUND_FILES_PLAYED[1].path == options[1].path
  and #visible == 1 and visible[1].skill.id == "evasion")
fire("SPELL_UPDATE_USABLE")
advance(0.1)
check("音效：连续为真不重复", #SOUND_FILES_PLAYED == 1)
SOUND_FILES_PLAYED = {}
R:Reconcile({ allowPoisonCheck = false })
check("音效：重新对账不补响", #SOUND_FILES_PLAYED == 0)
SPELL_USABLE[13877] = false
fire("SPELL_UPDATE_USABLE")
advance(0.1)
SPELL_USABLE[13877] = true
fire("SPELL_UPDATE_USABLE")
advance(0.1)
check("音效：隐藏后再次成立才再次响", #SOUND_FILES_PLAYED == 1)

DingCharacterDB.areaLayout.test.area_1.hidden = true
R:Reconcile({ allowPoisonCheck = false })
SOUND_FILES_PLAYED = {}
SPELL_USABLE[13877] = false
fire("SPELL_UPDATE_USABLE")
advance(0.1)
SPELL_USABLE[13877] = true
fire("SPELL_UPDATE_USABLE")
advance(0.1)
check("音效：当前布局隐藏的区域不响", #SOUND_FILES_PLAYED == 0 and next(R.watchers) == nil)

prepareRuntime({
  soundArea("area_1", { { skill = "blade_flurry", mode = "ready" } }),
  soundArea("area_2", { { skill = "blade_flurry", mode = "ready" } }),
}, { test = {} })
learnSkills({ "blade_flurry" })
CD_READY = true
SPELL_USABLE[13877] = false
SND.Set("blade_flurry", "ready", "02_sword_ring")
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
SOUND_FILES_PLAYED = {}
SPELL_USABLE[13877] = true
fire("SPELL_UPDATE_USABLE")
advance(0.1)
check("音效：同一技能+模式在多个区域只响一次",
  #SOUND_FILES_PLAYED == 1 and SOUND_FILES_PLAYED[1].path == options[2].path)

prepareRuntime({
  soundArea("area_1", { { skill = "blade_flurry", mode = "ready" } }),
}, { test = {} })
learnSkills({ "blade_flurry" })
CD_READY = true
SPELL_USABLE[13877] = false
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
SOUND_FILES_PLAYED = {}
SPELL_USABLE[13877] = true
fire("SPELL_UPDATE_USABLE")
advance(0.1)
check("音效：未配置音效时条件成立仍无声", #SOUND_FILES_PLAYED == 0)

-- 2b. 追踪/目标区域：按当前方案、当前布局的可见关联注册 C_UnitAuras 光环音效。
local function typedArea(id, areaType, skills)
  return { id = id, type = areaType, name = id, skills = skills }
end

local function countAuraAdds(spellID, unitToken, path)
  local count = 0
  for _, add in ipairs(AURA_SOUND_ADDS) do
    if add.info.spellID == spellID and add.info.unitToken == unitToken
        and (path == nil or add.info.soundFileName == path) then
      count = count + 1
    end
  end
  return count
end

local function auraAddByID(id)
  for _, add in ipairs(AURA_SOUND_ADDS) do
    if add.id == id then return add end
  end
end

prepareRuntime({
  typedArea("area_t1", "track", {
    { skill = "sap", mode = "selfbuff" },
    { skill = "evasion", mode = "selfbuff" },
  }),
  typedArea("area_g1", "target", {
    { skill = "death_mark", mode = "targetdebuff" },
  }),
}, { test = {} })
SND.Set("sap", "selfbuff", "01_ding")
SND.Set("evasion", "selfbuff", "02_sword_ring")
SND.Set("death_mark", "targetdebuff", "03_bell_ring")
ResetAuraSoundStub()
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
local auraAddArgsOk = #AURA_SOUND_ADDS == 8
for _, add in ipairs(AURA_SOUND_ADDS) do
  if add.trigger ~= Enum.UnitAuraSoundTrigger.Added
      or add.info.outputChannel ~= "Master"
      or add.info.throttleSeconds ~= 1 then
    auraAddArgsOk = false
  end
end
check("光环音效：可见的追踪/目标关联注册全部 auraIDs，track→player、target→target",
  auraAddArgsOk
  and countAuraAdds(1324482, "player", options[1].path) == 1
  and countAuraAdds(1324483, "player", options[1].path) == 1
  and countAuraAdds(1324484, "player", options[1].path) == 1
  and countAuraAdds(5277, "player", options[2].path) == 1
  and countAuraAdds(1316709, "target", options[3].path) == 1
  and countAuraAdds(1325756, "target", options[3].path) == 1
  and countAuraAdds(1325757, "target", options[3].path) == 1
  and countAuraAdds(1325758, "target", options[3].path) == 1)

R:Reconcile({ allowPoisonCheck = false })
check("光环音效：重复对账不重复注册也不撤销",
  #AURA_SOUND_ADDS == 8 and #AURA_SOUND_REMOVES == 0)

DingCharacterDB.areaLayout.test.area_t1 = { hidden = true }
R:Reconcile({ allowPoisonCheck = false })
local auraHiddenRemovedOk = #AURA_SOUND_REMOVES == 4
for _, id in ipairs(AURA_SOUND_REMOVES) do
  local add = auraAddByID(id)
  if not add or add.info.unitToken ~= "player" then auraHiddenRemovedOk = false end
end
check("光环音效：当前布局隐藏的追踪区域撤销注册，目标区域保留",
  auraHiddenRemovedOk and #AURA_SOUND_ADDS == 8)

DingCharacterDB.areaLayout.test.area_t1 = nil
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：区域恢复可见后重新注册",
  #AURA_SOUND_ADDS == 12 and #AURA_SOUND_REMOVES == 4)

SND.Set("sap", "selfbuff", "04_xylophone")
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：换音效后撤销旧注册并按新音频文件注册",
  #AURA_SOUND_REMOVES == 7 and #AURA_SOUND_ADDS == 15
  and countAuraAdds(1324482, "player", options[4].path) == 1
  and countAuraAdds(1324483, "player", options[4].path) == 1
  and countAuraAdds(1324484, "player", options[4].path) == 1)

SND.Set("sap", "selfbuff", nil)
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：选无后撤销该技能的注册",
  #AURA_SOUND_REMOVES == 10 and #AURA_SOUND_ADDS == 15)

NS.Areas.RemoveSkill("area_g1", 1)
check("光环音效：移除关联后撤销对应注册",
  #AURA_SOUND_REMOVES == 14 and #AURA_SOUND_ADDS == 15)

SND.ClearAuraSounds()
prepareRuntime({
  typedArea("area_t1", "track", { { skill = "sap", mode = "selfbuff" } }),
  typedArea("area_t2", "track", { { skill = "sap", mode = "selfbuff" } }),
}, { test = {} })
SND.Set("sap", "selfbuff", "01_ding")
ResetAuraSoundStub()
R:Reconcile({ allowPoisonCheck = false, forceDraw = true })
check("光环音效：同一技能+模式多处配置只注册一次",
  #AURA_SOUND_ADDS == 3 and #AURA_SOUND_REMOVES == 0,
  "adds=" .. tostring(#AURA_SOUND_ADDS) .. " removes=" .. tostring(#AURA_SOUND_REMOVES))

DingCharacterDB.areaLayout.test.area_t1 = { hidden = true }
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：一处隐藏但另一处仍可见时保留注册",
  #AURA_SOUND_ADDS == 3 and #AURA_SOUND_REMOVES == 0)

DingCharacterDB.areaLayout.test.area_t2 = { hidden = true }
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：所有使用它的区域都隐藏后撤销",
  #AURA_SOUND_ADDS == 3 and #AURA_SOUND_REMOVES == 3)

DingCharacterDB.areaLayout.test = {}
R:Reconcile({ allowPoisonCheck = false })
E.configPreviewOpen = true
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：配置预览/编辑遮挡时撤销全部注册",
  #AURA_SOUND_ADDS == 6 and #AURA_SOUND_REMOVES == 6)
E.configPreviewOpen = false
R:Reconcile({ allowPoisonCheck = false })
check("光环音效：退出遮挡后重新注册",
  #AURA_SOUND_ADDS == 9 and #AURA_SOUND_REMOVES == 6)

DingCharacterDB.otherSchemes["第二"] = {
  areas = { typedArea("area_b1", "target", { { skill = "cheap_shot", mode = "targetdebuff" } }) },
  areaLayout = { test = {} },
  sounds = { ["cheap_shot:targetdebuff"] = "05_sale_chime" },
  nextAreaId = 2,
}
check("光环音效：切换到另一方案后撤销旧方案注册并注册新方案音效",
  S.Switch("第二") == true
  and #AURA_SOUND_ADDS == 10 and #AURA_SOUND_REMOVES == 9
  and countAuraAdds(1833, "target", options[5].path) == 1)
check("光环音效：切回原方案恢复原注册",
  S.Switch("默认") == true
  and #AURA_SOUND_ADDS == 13 and #AURA_SOUND_REMOVES == 10)

-- 3. 方案内独立保存、复制、切换、重命名与删除。
DingCharacterDB = {
  areas = { soundArea("area_1", {}) }, areaLayout = {},
  nextAreaId = 2, activeScheme = "默认", otherSchemes = {},
}
NS.GetCharacterDB()
SND.Set("strike", "ready", "02_sword_ring")
check("方案音效：默认方案保存独立音效表",
  type(DingCharacterDB.sounds) == "table"
  and DingCharacterDB.sounds["strike:ready"] == "02_sword_ring")
check("方案音效：新建方案为空且独立", S.Create("第二") == true
  and SND.Get("strike", "ready") == nil)
SND.Set("evasion", "ready", "03_bell_ring")
check("方案音效：切回后恢复各自音效", S.Switch("默认") == true
  and SND.Get("strike", "ready") == "02_sword_ring"
  and SND.Get("evasion", "ready") == nil
  and S.GetData("第二").sounds["evasion:ready"] == "03_bell_ring")
check("方案音效：复制后选中副本且深拷贝音效表", S.Copy("默认", "副本") == true
  and S.GetActiveName() == "副本"
  and S.GetData("默认").sounds["strike:ready"] == "02_sword_ring"
  and S.GetData("默认").sounds ~= DingCharacterDB.sounds)
local copyData = S.GetData("副本")
copyData.sounds["strike:ready"] = "04_xylophone"
check("方案音效：修改副本不影响来源", S.GetData("默认").sounds["strike:ready"] == "02_sword_ring"
  and SND.Get("strike", "ready") == "04_xylophone")
S.Rename("副本", "改名副本")
check("方案音效：重命名保留音效", S.GetData("改名副本").sounds["strike:ready"] == "04_xylophone")
S.Delete("改名副本")
check("方案音效：删除方案连同其音效", not S.Exists("改名副本"))
check("方案音效：切回原方案继续验证旧数据",
  S.Switch("默认") == true and S.GetActiveName() == "默认")
DingCharacterDB.sounds["strike:ready"] = "bad_sound"
check("方案音效：旧存档/非法值按无音效清理", next(S.GetData("默认").sounds) == nil)

-- 4. 导入导出：方案自带 sounds；旧编码兼容；非法值整单拒绝。
DingCharacterDB = {
  areas = { soundArea("area_1", { { skill = "strike", mode = "ready" } }) },
  areaLayout = { test = {} }, nextAreaId = 2,
  activeScheme = "默认", otherSchemes = {},
}
NS.GetCharacterDB()
SND.Set("strike", "ready", "01_ding")
local exported = assert(T.ExportScheme("默认"))
local raw = assert(T.DecodeText(exported))
check("导入导出音效：导出带方案音效", type(raw.sounds) == "table"
  and raw.sounds["strike:ready"] == "01_ding")
local plan = assert(T.PlanImport(exported))
check("导入导出音效：导入计划保留音效", plan.payload.sounds["strike:ready"] == "01_ding")
check("导入导出音效：应用后成为独立方案数据",
  T.ApplyImport(plan, "导入方案", true) == true
  and S.GetData("导入方案").sounds["strike:ready"] == "01_ding"
  and S.GetActiveName() == "默认")
S.Switch("导入方案")
check("导入导出音效：切到导入方案后生效", SND.Get("strike", "ready") == "01_ding")

DingCharacterDB = {
  areas = {}, areaLayout = {}, nextAreaId = 1,
  activeScheme = "默认", otherSchemes = {},
}
NS.GetCharacterDB()
local oldPayload = assert(T.EncodePayload({
  name = "旧方案", areas = {}, areaLayout = {}, nextAreaId = 1,
}))
local oldPlan = assert(T.PlanImport(oldPayload))
check("导入导出音效：旧编码无 sounds 字段按空表兼容",
  next(oldPlan.payload.sounds) == nil
  and T.ApplyImport(oldPlan, "旧方案", true) == true
  and next(S.GetData("旧方案").sounds) == nil)
local function badPlan(sounds, expected)
  local text = assert(T.EncodePayload({
    name = "坏方案", areas = {}, areaLayout = {}, nextAreaId = 1, sounds = sounds,
  }))
  local p, err = T.PlanImport(text)
  return p == nil and tostring(err):find(expected, 1, true) ~= nil
end
check("导入导出音效：未知音效整单拒绝", badPlan({ ["strike:ready"] = "unknown" }, "音效"))
check("导入导出音效：非字符串值整单拒绝", badPlan({ ["strike:ready"] = 123 }, "音效"))
check("导入导出音效：非对象结构整单拒绝", badPlan({ "01_ding" }, "音效"))

-- 5. 区域窗口：右键子菜单、试听、共享角标（含 track/target）。
resetConfig({
  soundArea("area_1", {
    { skill = "strike", mode = "ready" },
    { skill = "evasion", mode = "ready" },
  }),
  soundArea("area_2", { { skill = "strike", mode = "ready" } }),
  { id = "area_3", type = "track", name = "追踪", skills = { { skill = "sap", mode = "selfbuff" } } },
})
local strikeTile = assert(modeTile(UI.shownTiles, "strike", "ready"))
check("音效界面：未配置技能图标没有角标", strikeTile._soundBadge == nil)
strikeTile:GetScript("OnMouseUp")(strikeTile, "RightButton", true)
local root = MENU_OPENED[#MENU_OPENED].root
local soundMenu = root.buttons[2]
check("音效界面：显示区技能右键保留分配项并增加音效子菜单",
  #root.buttons == 2 and root.buttons[1].text == "分配到不显示"
  and soundMenu and soundMenu.text == "音效")
check("音效界面：音效子菜单为无+6个单选", #soundMenu.radios == 7
  and soundMenu.radios[1].text == "无"
  and soundMenu.radios[2].text == "01_ding"
  and soundMenu.radios[6].text == "05_sale_chime"
  and soundMenu.radios[7].text == "06_kalimba_pluck"
  and soundMenu.radios[1].isSelected() == true
  and soundMenu.radios[2].isSelected() == false)
check("音效界面：6 个音效行都有试听按钮",
  #SOUND_PREVIEW_BUTTONS == 6
  and SOUND_PREVIEW_BUTTONS[1].tooltipText == "试听"
  and SOUND_PREVIEW_BUTTONS[1].textureName == SND.BADGE_TEXTURE)
SOUND_FILES_PLAYED = {}
SOUND_PREVIEW_BUTTONS[1]:GetScript("OnClick")()
check("音效界面：试听播放但不改变选择", #SOUND_FILES_PLAYED == 1
  and SOUND_FILES_PLAYED[1].path == options[1].path
  and SND.Get("strike", "ready") == nil)
SOUND_FILES_PLAYED = {}
soundMenu.radios[2].setSelected()
advance(0.1)
local configuredTile = assert(modeTile(UI.shownTiles, "strike", "ready"))
check("音效界面：选中即保存并只刷新出角标", SND.Get("strike", "ready") == "01_ding"
  and #SOUND_FILES_PLAYED == 0
  and configuredTile._soundBadge ~= nil
  and configuredTile._soundBadge.texture == SND.BADGE_TEXTURE
  and configuredTile._soundBadge.size[1] == 18 and configuredTile._soundBadge.size[2] == 18
  and configuredTile._soundBadge.point.relativeTo == configuredTile._icon)
check("音效界面：未配置的技能图标仍无角标",
  assert(modeTile(UI.shownTiles, "evasion", "ready"))._soundBadge == nil)

C.selectedAreaId = "area_2"
C.Refresh()
check("音效界面：同方案其他区域的相同技能+模式共用角标",
  assert(modeTile(UI.shownTiles, "strike", "ready"))._soundBadge ~= nil)

C.selectedAreaId = "area_3"
SND.Set("sap", "selfbuff", "01_ding")
C.Refresh()
local trackTile = assert(modeTile(UI.shownTiles, "sap", "selfbuff"))
trackTile:GetScript("OnMouseUp")(trackTile, "RightButton", true)
root = MENU_OPENED[#MENU_OPENED].root
check("音效界面：追踪区域也显示角标并提供音效菜单",
  trackTile._soundBadge ~= nil and #root.buttons == 2
  and root.buttons[1].text == "分配到不显示" and root.buttons[2].text == "音效"
  and #root.buttons[2].radios == 7)

-- 6. 清理：有共享音效且其他位置仍用 → 弹窗；清掉/保留；最后一次/未配置自动处理。
resetConfig({
  soundArea("area_1", { { skill = "strike", mode = "ready" } }),
  soundArea("area_2", { { skill = "strike", mode = "ready" } }),
})
SND.Set("strike", "ready", "01_ding")
C.Refresh()
modeTile(UI.shownTiles, "strike", "ready"):GetScript("OnMouseUp")(
  modeTile(UI.shownTiles, "strike", "ready"), "RightButton", true)
root = MENU_OPENED[#MENU_OPENED].root
root.buttons[1].callback()
advance(0.1)
check("音效清理：仍有相同配置时弹出共享音效提示",
  C.dialog and C.dialog.kind == "sound_cleanup" and #C.dialog.entries == 1
  and UI.modalTitle:GetText() == "检测到相同技能配置"
  and UI.modalConfirm:GetText() == "清掉全部音效"
  and UI.modalCancel:GetText() == "保留音效"
  and modalHasText("相同技能和模式")
  and modalHasText("受影响的配置：1 项"))
UI.modalConfirm:GetScript("OnClick")(UI.modalConfirm)
advance(0.1)
check("音效清理：选清掉全部后同一技能+模式全部无声",
  SND.Get("strike", "ready") == nil and C.dialog == nil
  and #NS.Areas.Find("area_1").skills == 0
  and #NS.Areas.Find("area_2").skills == 1)

resetConfig({
  soundArea("area_1", { { skill = "strike", mode = "ready" } }),
  soundArea("area_2", { { skill = "strike", mode = "ready" } }),
})
SND.Set("strike", "ready", "01_ding")
C.Refresh()
modeTile(UI.shownTiles, "strike", "ready"):GetScript("OnMouseUp")(
  modeTile(UI.shownTiles, "strike", "ready"), "RightButton", true)
MENU_OPENED[#MENU_OPENED].root.buttons[1].callback()
advance(0.1)
UI.modalCancel:GetScript("OnClick")(UI.modalCancel)
advance(0.1)
check("音效清理：保留音效时只移除关联、不清设置",
  SND.Get("strike", "ready") == "01_ding" and C.dialog == nil
  and #NS.Areas.Find("area_1").skills == 0)

resetConfig({
  soundArea("area_1", { { skill = "strike", mode = "ready" } }),
})
SND.Set("strike", "ready", "01_ding")
C.Refresh()
modeTile(UI.shownTiles, "strike", "ready"):GetScript("OnMouseUp")(
  modeTile(UI.shownTiles, "strike", "ready"), "RightButton", true)
MENU_OPENED[#MENU_OPENED].root.buttons[1].callback()
advance(0.1)
check("音效清理：最后一个相同配置移除时自动清音效且不弹窗",
  SND.Get("strike", "ready") == nil and C.dialog == nil)

resetConfig({
  soundArea("area_1", { { skill = "strike", mode = "ready" } }),
  soundArea("area_2", { { skill = "strike", mode = "ready" } }),
})
modeTile(UI.shownTiles, "strike", "ready"):GetScript("OnMouseUp")(
  modeTile(UI.shownTiles, "strike", "ready"), "RightButton", true)
MENU_OPENED[#MENU_OPENED].root.buttons[1].callback()
advance(0.1)
check("音效清理：本来没配置音效时不弹窗",
  C.dialog == nil and SND.Get("strike", "ready") == nil)

resetConfig({
  soundArea("area_1", {
    { skill = "strike", mode = "ready" },
    { skill = "evasion", mode = "ready" },
  }),
  soundArea("area_2", {
    { skill = "strike", mode = "ready" },
    { skill = "evasion", mode = "ready" },
  }),
})
SND.Set("strike", "ready", "01_ding")
SND.Set("evasion", "ready", "02_sword_ring")
C.Refresh()
local row = assert(areaRow("area_1"))
assert(C.selectedAreaId == "area_1" and UI.deleteButton)
UI.deleteButton:GetScript("OnClick")(UI.deleteButton)
local deleteConfirm = UI.modalConfirm
deleteConfirm:GetScript("OnClick")(deleteConfirm)
advance(0.1)
check("音效清理：删除整个区域时多个待清项合并为一个弹窗",
  C.dialog and C.dialog.kind == "sound_cleanup" and #C.dialog.entries == 2
  and modalHasText("受影响的配置：2 项"))
UI.modalConfirm:GetScript("OnClick")(UI.modalConfirm)
advance(0.1)
check("音效清理：删除区域后确认清掉全部共享音效",
  SND.Get("strike", "ready") == nil and SND.Get("evasion", "ready") == nil
  and C.dialog == nil and NS.Areas.Find("area_1") == nil)

-- 7. 拖出显示区同样走清理逻辑。
resetConfig({
  soundArea("area_1", { { skill = "strike", mode = "ready" } }),
  soundArea("area_2", { { skill = "strike", mode = "ready" } }),
})
SND.Set("strike", "ready", "01_ding")
C.Refresh()
C.drag = {
  areaId = "area_1", source = "shown", index = 1,
  skillId = "strike", mode = "ready", hover = { kind = "hidden" }, icon = nil, usable = true,
}
UI.dragMonitor:GetScript("OnEvent")(UI.dragMonitor, "GLOBAL_MOUSE_UP", "LeftButton")
advance(0.1)
check("音效清理：拖出显示区也弹窗并保留共享设置直到选择",
  C.dialog and C.dialog.kind == "sound_cleanup"
  and SND.Get("strike", "ready") == "01_ding"
  and #NS.Areas.Find("area_1").skills == 0)
UI.modalCancel:GetScript("OnClick")(UI.modalCancel)
advance(0.1)
C.Close()

print("SOUND_SUMMARY: " .. tostring(PASS) .. " passed, " .. tostring(FAIL) .. " failed")
return PASS, FAIL
