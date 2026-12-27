-- tests/config_cases.lua
-- 配置窗口、区域 CRUD、两段图标池与原生入口的离线用户流程。

local C = NS.Config
local UI = C.ui
local E = NS.EditMode
local LIB = E.library

-- 前面的 cases.lua 会改 TRAIT_RANKS 验证技能条件；这里先清回 0 点并刷新顺序缓存，
-- 让下面的默认分组顺序断言从同一起点开始。
ResetTalentGroupPoints()
C.RefreshTalentGroupOrder()

local GROUP_GENERAL = TEST_GROUP_IDS.general
local GROUP_ASSASSINATION = TEST_GROUP_IDS.assassination
local GROUP_COMBAT = TEST_GROUP_IDS.combat
local GROUP_SUBTLETY = TEST_GROUP_IDS.subtlety

local function copyValue(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[copyValue(k)] = copyValue(v) end
  return out
end

local function countKeys(value)
  local n = 0
  for _ in pairs(value or {}) do n = n + 1 end
  return n
end

local function click(button)
  assert(button, "缺少要点击的按钮")
  if button._customOnMouseUp then
    button._customOnMouseUp(button, "LeftButton", true)
    return
  end
  local fn = button:GetScript("OnClick")
  assert(fn, "按钮没有 OnClick")
  fn(button, "LeftButton")
end

local function hover(frame, enter)
  local fn = frame:GetScript(enter and "OnEnter" or "OnLeave")
  if fn then fn(frame) end
end

local function hasText(host, needle)
  for _, item in ipairs(host._dynamic or {}) do
    if type(item.GetText) == "function" then
      local text = item:GetText()
      if type(text) == "string" and string.find(text, needle, 1, true) then return true end
    end
  end
  return false
end

local function areaRow(id)
  for _, tab in ipairs(UI.tabs or {}) do
    if tab._areaId == id then return tab end
  end
end

local function poolCell(skillId)
  for _, cell in ipairs(UI.poolCells or {}) do
    if cell._skillId == skillId then return cell end
  end
end

local function modeTile(list, skillId, mode)
  for _, tile in ipairs(list or {}) do
    if tile._skillId == skillId and tile._mode == mode then return tile end
  end
end

local function areaTypeDropdownOptions()
  local dropdown = assert(UI.areaTypeDropdown, "缺少区域类型下拉")
  dropdown:GenerateMenu()
  return dropdown._menuOptions or {}
end

local function chooseAreaType(value)
  for _, option in ipairs(areaTypeDropdownOptions()) do
    if option.value == value then
      option.setSelected(value)
      areaTypeDropdownOptions()
      return option
    end
  end
  error("找不到区域类型选项：" .. tostring(value))
end

local EXPECTED_GOLD = "|cffffd100"
local EXPECTED_RESET = "|r"
local EXPECTED_SKILL_TIPS = {
  cheap_shot = {
    name = "偷袭", areas = "目标", modes = {
      { key = "targetdebuff", label = "目标", body = "你施加给当前目标的偷袭效果存在时显示，切换目标或效果结束即消失" },
    },
  },
  cold_blood = {
    name = "冷血", areas = "技能", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用，目标可攻击时显示" },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗，目标可攻击时显示" },
    },
  },
  gouge = {
    name = "凿击", areas = "追踪", modes = {
      { key = "selfbuff", label = "追踪", body = "对敌人释放凿击后显示，切换目标不影响追踪，直到凿击效果结束" },
    },
  },
  strike = {
    name = "刺击", areas = "技能", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用，战斗中，目标可攻击；敏锐天赋「靴中剑」点满 5 级时，连击点小于等于 3 时显示" },
    },
  },
  rupture = {
    name = "割裂", areas = "技能", modes = {
      {
        key = "missing", label = "空缺",
        body = "战斗中，目标可攻击，客户端当前可施放，目标没有割裂，连击点 4/5 时显示",
        warning = "需要在暴雪CDM配置割裂监控才生效",
      },
    },
  },
  slice_and_dice = {
    name = "切割", areas = "技能", modes = {
      {
        key = "missing", label = "空缺",
        body = "战斗中，目标可攻击，客户端当前可施放，自身没有切割，连击点 1 及以上时显示",
        warning = "需要在暴雪CDM配置切割监控才生效",
      },
    },
  },
  death_mark = {
    name = "死亡印记", areas = "技能 | 目标", modes = {
      {
        key = "ready", label = "就绪",
        body = "冷却就绪，技能可用，战斗中，目标可攻击，目标有绞喉和割裂，连击点 4/5 时显示",
        warning = "需要在暴雪CDM配置绞喉和割裂监控才生效",
      },
      { key = "targetdebuff", label = "目标", body = "你施加给当前目标的死亡印记效果存在时显示，切换目标或效果结束即消失" },
    },
  },
  poison = {
    name = "毒药", areas = "技能", modes = {
      { key = "missing", label = "空缺", body = "目标可攻击，任一已装备武器缺少有效毒药，或其毒药剩余时间不足 5 分钟、剩余次数不足 20 时显示" },
    },
  },
  poison_needle = {
    name = "毒针", areas = "追踪", modes = {
      { key = "selfbuff", label = "追踪", body = "获得毒针效果时显示，效果结束即消失" },
    },
  },
  sprint = {
    name = "疾跑", areas = "技能 | 追踪", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用时显示" },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗时显示" },
      { key = "selfbuff", label = "追踪", body = "获得疾跑效果时显示，效果结束即消失" },
    },
  },
  garrote = {
    name = "绞喉", areas = "技能", modes = {
      {
        key = "missing", label = "空缺",
        body = "战斗中，目标可攻击，客户端当前可施放，目标没有绞喉，连击点小于等于 3 时显示",
        warning = "需要在暴雪CDM配置绞喉监控才生效",
      },
    },
  },
  kidney_shot = {
    name = "肾击", areas = "技能 | 目标", modes = {
      { key = "cooldown", label = "冷却", body = "冷却中时显示" },
      { key = "targetdebuff", label = "目标", body = "你施加给当前目标的肾击效果存在时显示，切换目标或效果结束即消失" },
    },
  },
  blind = {
    name = "致盲", areas = "追踪", modes = {
      { key = "selfbuff", label = "追踪", body = "对敌人释放致盲后显示，切换目标不影响追踪，直到致盲效果结束" },
    },
  },
  riposte = {
    name = "还击", areas = "技能", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用，战斗中，目标可攻击时显示" },
    },
  },
  evasion = {
    name = "闪避", areas = "技能 | 追踪", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用时显示" },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗时显示" },
      { key = "selfbuff", label = "追踪", body = "获得闪避效果时显示，效果结束即消失" },
    },
  },
  blade_flurry = {
    name = "剑刃乱舞", areas = "技能 | 追踪", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用时显示" },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗时显示" },
      { key = "selfbuff", label = "追踪", body = "获得剑刃乱舞效果时显示，效果结束即消失" },
    },
  },
  adrenaline_rush = {
    name = "冲动", areas = "技能 | 追踪", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用时显示" },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗时显示" },
      { key = "selfbuff", label = "追踪", body = "获得冲动效果时显示，效果结束即消失" },
    },
  },
  sap = {
    name = "闷棍", areas = "追踪", modes = {
      { key = "selfbuff", label = "追踪", body = "对敌人释放闷棍后显示，切换目标不影响追踪，直到闷棍效果结束" },
    },
  },
  premeditation = {
    name = "预谋", areas = "技能", modes = {
      { key = "ready", label = "就绪", body = "冷却就绪，技能可用，目标可攻击，连击点小于等于 3 时显示" },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗，目标可攻击时显示" },
    },
  },
  ghostly_strike = {
    name = "鬼魅攻击", areas = "技能", modes = {
      {
        key = "ready", label = "就绪",
        body = "冷却就绪，技能可用，战斗中，目标可攻击，目标没有绞喉时显示",
        warning = "需要在暴雪CDM配置绞喉监控才生效",
      },
      { key = "cooldown", label = "冷却", body = "冷却中，非战斗，目标可攻击时显示" },
    },
  },
}

local function expectedConditionText(mode)
  local text = mode.body
  if mode.warning then
    text = text .. "，" .. EXPECTED_GOLD .. mode.warning .. EXPECTED_RESET
  end
  return text
end

local function expectedPoolLines(skillId)
  local entry = assert(EXPECTED_SKILL_TIPS[skillId], "缺少技能池期望：" .. tostring(skillId))
  local lines = { entry.name, "支持区域：" .. entry.areas, "支持监控：" }
  for _, mode in ipairs(entry.modes) do
    lines[#lines + 1] = "    " .. mode.label .. "：" .. expectedConditionText(mode)
  end
  return lines
end

local function expectedModeCondition(skillId, modeKey)
  local entry = assert(EXPECTED_SKILL_TIPS[skillId], "缺少技能期望：" .. tostring(skillId))
  for _, mode in ipairs(entry.modes) do
    if mode.key == modeKey then return expectedConditionText(mode) end
  end
  error("缺少模式期望：" .. tostring(skillId) .. "/" .. tostring(modeKey))
end

local function expectedModeTitle(skillId, modeKey)
  local entry = assert(EXPECTED_SKILL_TIPS[skillId], "缺少技能期望：" .. tostring(skillId))
  for _, mode in ipairs(entry.modes) do
    if mode.key == modeKey then return entry.name .. " · " .. mode.label end
  end
  error("缺少模式标题期望：" .. tostring(skillId) .. "/" .. tostring(modeKey))
end

local function textLinesEqual(actual, expected)
  if #actual ~= #expected then return false end
  for i = 1, #expected do
    if actual[i] ~= expected[i] then return false end
  end
  return true
end

local function textLinesDiff(actual, expected)
  local max = math.max(#actual, #expected)
  for i = 1, max do
    if actual[i] ~= expected[i] then
      return tostring(i) .. ": " .. tostring(actual[i]) .. " <> " .. tostring(expected[i])
    end
  end
end

local function checkAreaTooltipTexts(areaType, tiles)
  local checked = 0
  for _, option in ipairs(NS.Areas.EligibleOptions(areaType)) do
    local tile = assert(modeTile(tiles, option.skill.id, option.mode),
      "缺少区域图标：" .. option.skill.id .. "/" .. option.mode)
    assert(tile._usable == true, "区域图标应为可用：" .. option.skill.id .. "/" .. option.mode)
    hover(tile, true)
    local title = expectedModeTitle(option.skill.id, option.mode)
    local condition = expectedModeCondition(option.skill.id, option.mode)
    local expected = { title, condition }
    check("界面：" .. areaType .. " 区域图标完整文案：" .. title,
      textLinesEqual(TOOLTIP.lines, expected)
      and TOOLTIP.colors and TOOLTIP.colors[2]
      and TOOLTIP.colors[2][1] == 1 and TOOLTIP.colors[2][2] == 1 and TOOLTIP.colors[2][3] == 1
      and not table.concat(TOOLTIP.lines, "\n"):find("额外判断", 1, true),
      textLinesDiff(TOOLTIP.lines, expected))
    hover(tile, false)
    checked = checked + 1
  end
  return checked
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

local function containerFor(areaId)
  return _G["DingArea_" .. tostring(areaId)]
end

local function startDrag(tile)
  local fn = assert(tile and tile:GetScript("OnDragStart"), "图标不可拖动")
  fn(tile)
end

local function rect(frame, left, bottom, width, height)
  frame._rect = { left = left, bottom = bottom, width = width, height = height }
end

-- 离线没有真实排版；给当前区域页的显示/不显示控件补上不重叠的屏幕矩形，用于 CDM 式拖动命中测试。
local function assignGeometry()
  if not UI.displayHeader or not UI.hiddenHeader then return end
  rect(UI.displayHeader, 0, 480, 368, 21)
  rect(UI.hiddenHeader, 0, 260, 368, 21)
  local shownRows = math.max(1, math.ceil(#UI.shownTiles / 8))
  local shownHeight = math.max(50, shownRows * 50)
  rect(UI.displayGrid, 0, 340, 364, shownHeight)
  for i, tile in ipairs(UI.shownTiles) do
    local row = math.floor((i - 1) / 8)
    rect(tile, ((i - 1) % 8) * 46, 340 + shownHeight - 50 - row * 50, 46, 50)
  end
  local hiddenRows = math.max(1, math.ceil(#UI.hiddenTiles / 8))
  local hiddenHeight = math.max(50, hiddenRows * 50)
  rect(UI.hiddenGrid, 0, 100, 364, hiddenHeight)
  for i, tile in ipairs(UI.hiddenTiles) do
    local row = math.floor((i - 1) / 8)
    rect(tile, ((i - 1) % 8) * 46, 100 + hiddenHeight - 50 - row * 50, 46, 50)
  end
end

local function updateDrag()
  local monitor = UI.dragMonitor
  local fn = monitor and monitor:GetScript("OnUpdate")
  if fn then fn(monitor, 0) end
end

local function mouseUp(button)
  local monitor = UI.dragMonitor
  local fn = monitor and monitor:GetScript("OnEvent")
  if fn then fn(monitor, "GLOBAL_MOUSE_UP", button or "LeftButton") end
end

local function dragTo(source, target, cursorX)
  startDrag(source)
  assignGeometry()
  local x, y
  if target == UI.displayHeader then
    x, y = 80, 490
  elseif target == UI.hiddenHeader then
    x, y = 80, 270
  elseif target == UI.hiddenGrid then
    x, y = 80, 120
  else
    local targetRect = assert(target and target._rect, "拖放目标没有屏幕矩形")
    local after = cursorX ~= nil and cursorX >= 23
    x = targetRect.left + (after and targetRect.width * 0.8 or targetRect.width * 0.2)
    y = targetRect.bottom + targetRect.height / 2
  end
  CURSOR_X, CURSOR_Y = x, y
  updateDrag()
  mouseUp("LeftButton")
  advance(0)
end

local function cancelDrag(tile)
  startDrag(tile)
  assignGeometry()
  CURSOR_X, CURSOR_Y = 0, 0
  updateDrag()
  mouseUp("RightButton")
  advance(0)
end

local function clickRename(areaId)
  assert(C.view == "area" and C.selectedAreaId == areaId, "当前不在指定区域页")
  assert(UI.renameButton and UI.renameButton:IsShown(), "重命名按钮未显示")
  click(UI.renameButton)
end

local function clickDelete(areaId)
  assert(C.view == "area" and C.selectedAreaId == areaId, "当前不在指定区域页")
  assert(UI.deleteButton and UI.deleteButton:IsShown(), "删除按钮未显示")
  click(UI.deleteButton)
end

-- 清理旧用例留下的区域，从“新角色没有区域”开始。
C.Close()
E.editing = false
E.staged = {}
E.dirty = false
DingCharacterDB.nextAreaId = 1
for _, area in ipairs(copyValue(DingCharacterDB.areas)) do NS.Areas.Delete(area.id) end
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
DingDB = DingDB or { errorLog = {}, perf = {} }
advance(0)
SHOW_UI_PANEL_CALLS = {}
MENU_OPENED = {}
DRAGGED_ITEM = { pickups = {}, clears = 0 }
SOUNDS_PLAYED = {}
CURSOR_X, CURSOR_Y = 0, 0
TOOLTIP = { shown = false, owner = nil, lines = {} }
SettingsPanel.shown = true

-- 配置页用例显式把 20 个预置技能都设为已学；需要验证「未学会」的用例再逐项改 LEARNED。
local function setSkillLearned(skillId, learned)
  local skill = NS.GetSkill(skillId)
  for _, spellId in ipairs(skill.spells or {}) do LEARNED[spellId] = learned end
  if skill.learnedSpell then LEARNED[skill.learnedSpell] = learned end
  if skill.learnedTalent then
    local class = NS.GetClassRules()
    local talent = class and class.talents and class.talents[skill.learnedTalent]
    if talent then TRAIT_RANKS[talent.nodeID] = learned and 1 or 0 end
  end
end
for _, skill in ipairs(NS.Areas.Skills()) do setSkillLearned(skill.id, true) end
NS.RefreshLearned()
CooldownViewerSettings = CreateFrame("Frame", "CooldownViewerSettings", UIParent)
CooldownViewerSettings:SetSize(399, 609)
CooldownViewerSettings:Hide()

-- 1. 首页：原生窗口、430×609 新布局、右侧标签、固定头、原生滚动、8 列只读池。
check("配置：新角色没有区域", #NS.Areas.List() == 0)
SlashCmdList["DING"]("")
check("配置：无参数 /ding 打开独立窗口", C.frame and C.frame:IsShown())
check("配置：默认进入技能池首页", C.view == "pool" and C.selectedAreaId == nil)
check("界面：窗口继承原生 ButtonFrameTemplate，标题为 Ding",
  C.frame.template == "ButtonFrameTemplate" and C.frame.title == "Ding")
check("界面：窗口左上角原生 portrait 位加载 Ding 图标",
  C.frame.PortraitContainer and C.frame.PortraitContainer.portrait
  and C.frame.PortraitContainer.portrait.texture == "Interface\\AddOns\\Ding\\Media\\DingPortrait.tga")
check("界面：窗口为 430×609，page 402×556，左上 12,-24",
  C.frame.size[1] == 430 and C.frame.size[2] == 609
  and UI.page.size[1] == 402 and UI.page.size[2] == 556
  and UI.page.lastPoint and UI.page.lastPoint.relativeTo == C.frame
  and UI.page.lastPoint.x == 12 and UI.page.lastPoint.y == -24)
check("界面：固定头 402×48 是 page 的子级、scroll 的兄弟，层级高于滚动内容",
  UI.fixedHead and UI.fixedHead.parent == UI.page and UI.fixedHead.size[1] == 402
  and UI.fixedHead.size[2] == 48 and UI.fixedHead.lastPoint.y == 0
  and UI.fixedHead:GetFrameLevel() == UI.page:GetFrameLevel() + 3)
check("界面：原生 ScrollFrameTemplate + MinimalScrollBar，滚动视口在固定头下方 508 高",
  UI.rightScroll.template == "ScrollFrameTemplate" and UI.rightScroll.parent == UI.page
  and UI.rightScroll.lastPoint and UI.rightScroll.lastPoint.point == "BOTTOMRIGHT"
  and UI.rightScroll.size[1] == 402 and UI.rightScroll.size[2] == 508
  and UI.rightContent.parent == UI.rightScroll and UI.rightScroll:GetScrollChild() == UI.rightContent
  and UI.rightScrollBar == UI.rightScroll.ScrollBar
  and UI.rightScrollBar.ftype == "EventFrame" and UI.rightScrollBar.template == "MinimalScrollBar"
  and UI.rightScrollBar.hideIfUnscrollable == false
  and UI.rightScrollBar.hideTrackIfThumbExceedsTrack == true
  and UI.rightScrollBar.lastPoint and UI.rightScrollBar.lastPoint.relativeTo == UI.rightScroll
  and UI.rightScrollBar.lastPoint.x == -8 and UI.rightScrollBar.lastPoint.y == 0)
check("界面：不再有左侧栏、自绘细滚动条或旧说明区",
  UI.sidebar == nil and UI.areaScroll == nil and UI.areaRows == nil
  and UI.notes == nil and UI.notesDivider == nil and UI.homeTab ~= nil
  and UI.rightScrollBar.ftype ~= "Slider")
check("界面：窗口使用 native character-panel-background 图集",
  C.frame._nativeBg and C.frame._nativeBg.atlas == "character-panel-background")
check("界面：配置弹层使用 DIALOG 层（菜单的 FULLSCREEN_DIALOG 层可以盖在它上面）", UI.modal.strata == "DIALOG")
check("界面：footer 只用透明锚定容器，锚在 frame 底边 +4、高 22，不自绘黑色底板或分隔线",
  UI.footer and UI.footer.size[2] == 22 and UI.footer.lastPoint
  and UI.footer.lastPoint.y == 4
  and (not UI.footer.textures or #UI.footer.textures == 0))
check("界面：底部编辑模式按钮为 112×22，锚在主窗右下 -3,+4（与 CDM UndoButton 同位置）",
  UI.enterEditModeButton:GetText() == "编辑模式"
  and UI.enterEditModeButton.parent == UI.footer
  and UI.enterEditModeButton.size[1] == 112 and UI.enterEditModeButton.size[2] == 22
  and UI.enterEditModeButton.lastPoint
  and UI.enterEditModeButton.lastPoint.point == "BOTTOMRIGHT"
  and UI.enterEditModeButton.lastPoint.relativeTo == C.frame
  and UI.enterEditModeButton.lastPoint.relativePoint == "BOTTOMRIGHT"
  and UI.enterEditModeButton.lastPoint.x == -3 and UI.enterEditModeButton.lastPoint.y == 4)
hover(UI.enterEditModeButton, true)
check("界面：编辑模式按钮悬停恢复原有说明 Tooltip",
  TOOLTIP.shown and #TOOLTIP.lines == 1
  and TOOLTIP.lines[1] == "在编辑模式中调整区域位置、图标样式和显隐")
hover(UI.enterEditModeButton, false)
check("界面：编辑模式按钮移出后 Tooltip 隐藏", TOOLTIP.shown == false)

-- 1b. 配置窗口位置：默认左上对齐原生 CDM 设置窗口；仅实际重叠时固定右移 63 UI（标签 55 + 8）。
local cdmSettings = CooldownViewerSettings
local DING_DEFAULT_POINT = { point = "TOPLEFT", relativeTo = UIParent, relativePoint = "TOPLEFT", x = 16, y = -116 }
local function dingAtDefaultPoint()
  local p = C.frame.lastPoint
  return p and p.point == DING_DEFAULT_POINT.point and p.relativeTo == UIParent
    and (p.relativePoint or p.point) == "TOPLEFT" and p.x == 16 and p.y == -116
end
local function setWindowRect(frame, left, top, width, height)
  frame._rect = { left = left, bottom = 1080 - top - height, width = width, height = height }
end
check("窗口位置：默认左上 16,-116 对齐原生 CDM 设置窗口", dingAtDefaultPoint())
check("窗口位置：已给原生 CDM 设置窗挂上显示/隐藏钩子",
  cdmSettings.hookScripts and cdmSettings.hookScripts.OnShow and cdmSettings.hookScripts.OnHide)
setWindowRect(C.frame, 16, 116, 430, 609)
setWindowRect(cdmSettings, 16, 116, 399, 609)
cdmSettings:Show()
fireFrameHook(cdmSettings, "OnShow")
check("窗口位置：原生 CDM 设置显示且实际矩形重叠时，Ding 固定右移 63 UI、顶部保持",
  C.frame.lastPoint and C.frame.lastPoint.point == "TOPLEFT"
  and C.frame.lastPoint.relativeTo == cdmSettings
  and (C.frame.lastPoint.relativePoint or C.frame.lastPoint.point) == "TOPRIGHT"
  and C.frame.lastPoint.x == 63 and C.frame.lastPoint.y == 0)
cdmSettings:Hide()
fireFrameHook(cdmSettings, "OnHide")
check("窗口位置：关闭 CDM 设置后恢复到避让前的位置", dingAtDefaultPoint())
setWindowRect(cdmSettings, 800, 116, 399, 609)
cdmSettings:Show()
fireFrameHook(cdmSettings, "OnShow")
check("窗口位置：CDM 设置被移动后实际不重叠，不避让 Ding", dingAtDefaultPoint())
setWindowRect(cdmSettings, 16, 116, 399, 609)
cdmSettings:Hide()
fireFrameHook(cdmSettings, "OnHide")
C.Close()
cdmSettings:Show()
setWindowRect(C.frame, 16, 116, 430, 609)
SlashCmdList["DING"]("")
check("窗口位置：Ding 在 CDM 设置已打开且重叠时打开，也直接右移避让",
  C.frame:IsShown() and C.frame.lastPoint and C.frame.lastPoint.relativeTo == cdmSettings
  and C.frame.lastPoint.point == "TOPLEFT"
  and (C.frame.lastPoint.relativePoint or C.frame.lastPoint.point) == "TOPRIGHT"
  and C.frame.lastPoint.x == 63 and C.frame.lastPoint.y == 0)
C.frame:ClearAllPoints()
C.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 950, -80)
cdmSettings:Hide()
fireFrameHook(cdmSettings, "OnHide")
check("窗口位置：避让期间被其它插件挪走 Ding 后，CDM 关闭不强行还原",
  C.frame.lastPoint and C.frame.lastPoint.relativeTo == UIParent
  and C.frame.lastPoint.x == 950 and C.frame.lastPoint.y == -80)
C.frame:ClearAllPoints()
C.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
setWindowRect(C.frame, 16, 116, 430, 609)

-- 1c. 右侧 LargeSideTabButtonTemplate 标签：首页职业图标 + 区域首字 + ＋。
check("标签：无区域时只有首页标签和＋标签",
  #UI.tabs == 2 and UI.tabs[1] == UI.homeTab and UI.tabs[2] == UI.plusTab)
check("标签：首页用 LargeSideTabButtonTemplate、55×55、锚在窗口右上外侧向下 28",
  UI.homeTab.template == "LargeSideTabButtonTemplate"
  and UI.homeTab.size[1] == 55 and UI.homeTab.size[2] == 55
  and UI.homeTab.lastPoint and UI.homeTab.lastPoint.relativeTo == C.frame
  and UI.homeTab.lastPoint.point == "TOPLEFT" and UI.homeTab.lastPoint.x == 0 and UI.homeTab.lastPoint.y == -28
  and UI.homeTab.tooltipText == "首页" and UI.homeTab.checked == true)
check("标签：首页标签为当前职业图标动态 atlas，32×32",
  UI.homeTab.Icon.atlas == "classicon-rogue" and UI.homeTab.Icon.size[1] == 32
  and UI.homeTab.Icon.size[2] == 32)
check("标签：＋标签用原生 editmode-new-layout-plus 18×18、整体缩到 40×40 并左边缘对齐",
  UI.plusTab.template == "LargeSideTabButtonTemplate"
  and UI.plusTab.size[1] == 55 and UI.plusTab.size[2] == 55
  and math.abs((UI.plusTab.scale or 1) - 40 / 55) < 0.0001
  and UI.plusTab.Icon.atlas == "editmode-new-layout-plus"
  and UI.plusTab.Icon.size[1] == 18 and UI.plusTab.Icon.size[2] == 18
  and UI.plusTab.tooltipText == "新建区域"
  and UI.plusTab.checked == false
  and UI.plusTab.lastPoint and UI.plusTab.lastPoint.relativeTo == UI.homeTab
  and UI.plusTab.lastPoint.point == "TOPLEFT"
  and UI.plusTab.lastPoint.relativePoint == "BOTTOMLEFT"
  and UI.plusTab.lastPoint.x == 0 and UI.plusTab.lastPoint.y == -3)
local hintInfo = HELPTIPS.active[C.frame] and HELPTIPS.active[C.frame].info
check("引导：无区域时＋标签上有原生 HelpTip（气泡不随＋缩放，箭头仍指向＋），文案/懂了/右侧指向",
  hintInfo ~= nil and hintInfo.text == "新建区域后配置区域内监控，点击这里新建第一个区域"
  and HELPTIPS.lastParent == C.frame and HELPTIPS.lastRelative == UI.plusTab
  and hintInfo.buttonStyle == HelpTip.ButtonStyle.GotIt
  and hintInfo.targetPoint == HelpTip.Point.RightEdgeCenter
  and hintInfo.alignment == HelpTip.Alignment.Center
  and hintInfo.autoHideWhenTargetHides == true)
local hintShows = HELPTIPS.shownCount
if hintInfo and hintInfo.onAcknowledgeCallback then hintInfo.onAcknowledgeCallback() end
HELPTIPS.active[C.frame] = nil
C.Refresh()
check("引导：点「懂了」后同一次窗口里普通刷新不再次弹出",
  HELPTIPS.shownCount == hintShows and HELPTIPS.active[C.frame] == nil)
C.Close()
C.Open()
check("引导：关闭窗口再打开、仍无区域时重新显示 HelpTip",
  HELPTIPS.active[C.frame] ~= nil and HELPTIPS.shownCount == hintShows + 1)
check("标签：首页顶部紧凑行在 fixedHead 内，不在 ScrollChild 内",
  UI.compactRow and UI.compactRow.parent == UI.fixedHead
  and UI.compactName and UI.compactTextW and UI.compactName:GetText() == "Rogue"
  and UI.compactRow.size[2] == 28
  and UI.compactRow.lastPoint and UI.compactRow.lastPoint.point == "CENTER"
  and UI.compactRow.lastPoint.relativeTo == UI.fixedHead
  and UI.compactRow.lastPoint.relativePoint == "TOP"
  and UI.compactRow.lastPoint.x == 0 and UI.compactRow.lastPoint.y == -20.5
  and UI.compactName.lastPoint.y == -2
  and UI.compactIcon.atlas == "UI-HUD-UnitFrame-Player-Portrait-ClassIcon-Rogue"
  and UI.compactIcon.size[1] == 28 and UI.compactIcon.size[2] == 28)
check("界面：技能池页不再显示页面标题或说明文字",
  UI.poolHeader == nil and not hasText(UI.rightContent, "技能池")
  and UI.poolDescription == nil and UI.guideText == nil and UI.guideTitle == nil)
check("配置：首页展示当前职业全部 20 个预置技能", #UI.poolCells == 20, #UI.poolCells)
local poolNames = {}
for _, cell in ipairs(UI.poolCells) do
  local skill = cell._dingTooltipSkill
  local name = skill and (skill.name or skill.id) or ""
  local expectedText = C.SplitLabelText(name) or name
  check("配置：技能池格子含图标、技能名称与悬停数据（" .. name .. "）",
    name ~= "" and #cell.textures > 0 and cell._caption ~= nil
    and cell._caption:GetText() == expectedText and cell._caption.justifyH == "CENTER"
    and cell._caption.wordWrap == true
    and cell._caption.color and cell._caption.color[1] == 1
    and cell._caption.color[2] == 1 and cell._caption.color[3] == 1
    and cell._caption.lastPoint and cell._caption.lastPoint.relativeTo == cell.textures[1]
    and cell._caption.lastPoint.relativePoint == "BOTTOM" and cell._caption.lastPoint.y == 0)
  poolNames[name] = true
end
check("配置：技能池含闷棍等职业全部预置技能",
  poolNames["闷棍"] == true and poolNames["鬼魅攻击"] == true
  and poolNames["绞喉"] == true and poolNames["割裂"] == true
  and poolNames["死亡印记"] == true)
check("配置：技能池只读，没有点选编辑", UI.poolCells[1]:GetScript("OnClick") == nil)
check("界面：8 列网格 42×42、列距 4、标题条 368 宽居中；长技能名 4–5 字第 2 字换行、6 字第 3 字换行",
  UI.poolCells[1].size[1] == 42
  and UI.poolCells[1].lastPoint.relativeTo == UI.poolGrids[GROUP_GENERAL]
  and UI.poolCells[1].lastPoint.x == 0 and UI.poolCells[1].lastPoint.y == 0
  and UI.poolCells[8].lastPoint.x == 7 * 46 and UI.poolCells[8].lastPoint.y == 0
  and UI.poolCells[9].lastPoint.x == 0
  and UI.poolCells[9].lastPoint.y == -(42 + 18 + 8)
  and UI.poolGrids[GROUP_GENERAL].lastPoint.x == 9
  and UI.poolGrids[GROUP_GENERAL].lastPoint.y == -36
  and UI.poolHeaders[GROUP_GENERAL].size[1] == 368
  and UI.poolHeaders[GROUP_GENERAL].lastPoint.x == 7
  and UI.poolHeaders[GROUP_GENERAL].lastPoint.y == 0
  and UI.rightContent.size[1] == 402 and UI.rightContent.size[2] >= 508
  and C.SplitLabelText("鬼魅攻击") == "鬼魅\n攻击"
  and C.SplitLabelText("剑刃乱舞") == "剑刃\n乱舞"
  and C.SplitLabelText("死亡印记") == "死亡\n印记"
  and C.SplitLabelText("一二三四五") == "一二\n三四五"
  and C.SplitLabelText("一二三四五六") == "一二三\n四五六"
  and C.SplitLabelText("切割") == "切割")
check("界面：原生滚动条不藏轨道且未溢出不显示滑块，滚动内容可到顶部",
  UI.rightScroll:GetVerticalScrollRange() > 0
  and UI.rightScroll:GetVerticalScroll() == 0
  and UI.rightScrollBar == UI.rightScroll.ScrollBar)
UI.rightScroll:SetVerticalScroll(24)
check("界面：右栏滚动位置变化后可读回", UI.rightScroll:GetVerticalScroll() == 24)
UI.rightScroll:SetVerticalScroll(0)

--[==[ 旧 540×640 布局与自绘滚动条用例（已由新布局用例取代；保留原文便于对照历史）。
-- 1. 首页：原生窗口、列表行、静态标题、底部 footer、紧凑 5 列与只读池。
check("配置：新角色没有区域", #NS.Areas.List() == 0)
SlashCmdList["DING"]("")
check("配置：无参数 /ding 打开独立窗口", C.frame and C.frame:IsShown())
check("配置：默认进入技能池首页", C.view == "pool" and C.selectedAreaId == nil)
check("界面：窗口继承原生 ButtonFrameTemplate，标题为 Ding",
  C.frame.template == "ButtonFrameTemplate" and C.frame.title == "Ding")
check("界面：窗口左上角原生 portrait 位加载 Ding 图标",
  C.frame.PortraitContainer and C.frame.PortraitContainer.portrait
  and C.frame.PortraitContainer.portrait.texture == "Interface\\AddOns\\Ding\\Media\\DingPortrait.tga")
check("界面：窗口仍为 540×640，按新总概念说明区与原生 footer 重算滚动视口",
  C.frame.size[1] == 540 and C.frame.size[2] == 640
  and UI.sidebar.size[2] == 446 and UI.areaScroll.size[2] == 362
  and UI.areaScroll.lastPoint and UI.areaScroll.lastPoint.y == -74
  and UI.rightScroll.size[2] == 430
  and UI.rightHost.lastPoint and UI.rightHost.lastPoint.y == 136)
check("界面：右栏用原生 InsetFrameTemplate 内容底板",
  UI.rightInset and UI.rightInset.template == "InsetFrameTemplate"
  and UI.rightInset.parent == UI.rightHost)
check("界面：侧栏技能池行高 26",
  UI.homeTab.size[2] == 26)
check("界面：新建区域改 16×16 纯图标加号（editmode-new-layout-plus），在区域标题行右侧",
  UI.plusTab.size[1] == 16 and UI.plusTab.size[2] == 16
  and UI.plusTab:GetText() == ""
  and UI.plusTab.textures and UI.plusTab.textures[1]
  and UI.plusTab.textures[1].atlas == "editmode-new-layout-plus"
  and UI.plusTab.lastPoint and UI.plusTab.lastPoint.point == "TOPRIGHT"
  and UI.plusTab.lastPoint.relativeTo == UI.sidebar
  and UI.plusTab.lastPoint.x == -10 and UI.plusTab.lastPoint.y == -48)
check("界面：说明区只用一条原生渐变细线收口，不自绘色块",
  UI.notesDivider and UI.notesDivider.texture == "Interface\\Common\\UI-TooltipDivider-Transparent"
  and UI.notesDivider.size[1] == 508 and UI.notesDivider.size[2] == 8
  and UI.notesDivider.point and UI.notesDivider.point.relativeTo == UI.notes
  and UI.notesDivider.point.y == 6
  and UI.notesDivider.alpha == 0.6 and not UI.notesDivider.colorTexture)
check("界面：窗口使用 native character-panel-background 图集",
  C.frame._nativeBg and C.frame._nativeBg.atlas == "character-panel-background")
check("界面：配置弹层使用 DIALOG 层（菜单的 FULLSCREEN_DIALOG 层可以盖在它上面）", UI.modal.strata == "DIALOG")
check("界面：footer 只用透明锚定容器，锚在 frame 底边 +4、高 22，不自绘黑色底板或分隔线",
  UI.footer and UI.footer.size[2] == 22 and UI.footer.lastPoint
  and UI.footer.lastPoint.y == 4
  and (not UI.footer.textures or #UI.footer.textures == 0))
check("界面：配置窗口按钮文案为「编辑模式」，锚在主窗右下 -3,+4（与 CDM UndoButton 同位置）",
  UI.enterEditModeButton:GetText() == "编辑模式"
  and UI.enterEditModeButton.parent == UI.footer
  and UI.enterEditModeButton.size[1] == 112 and UI.enterEditModeButton.size[2] == 22
  and UI.enterEditModeButton.lastPoint
  and UI.enterEditModeButton.lastPoint.point == "BOTTOMRIGHT"
  and UI.enterEditModeButton.lastPoint.relativeTo == C.frame
  and UI.enterEditModeButton.lastPoint.relativePoint == "BOTTOMRIGHT"
  and UI.enterEditModeButton.lastPoint.x == -3 and UI.enterEditModeButton.lastPoint.y == 4)
check("界面：底部说明区在 footer 正上方、通栏同宽、固定无自绘底色",
  UI.notes and UI.notes.parent == C.frame
  and UI.notes.size[1] == 508 and UI.notes.size[2] == 100
  and UI.notes.lastPoint and UI.notes.lastPoint.relativeTo == UI.footer
  and UI.notes.lastPoint.point == "BOTTOMLEFT" and UI.notes.lastPoint.y == 4
  and #UI.notes.textures == 1 and UI.notes.textures[1] == UI.notesDivider)
check("界面：底部说明区不再创建文字控件和文字变量，只保留空白占位",
  UI.noteText == nil and UI.noteHintText == nil
  and UI.notes and UI.notes.size[1] == 508 and UI.notes.size[2] == 100
  and #UI.notes.textures == 1 and UI.notes.textures[1] == UI.notesDivider)
check("界面：左下常驻说明已移除", UI.guideText == nil and UI.guideTitle == nil)
check("界面：编辑模式按钮不再附带说明文字提示",
  UI.enterEditModeButton:GetScript("OnEnter") == nil
  and UI.enterEditModeButton:GetScript("OnLeave") == nil)

-- 1b. 配置窗口位置：默认左上对齐原生 CDM 设置窗口；仅实际重叠时固定右移 63 UI（标签 55 + 8）。
local cdmSettings = CooldownViewerSettings
local DING_DEFAULT_POINT = { point = "TOPLEFT", relativeTo = UIParent, relativePoint = "TOPLEFT", x = 16, y = -116 }
local function dingAtDefaultPoint()
  local p = C.frame.lastPoint
  return p and p.point == DING_DEFAULT_POINT.point and p.relativeTo == UIParent
    and (p.relativePoint or p.point) == "TOPLEFT" and p.x == 16 and p.y == -116
end
local function setWindowRect(frame, left, top, width, height)
  frame._rect = { left = left, bottom = 1080 - top - height, width = width, height = height }
end
check("窗口位置：默认左上 16,-116 对齐原生 CDM 设置窗口", dingAtDefaultPoint())
check("窗口位置：已给原生 CDM 设置窗挂上显示/隐藏钩子",
  cdmSettings.hookScripts and cdmSettings.hookScripts.OnShow and cdmSettings.hookScripts.OnHide)
setWindowRect(C.frame, 16, 116, 540, 640) -- y 表示从屏幕顶部算的像素偏移
setWindowRect(cdmSettings, 16, 116, 399, 609)
cdmSettings:Show()
fireFrameHook(cdmSettings, "OnShow")
check("窗口位置：原生 CDM 设置显示且实际矩形重叠时，Ding 固定右移 63 UI、顶部保持",
  C.frame.lastPoint and C.frame.lastPoint.point == "TOPLEFT"
  and C.frame.lastPoint.relativeTo == cdmSettings
  and (C.frame.lastPoint.relativePoint or C.frame.lastPoint.point) == "TOPRIGHT"
  and C.frame.lastPoint.x == 63 and C.frame.lastPoint.y == 0)
cdmSettings:Hide()
fireFrameHook(cdmSettings, "OnHide")
check("窗口位置：关闭 CDM 设置后恢复到避让前的位置", dingAtDefaultPoint())
setWindowRect(cdmSettings, 800, 116, 399, 609)
cdmSettings:Show()
fireFrameHook(cdmSettings, "OnShow")
check("窗口位置：CDM 设置被移动后实际不重叠，不避让 Ding",
  dingAtDefaultPoint())
setWindowRect(cdmSettings, 16, 116, 399, 609)
cdmSettings:Hide()
fireFrameHook(cdmSettings, "OnHide")
C.Close()
cdmSettings:Show()
setWindowRect(C.frame, 16, 116, 540, 640)
SlashCmdList["DING"]("")
check("窗口位置：Ding 在 CDM 设置已打开且重叠时打开，也直接右移避让",
  C.frame:IsShown() and C.frame.lastPoint and C.frame.lastPoint.relativeTo == cdmSettings
  and C.frame.lastPoint.point == "TOPLEFT"
  and (C.frame.lastPoint.relativePoint or C.frame.lastPoint.point) == "TOPRIGHT"
  and C.frame.lastPoint.x == 63 and C.frame.lastPoint.y == 0)
C.frame:ClearAllPoints()
C.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 950, -80)
cdmSettings:Hide()
fireFrameHook(cdmSettings, "OnHide")
check("窗口位置：避让期间被其它插件挪走 Ding 后，CDM 关闭不强行还原",
  C.frame.lastPoint and C.frame.lastPoint.relativeTo == UIParent
  and C.frame.lastPoint.x == 950 and C.frame.lastPoint.y == -80)
C.frame:ClearAllPoints()
C.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
setWindowRect(C.frame, 16, 116, 540, 640)
hover(UI.plusTab, true)
check("界面：新建区域加号悬停显示单行「新建区域」提示",
  TOOLTIP.shown and #TOOLTIP.lines == 1 and TOOLTIP.lines[1] == "新建区域")
hover(UI.plusTab, false)
check("界面：新建区域加号移出提示隐藏", TOOLTIP.shown == false)
check("配置：无区域时左侧列表为空", #UI.areaRows == 0)
check("界面：技能池入口使用原生列表行选中图集",
  UI.homeTab.ftype == "Button" and UI.homeTab._rowBg.shown == true
  and UI.homeTab._rowBg.atlas == "Options_List_Active")
check("界面：技能池页不再显示页面标题，顶部说明已删、空白占位留在原位",
  UI.poolHeader == nil and not hasText(UI.rightContent, "技能池")
  and UI.poolDescription == nil
  and UI.poolHeaderSpace and UI.poolHeaderSpace.lastPoint
  and UI.poolHeaderSpace.lastPoint.relativeTo == UI.rightContent
  and UI.poolHeaderSpace.lastPoint.point == "TOPLEFT"
  and UI.poolHeaderSpace.lastPoint.x == 0 and UI.poolHeaderSpace.lastPoint.y == -2
  and UI.poolHeaderSpace.size[1] == 252 and UI.poolHeaderSpace.size[2] == 77)
check("配置：首页展示当前职业全部 20 个预置技能", #UI.poolCells == 20, #UI.poolCells)
local poolNames = {}
for _, cell in ipairs(UI.poolCells) do
  local skill = cell._dingTooltipSkill
  local name = skill and (skill.name or skill.id) or ""
  check("配置：技能池格子含图标、技能名称与悬停数据（" .. name .. "）",
    name ~= "" and #cell.textures > 0 and cell._caption ~= nil
    and cell._caption:GetText() == name and cell._caption.justifyH == "CENTER"
    and cell._caption.lastPoint and cell._caption.lastPoint.relativeTo == cell.textures[1]
    and cell._caption.lastPoint.relativePoint == "BOTTOM" and cell._caption.lastPoint.y == -1)
  poolNames[name] = true
end
check("配置：技能池含闷棍等职业全部预置技能",
  poolNames["闷棍"] == true and poolNames["鬼魅攻击"] == true
  and poolNames["绞喉"] == true and poolNames["割裂"] == true
  and poolNames["死亡印记"] == true)
check("配置：技能池只读，没有点选编辑", UI.poolCells[1]:GetScript("OnClick") == nil)
check("界面：技能池 5 列网格水平居中（左右各 15 留白），说明在内容顶部",
  UI.poolCells[1].size[2] == 58
  and UI.poolCells[1].lastPoint.relativeTo == UI.poolGrids[GROUP_GENERAL]
  and UI.poolCells[1].lastPoint.x == 0 and UI.poolCells[1].lastPoint.y == 0
  and UI.poolCells[5].lastPoint.x == 4 * 46
  and UI.poolGrids[GROUP_GENERAL].lastPoint.x == 15
  and UI.poolGrids[GROUP_GENERAL].lastPoint.x + UI.poolCells[5].lastPoint.x + 38 == 252 - 15
  and UI.poolCells[6].lastPoint.x == 0 and UI.poolCells[6].lastPoint.y == -58
  and UI.poolHeaderSpace.lastPoint and UI.poolHeaderSpace.lastPoint.y == -2
  and UI.rightContent.size[2] == 613)
check("界面：顶部空白占位下方保留原生渐变细分隔线（252 宽，距占位 5）",
  UI.poolDivider and UI.poolDivider.texture == "Interface\\Common\\UI-TooltipDivider-Transparent"
  and UI.poolDivider.size[1] == 252 and UI.poolDivider.size[2] == 13
  and UI.poolDivider.point and UI.poolDivider.point.point == "TOPLEFT"
  and UI.poolDivider.point.relativeTo == UI.poolHeaderSpace
  and UI.poolDivider.point.relativePoint == "BOTTOMLEFT"
  and UI.poolDivider.point.y == -5)
local THIN = UI.rightScrollBar
check("界面：右栏右缘新增 4 UI 细滚动条（12 UI 透明拖动区、无箭头），溢出时显示",
  THIN and THIN.parent == UI.rightScroll and THIN.ftype == "Slider"
  and THIN.orientation == "VERTICAL" and THIN.size[1] == 12 and THIN.size[2] == 430
  and THIN.lastPoint and THIN.lastPoint.point == "TOPRIGHT"
  and THIN.lastPoint.relativeTo == UI.rightScroll and THIN.lastPoint.x == 0 and THIN.lastPoint.y == 0
  and THIN._thumb and THIN.thumbTexture == THIN._thumb and THIN._thumb.size[1] == 4
  and THIN._track and THIN._track.size[1] == 4
  and THIN._thumb.colorTexture and THIN._track.colorTexture
  and THIN._track.colorTexture[4] < THIN._thumb.colorTexture[4]
  and THIN.mouseWheel == true and THIN.obeyStepOnDrag == true and THIN:IsShown())
local thinRange = UI.rightScroll:GetVerticalScrollRange()
local thinMin, thinMax = THIN:GetMinMaxValues()
check("界面：细滚动条按视口比例计算滑块高度，内容在顶部时滑块在顶端",
  thinRange == 183 and thinMin == 0 and thinMax == thinRange and THIN:GetValue() == 0
  and math.abs(THIN._thumb.size[2] - 430 * 430 / (thinRange + 430)) < 0.01)
local thinWheel = UI.rightScroll:GetScript("OnMouseWheel")
thinWheel(UI.rightScroll, -1)
check("界面：滚轮向下滚时细滚动条随内容向下",
  UI.rightScroll:GetVerticalScroll() == 48 and THIN:GetValue() == 48)
THIN:SetValue(thinRange)
check("界面：向下拖动细滚动条滑块时右栏同步向下滚到底",
  UI.rightScroll:GetVerticalScroll() == thinRange and THIN:GetValue() == thinRange)
UI.rightScroll:SetVerticalScroll(24)
check("界面：右栏滚动位置变化后滑块位置同步", THIN:GetValue() == 24)
thinWheel(UI.rightScroll, 1)
check("界面：滚轮向上滚时细滚动条随内容向上",
  UI.rightScroll:GetVerticalScroll() == 0 and THIN:GetValue() == 0)

--]==]

-- 1a. 首页按通用 / 奇袭 / 战斗 / 敏锐四组展示：归属数据、原生可折叠标题、组内归属顺序与空组槽位。
local EXPECTED_SKILL_GROUPS = {
  [GROUP_GENERAL] = { "slice_and_dice", "strike", "kidney_shot", "evasion", "sprint", "sap", "gouge", "blind", "cheap_shot", "poison" },
  [GROUP_ASSASSINATION] = { "cold_blood", "poison_needle" },
  [GROUP_COMBAT] = { "riposte", "blade_flurry", "adrenaline_rush" },
  [GROUP_SUBTLETY] = { "garrote", "rupture", "ghostly_strike", "premeditation", "death_mark" },
}
local ROGUE_RULES = NS.GetClassRules("ROGUE")
local ROGUE_GROUPS = {
  { id = GROUP_GENERAL, label = "通用" },
  { id = GROUP_ASSASSINATION, label = "奇袭" },
  { id = GROUP_COMBAT, label = "战斗" },
  { id = GROUP_SUBTLETY, label = "敏锐" },
}
check("规则：职业表只留技能与天赋，skillGroups/talentNodeIDs 已删除，技能 group 用天赋组 ID",
  ROGUE_RULES ~= nil and ROGUE_RULES.skills ~= nil and ROGUE_RULES.skillGroups == nil
  and ROGUE_RULES.talents ~= nil
  and NS.skillPool == nil and NS.skillGroupOrder == nil and NS.skillGroupLabel == nil
  and NS.typeOrder == nil and NS.modeOrder == nil
  and NS.Mode ~= nil and NS.AreaType ~= nil and NS.areaTypes ~= nil
  and NS.GetSkill("cold_blood").group == GROUP_ASSASSINATION
  and NS.GetSkill("riposte").group == GROUP_COMBAT
  and NS.GetSkill("garrote").group == GROUP_SUBTLETY
  and NS.GetSkill("strike").group == GROUP_GENERAL)
check("天赋：靴中剑数据归在 ROGUE.talents 下（树 1111、节点 105750、满级 5）",
  ROGUE_RULES.talents.boot_knife.treeID == 1111
  and ROGUE_RULES.talents.boot_knife.nodeID == 105750
  and ROGUE_RULES.talents.boot_knife.maxRank == 5)
check("分组：顺序与标签来自 API 天赋组信息（通用固定第一 + 奇袭、战斗、敏锐）",
  #UI.poolGroupOrder == 4
  and UI.poolGroupOrder[1] == GROUP_GENERAL and UI.poolHeaders[GROUP_GENERAL].headerText == "通用"
  and UI.poolGroupOrder[2] == GROUP_ASSASSINATION and UI.poolHeaders[GROUP_ASSASSINATION].headerText == "奇袭"
  and UI.poolGroupOrder[3] == GROUP_COMBAT and UI.poolHeaders[GROUP_COMBAT].headerText == "战斗"
  and UI.poolGroupOrder[4] == GROUP_SUBTLETY and UI.poolHeaders[GROUP_SUBTLETY].headerText == "敏锐")
local groupMismatch, groupedTotal = {}, 0
for groupId, expectedIds in pairs(EXPECTED_SKILL_GROUPS) do
  local actual = {}
  local actualCount = 0
  for _, skill in ipairs(NS.Areas.Skills()) do
    if skill.group == groupId then actual[skill.id] = true; actualCount = actualCount + 1; groupedTotal = groupedTotal + 1 end
  end
  for _, id in ipairs(expectedIds) do
    if not actual[id] then groupMismatch[#groupMismatch + 1] = groupId .. " 缺少 " .. id end
  end
  if actualCount ~= #expectedIds then
    groupMismatch[#groupMismatch + 1] = groupId .. " 数量 " .. tostring(actualCount) .. "/" .. #expectedIds
  end
end
check("分组：20 个技能的归属与确认一致、每个技能只归一组", #groupMismatch == 0 and groupedTotal == 20,
  table.concat(groupMismatch, ", "))
local function skillsOfGroup(groupId)
  local list = {}
  for _, skill in ipairs(NS.Areas.Skills()) do
    if skill.group == groupId then list[#list + 1] = skill end
  end
  table.sort(list, function(a, b)
    if a.order ~= b.order then return (a.order or math.huge) < (b.order or math.huge) end
    return tostring(a.id) < tostring(b.id)
  end)
  return list
end
local orderOk, orderMismatch = true, {}
for _, group in ipairs(ROGUE_GROUPS) do
  local expected = EXPECTED_SKILL_GROUPS[group.id]
  local actual = skillsOfGroup(group.id)
  for i, id in ipairs(expected or {}) do
    local skill = actual[i]
    if not skill or skill.id ~= id or skill.order ~= i then
      orderOk = false
      orderMismatch[#orderMismatch + 1] = group.id .. "[" .. i .. "]=" .. tostring(skill and skill.id) .. "/" .. id
    end
  end
  if #actual ~= #(expected or {}) then orderOk = false end
end
check("归属顺序：每组 skill.order 从 1 递增，按确认的归属清单排列（通用切割第一）",
  orderOk and #EXPECTED_SKILL_GROUPS.general == 10 and EXPECTED_SKILL_GROUPS.general[1] == "slice_and_dice",
  table.concat(orderMismatch, ", "))
local poolHeadersOk, poolLayoutOk, poolOrderOk = true, true, true
local orderedCells = {}
local nextTop = 0
for gi, group in ipairs(ROGUE_GROUPS) do
  local groupId = group.id
  local header, grid = UI.poolHeaders[groupId], UI.poolGrids[groupId]
  local skills = skillsOfGroup(groupId)
  local rows = math.ceil(#skills / 8)
  local gridTop = nextTop + 21 + 15
  if not header or not grid
      or header.template ~= "ListHeaderThreeSliceTemplate" or header.headerText ~= group.label
      or header.collapsed ~= false or header.Right.atlas ~= "Options_ListExpand_Right_Expanded"
      or header.titleColors[false] == nil or header.titleColors[true] == nil
      or header:GetScript("OnClick") == nil or not grid:IsShown()
      or header.size[1] ~= 368 or header.lastPoint.relativeTo ~= UI.rightContent
      or header.lastPoint.x ~= 7 or header.lastPoint.y ~= -nextTop then
    poolHeadersOk = false
  end
  if grid.lastPoint.relativeTo ~= UI.rightContent or grid.lastPoint.point ~= "TOPLEFT"
      or grid.lastPoint.x ~= 9 or grid.lastPoint.y ~= -gridTop then poolLayoutOk = false end
  local groupCells = {}
  for i, skill in ipairs(skills) do
    local cell = poolCell(skill.id)
    if not cell then
      poolLayoutOk = false
    else
      orderedCells[#orderedCells + 1] = cell
      groupCells[#groupCells + 1] = cell
    end
  end
  local cellH = groupCells[1] and groupCells[1].size[2] or 0
  local expectedHeight = rows == 0 and 42 or (rows * cellH + math.max(rows - 1, 0) * 8)
  if grid.size[1] ~= 364 or grid.size[2] ~= expectedHeight then poolLayoutOk = false end
  for i, cell in ipairs(groupCells) do
      local col, row = (i - 1) % 8, math.floor((i - 1) / 8)
      if cell.parent ~= grid or cell.lastPoint.relativeTo ~= grid or cell.lastPoint.point ~= "TOPLEFT"
          or cell.lastPoint.x ~= col * 46 or cell.lastPoint.y ~= -row * (cellH + 8) then poolLayoutOk = false end
  end
  nextTop = gridTop + grid.size[2] + 18
end
for i, cell in ipairs(UI.poolCells) do
  if cell ~= orderedCells[i] then poolOrderOk = false end
end
check("首页分组：四组标题都是同一套原生可折叠标题栏、默认展开、368 宽居中并逐组顺排",
  poolHeadersOk and #UI.poolCells == 20)
check("首页分组：每组网格 8 列（x=19）、行高随两行技能名变化；格子按 Rules 的 order 归属顺序排列",
  poolLayoutOk
  and #skillsOfGroup(GROUP_GENERAL) == 10 and #skillsOfGroup(GROUP_ASSASSINATION) == 2
  and #skillsOfGroup(GROUP_COMBAT) == 3 and #skillsOfGroup(GROUP_SUBTLETY) == 5
  and poolCell("slice_and_dice") ~= nil and next(UI.poolEmptySlots) == nil)
check("首页分组：20 个图标按 通用→奇袭→战斗→敏锐 的组顺序排列",
  poolOrderOk and #orderedCells == 20 and #UI.poolCells == 20)

-- 折叠：点击标题只收起该组图标，组间锚点和滚动内容高度随展开/收起变化；状态只记在本次会话。
click(UI.poolHeaders[GROUP_ASSASSINATION])
check("折叠：点击奇袭标题收起该组，箭头/网格/状态同步，不改变技能归属",
  C.poolCollapsed[GROUP_ASSASSINATION] == true and NS.GetCharacterDB().poolCollapsed == nil
  and UI.poolHeaders[GROUP_ASSASSINATION].collapsed == true
  and UI.poolHeaders[GROUP_ASSASSINATION].Right.atlas == "Options_ListExpand_Right"
  and UI.poolGrids[GROUP_ASSASSINATION]:IsShown() == false
  and #UI.poolCells == 18 and poolCell("cold_blood") == nil and poolCell("poison_needle") == nil
  and NS.GetSkill("cold_blood").group == GROUP_ASSASSINATION)
check("折叠：收起后下一个标题紧接前一个标题下方，滚动内容高度随之上移",
  UI.poolHeaders[GROUP_COMBAT].lastPoint.relativeTo == UI.rightContent
  and UI.poolHeaders[GROUP_COMBAT].lastPoint.x == 7
  and UI.poolHeaders[GROUP_COMBAT].lastPoint.y == -(182 + 21 + 16)
  and UI.poolHeaders[GROUP_SUBTLETY].lastPoint.relativeTo == UI.rightContent
  and UI.poolHeaders[GROUP_SUBTLETY].lastPoint.y == -(219 + 21 + 15 + 78 + 18)
  and UI.rightContent.size[2] == 508 and UI.rightScrollBar:IsShown() == true)
C.Refresh()
check("折叠：本次会话内刷新后奇袭仍保持收起，标题仍是原生折叠箭头",
  C.poolCollapsed[GROUP_ASSASSINATION] == true and UI.poolHeaders[GROUP_ASSASSINATION].collapsed == true
  and UI.poolHeaders[GROUP_ASSASSINATION].Right.atlas == "Options_ListExpand_Right"
  and UI.poolGrids[GROUP_ASSASSINATION]:IsShown() == false and #UI.poolCells == 18)
click(UI.poolHeaders[GROUP_ASSASSINATION])
check("折叠：再次点击展开奇袭，恢复 20 个图标与原布局",
  C.poolCollapsed[GROUP_ASSASSINATION] == nil and UI.poolHeaders[GROUP_ASSASSINATION].collapsed == false
  and UI.poolHeaders[GROUP_ASSASSINATION].Right.atlas == "Options_ListExpand_Right_Expanded"
  and UI.poolGrids[GROUP_ASSASSINATION]:IsShown() == true and #UI.poolCells == 20
  and UI.poolHeaders[GROUP_ASSASSINATION].lastPoint.y == -182
  and UI.rightContent.size[2] == 558)
click(UI.poolHeaders[GROUP_GENERAL])
check("折叠：收起第一组通用后，奇袭标题紧接通用标题下方（16 间距）且通用图标隐藏",
  C.poolCollapsed[GROUP_GENERAL] == true and UI.poolHeaders[GROUP_GENERAL].collapsed == true
  and UI.poolGrids[GROUP_GENERAL]:IsShown() == false and #UI.poolCells == 10
  and UI.poolHeaders[GROUP_ASSASSINATION].lastPoint.relativeTo == UI.rightContent
  and UI.poolHeaders[GROUP_ASSASSINATION].lastPoint.x == 7
  and UI.poolHeaders[GROUP_ASSASSINATION].lastPoint.y == -37
  and UI.rightContent.size[2] == 508 and UI.rightScrollBar:IsShown() == true)
click(UI.poolHeaders[GROUP_GENERAL])
check("折叠：再次点击展开通用，四组全部展开且布局恢复",
  C.poolCollapsed[GROUP_GENERAL] == nil and UI.poolHeaders[GROUP_GENERAL].collapsed == false
  and UI.poolGrids[GROUP_GENERAL]:IsShown() == true and #UI.poolCells == 20
  and UI.poolHeaders[GROUP_GENERAL].lastPoint.y == 0 and UI.rightContent.size[2] == 558
  and UI.rightScrollBar:IsShown() == true)

-- 空组：临时把战斗组技能全部拿走，验证没有技能时仍显示战斗标题栏、展开为空槽位。
local combatSkillIds = { "riposte", "blade_flurry", "adrenaline_rush" }
for _, id in ipairs(combatSkillIds) do NS.GetSkill(id).group = GROUP_ASSASSINATION end
C.Refresh()
local emptyCombat = UI.poolEmptySlots[GROUP_COMBAT]
check("空组：战斗组没有技能时仍显示标题栏，展开时放一枚原生 cdm-empty 空槽位",
  UI.poolHeaders[GROUP_COMBAT].headerText == "战斗" and UI.poolHeaders[GROUP_COMBAT].collapsed == false
  and UI.poolGrids[GROUP_COMBAT]:IsShown() == true and UI.poolGrids[GROUP_COMBAT].size[2] == 42
  and emptyCombat ~= nil and emptyCombat._empty == true and emptyCombat.parent == UI.poolGrids[GROUP_COMBAT]
  and emptyCombat._icon.atlas == "cdm-empty"
  and emptyCombat._highlight.texture == "Interface\\Buttons\\ButtonHilight-Square"
  and emptyCombat.size[1] == 42 and emptyCombat.size[2] == 42
  and emptyCombat.lastPoint.point == "TOPLEFT" and emptyCombat.lastPoint.x == 0 and emptyCombat.lastPoint.y == 0
  and emptyCombat.mouseEnabled == true
  and type(emptyCombat.scripts.OnEnter) == "function" and type(emptyCombat.scripts.OnLeave) == "function"
  and emptyCombat.scripts.OnClick == nil and emptyCombat.scripts.OnMouseUp == nil
  and emptyCombat.scripts.OnDragStart == nil
  and #UI.poolCells == 20 and poolCell("riposte") ~= nil and countKeys(UI.poolEmptySlots) == 1)
click(UI.poolHeaders[GROUP_COMBAT])
check("空组：空组也可收起，收起时箭头切换、网格与空槽位隐藏",
  C.poolCollapsed[GROUP_COMBAT] == true and UI.poolHeaders[GROUP_COMBAT].collapsed == true
  and UI.poolHeaders[GROUP_COMBAT].Right.atlas == "Options_ListExpand_Right"
  and UI.poolGrids[GROUP_COMBAT]:IsShown() == false and UI.poolEmptySlots[GROUP_COMBAT] == nil)
click(UI.poolHeaders[GROUP_COMBAT])
check("空组：再次展开恢复空槽位",
  C.poolCollapsed[GROUP_COMBAT] == nil and UI.poolHeaders[GROUP_COMBAT].collapsed == false
  and UI.poolGrids[GROUP_COMBAT]:IsShown() == true and UI.poolEmptySlots[GROUP_COMBAT] ~= nil
  and UI.poolEmptySlots[GROUP_COMBAT]._empty == true and UI.poolEmptySlots[GROUP_COMBAT]._icon.atlas == "cdm-empty")
for _, id in ipairs(combatSkillIds) do NS.GetSkill(id).group = GROUP_COMBAT end
C.Refresh()
check("空组：战斗组技能全部恢复后重新显示图标、空槽位消失",
  poolCell("riposte") ~= nil and poolCell("blade_flurry") ~= nil and poolCell("adrenaline_rush") ~= nil
  and UI.poolEmptySlots[GROUP_COMBAT] == nil and #UI.poolCells == 20
  and UI.poolHeaders[GROUP_GENERAL].lastPoint.y == 0 and UI.rightContent.size[2] == 558)

local ghostCell = poolCell("ghostly_strike")
local sapCell = poolCell("sap")
check("界面：技能格使用原生图标高亮，不再套自绘卡片底",
  ghostCell._highlight and ghostCell._highlight.texture == "Interface\\Buttons\\ButtonHilight-Square"
  and ghostCell._highlight.blendMode == "ADD" and ghostCell._highlight.shown == false)
hover(ghostCell, true)
local ghostTip = table.concat(TOOLTIP.lines, "\n")
local expectedGhostTip = expectedPoolLines("ghostly_strike")
check("配置：技能池 Tooltip 逐 mode 显示完整条件句（CDM 句局部黄字）",
  TOOLTIP.shown and textLinesEqual(TOOLTIP.lines, expectedGhostTip)
  and TOOLTIP.lineObjects[2].fontObject == nil and TOOLTIP.lineObjects[3].fontObject == nil
  and TOOLTIP.lineObjects[4].fontObject == nil and TOOLTIP.lineObjects[5].fontObject == nil
  and TOOLTIP.colors and TOOLTIP.colors[1][1] == 1 and TOOLTIP.colors[1][2] == 0.82
  and TOOLTIP.colors[2][1] > 0.9 and TOOLTIP.colors[2][2] > 0.9 and TOOLTIP.colors[2][3] > 0.9
  and TOOLTIP.colors[3][1] > 0.9 and TOOLTIP.colors[3][2] > 0.9 and TOOLTIP.colors[3][3] > 0.9
  and TOOLTIP.colors[4][1] == 1 and TOOLTIP.colors[4][2] == 1 and TOOLTIP.colors[4][3] == 1
  and TOOLTIP.colors[5][1] == 1 and TOOLTIP.colors[5][2] == 1 and TOOLTIP.colors[5][3] == 1
  and ghostTip:find(EXPECTED_GOLD .. "需要在暴雪CDM配置绞喉监控才生效" .. EXPECTED_RESET, 1, true)
  and not ghostTip:find("额外判断", 1, true)
  and not ghostTip:find("就绪 | 冷却", 1, true)
  and not ghostTip:find("显示你配置的技能状态", 1, true)
  and not ghostTip:find("技能可用时显示", 1, true)
  and not ghostTip:find("职业支持", 1, true)
  and not ghostTip:find("伤害", 1, true) and not ghostTip:find("冷却时间", 1, true),
  textLinesDiff(TOOLTIP.lines, expectedGhostTip))
check("界面：悬停时显示原生图标高亮", ghostCell._highlight.shown == true)
hover(ghostCell, false)
check("配置：移出技能后提示隐藏", TOOLTIP.shown == false)
check("界面：移出后原生高亮消失", ghostCell._highlight.shown == false)
local poolTipChecked = 0
for _, skill in ipairs(NS.Areas.Skills()) do
  local cell = poolCell(skill.id)
  hover(cell, true)
  local expected = expectedPoolLines(skill.id)
  check("配置：技能池完整文案：" .. expected[1],
    textLinesEqual(TOOLTIP.lines, expected), textLinesDiff(TOOLTIP.lines, expected))
  hover(cell, false)
  poolTipChecked = poolTipChecked + 1
end
check("配置：技能池完整文案覆盖 20 个技能", poolTipChecked == 20, tostring(poolTipChecked))
local missingModeCopy = {}
for _, skill in ipairs(NS.Areas.Skills()) do
  for _, support in ipairs(NS.Areas.SkillSupport(skill)) do
    for _, mode in ipairs(support.modes) do
      local data = skill.modes and skill.modes[mode]
      if type(data) ~= "table" or type(data.description) ~= "string" or data.description == "" then
        missingModeCopy[#missingModeCopy + 1] = skill.id .. "/" .. mode
      end
    end
  end
end
check("加载：每个受支持 mode 都配置了非空完整文案", #missingModeCopy == 0,
  table.concat(missingModeCopy, ", "))
local sapSkill = NS.GetSkill("sap")
local sapOriginalDescription = sapSkill.modes.selfbuff.description
sapSkill.modes.selfbuff.description = "敌人身上有你的闷棍光环时显示。"
hover(sapCell, true)
check("配置：技能池 Tooltip 随 mode 的 description 更新",
  textLinesEqual(TOOLTIP.lines, {
    "闷棍", "支持区域：追踪", "支持监控：",
    "    追踪：敌人身上有你的闷棍光环时显示。",
  }), textLinesDiff(TOOLTIP.lines, {
    "闷棍", "支持区域：追踪", "支持监控：",
    "    追踪：敌人身上有你的闷棍光环时显示。",
  }))
hover(sapCell, false)
sapSkill.modes.selfbuff.description = sapOriginalDescription

local poolDynamic = {}
for _, item in ipairs(UI.rightContent._dynamic or {}) do
  if type(item.GetText) == "function" then poolDynamic[#poolDynamic + 1] = item:GetText() end
end
local poolCopy = table.concat(poolDynamic, "\n")
check("界面：技能池页顶部说明和底部说明文字已删，页面不再显示「技能池」标题",
  UI.poolHeaderSpace == nil and not poolCopy:find("技能池", 1, true)
  and not poolCopy:find("当前职业", 1, true)
  and not poolCopy:find("监控方式与适用区域", 1, true)
  and not poolCopy:find("添加技能", 1, true)
  and UI.noteText == nil and UI.noteHintText == nil)

SlashCmdList["DING"]("")
check("配置：已打开时再次 /ding 不重建窗口", C.frame:IsShown() and #UI.poolCells == 20)

-- 1b. 设置页和快捷键。
check("设置页：加载时只注册一个 Ding 插件分类",
  C._settingsRegistered == true and #SETTINGS_CATEGORIES == 1
  and C.settingsCategory.name == "Ding" and C.settingsCategory.frame == C.settingsPage)
check("设置页：进入 AddOns 列表", #SETTINGS_ADDON_CATEGORIES == 1
  and SETTINGS_ADDON_CATEGORIES[1] == C.settingsCategory and C.settingsCategory.categorySet == 2)
C.InitConfigSettings()
check("设置页：重复初始化不注册第二份 Ding",
  #SETTINGS_CATEGORIES == 1 and #SETTINGS_ADDON_CATEGORIES == 1)
local settingsIntro = "Ding 是一款战斗提醒插件：它会根据战斗状态、目标、资源和技能状态，在屏幕指定位置提示你此刻需要关注的技能。\n"
  .. "Ding 的界面沿用暴雪原生风格，交互参考暴雪 CDM，简单易用。"
local settingsArea = "打开配置窗口，点击右侧标签末尾的「＋」新建区域。保存后，画面上会生成一块用于存放提醒图标的区域。\n\n"
  .. "右侧的竖排标签是区域标签。选中区域标签后，把「不显示」列表中需要监控的图标拖到「显示」列表；满足条件的提醒图标就会在该区域显示。\n"
  .. "技能图标支持右键菜单，可快速放入「显示」或「不显示」，也可以配置音效。\n\n"
  .. "区域标签支持拖动排序，也支持右键菜单，可快速删除或重命名。\n\n"
  .. "每个角色最多可保存 10 套方案。在配置窗口左下角的方案菜单中，可以新建、复制、切换、重命名、删除、导入和导出方案。\n\n"
  .. "区域分为技能区域、追踪区域和目标区域。受暴雪原生接口限制，不同监控类型不能放在同一个区域内，请根据要监控的内容选择区域类型；类型创建后不能更改。"
check("设置页：简介沿用 README 文案，两句之间只换行不空行",
  C.settingsIntro:GetText() == settingsIntro
  and not C.settingsIntro:GetText():find("盗贼", 1, true)
  and not C.settingsIntro:GetText():find("施法资源", 1, true))
check("设置页：使用说明标题与按截图位置分段空行的说明",
  C.settingsUsageTitle:GetText() == "使用说明"
  and C.settingsUsageText:GetText() == settingsArea
  and C.settingsUsageText:GetText():find("左侧新增区域", 1, true) == nil
  and C.settingsTypeTitle == nil and C.settingsTypeText == nil
  and C.settingsModeTitle == nil and C.settingsModeText == nil)
check("设置页：区域与技能、位置与图标标题已删除，按钮说明改为同行并保留快捷键提示",
  C.settingsSkillTitle == nil and C.settingsEditTitle == nil
  and C.settingsUsageTitle.lastPoint.y == -20
  and C.settingsOpenHint:GetText() == "在配置界面中管理区域，也可以直接在聊天框输入 /ding 打开配置窗口。"
  and C.settingsOpenButton:GetText() == "配置界面"
  and C.settingsEditHint:GetText() == "在编辑模式中配置区域的位置和显隐、图标的对齐方式、尺寸、间距。"
  and C.settingsEditButton:GetText() == "编辑模式"
  and C.settingsHint:GetText() == "快捷键：在「设置选项 → 快捷键设置 → 插件 → Ding」里为「显示/隐藏配置窗口」绑定按键。"
  and C.settingsPage:GetHeight() == 600)
check("设置页：配置界面按钮在左、说明在右，按钮 160×28、说明 388 宽并垂直居中",
  C.settingsOpenButton:GetWidth() == 160 and C.settingsOpenButton:GetHeight() == 28
  and C.settingsOpenButton.lastPoint.point == "TOPLEFT"
  and C.settingsOpenButton.lastPoint.relativeTo == C.settingsUsageText
  and C.settingsOpenButton.lastPoint.relativePoint == "BOTTOMLEFT"
  and C.settingsOpenButton.lastPoint.y == -20
  and C.settingsOpenHint.lastPoint.point == "LEFT"
  and C.settingsOpenHint.lastPoint.relativeTo == C.settingsOpenButton
  and C.settingsOpenHint.lastPoint.relativePoint == "RIGHT"
  and C.settingsOpenHint.lastPoint.x == 12 and C.settingsOpenHint.lastPoint.y == 0
  and C.settingsOpenHint.width == 388 and C.settingsOpenHint.wordWrap == true
  and C.settingsOpenHint.justifyH == "LEFT")
check("设置页：编辑模式按钮与说明同排，两按钮等宽且左右列对齐",
  C.settingsEditButton:GetWidth() == 160 and C.settingsEditButton:GetHeight() == 28
  and C.settingsEditButton.lastPoint.point == "TOPLEFT"
  and C.settingsEditButton.lastPoint.relativeTo == C.settingsOpenButton
  and C.settingsEditButton.lastPoint.relativePoint == "BOTTOMLEFT"
  and C.settingsEditButton.lastPoint.y == -16
  and C.settingsEditHint.lastPoint.point == "LEFT"
  and C.settingsEditHint.lastPoint.relativeTo == C.settingsEditButton
  and C.settingsEditHint.lastPoint.relativePoint == "RIGHT"
  and C.settingsEditHint.lastPoint.x == 12 and C.settingsEditHint.lastPoint.y == 0
  and C.settingsEditHint.width == 388 and C.settingsEditHint.wordWrap == true
  and C.settingsEditHint.justifyH == "LEFT")

SettingsPanel.shown = true
HIDE_UI_PANEL_CALLS = {}
C.Close()
click(C.settingsOpenButton)
check("设置页：打开配置按钮先收起设置窗口再打开配置窗口",
  #HIDE_UI_PANEL_CALLS == 1 and SettingsPanel.shown == false
  and C.frame:IsShown() and C.view == "pool")
C.Close()
SettingsPanel.shown = true
SHOW_UI_PANEL_CALLS = {}
click(C.settingsEditButton)
check("设置页：进入编辑模式按钮收起设置窗口并走原生入口",
  SettingsPanel.shown == false and #SHOW_UI_PANEL_CALLS == 1
  and SHOW_UI_PANEL_CALLS[1] == EditModeManagerFrame and not C.frame:IsShown())
SettingsPanel.shown = true
check("快捷键：声明原生绑定显示名和 DING 分类",
  BINDING_HEADER_DING == "Ding" and BINDING_NAME_DING_OPEN_CONFIG == "显示/隐藏配置窗口"
  and type(Ding_OpenConfigFromBinding) == "function")
C.Close()
Ding_OpenConfigFromBinding()
check("快捷键：隐藏时绑定打开配置窗口", C.frame:IsShown() and C.view == "pool")
Ding_OpenConfigFromBinding()
check("快捷键：显示时再次绑定关闭配置窗口", not C.frame:IsShown())
Ding_OpenConfigFromBinding()
check("快捷键：关闭后可再次显示", C.frame:IsShown())

-- 2. 新建区域（空名、切类型保留名称、成功、重名、取消）。
click(UI.plusTab)
check("配置：新建区域打开窗口内对话框", C.dialog and C.dialog.kind == "create" and UI.modal:IsShown())
check("界面：弹层是普通内容面板 + 子级 DialogBorderTemplate 边框（不再让边框模板 SetAllPoints 撑满主窗），标题在内容区居中",
  UI.modalPanel.template ~= "DialogBorderTemplate"
  and UI.modalBorder and UI.modalBorder.template == "DialogBorderTemplate"
  and UI.modalBorder.parent == UI.modalPanel
  and UI.modalTitle and UI.modalTitle:GetText() == "新建区域"
  and UI.modalTitle.lastPoint and UI.modalTitle.lastPoint.point == "TOP"
  and UI.modalTitle.lastPoint.relativeTo == UI.modalPanel
  and UI.modalTitle.lastPoint.relativePoint == "TOP"
  and UI.modalTitle.lastPoint.x == 0 and UI.modalTitle.lastPoint.y == -20
  and UI.modalTitle.justifyH == "CENTER")
check("界面：弹窗内容面板铺一层 alpha=1 的深色底纹，按 DialogBorderTemplate.Bg 的内侧锚点四边各缩 7px",
  UI.modalBackground and UI.modalBackground == UI.modalPanel.textures[1]
  and UI.modalBackground.allPoints ~= true
  and UI.modalBackground.layer == "BACKGROUND"
  and UI.modalBackground.colorTexture and UI.modalBackground.colorTexture[4] == 1
  and UI.modalBackground.points and #UI.modalBackground.points == 2
  and UI.modalBackground.points[1].point == "TOPLEFT"
  and UI.modalBackground.points[1].relativeTo == UI.modalPanel
  and UI.modalBackground.points[1].relativePoint == "TOPLEFT"
  and UI.modalBackground.points[1].x == 7 and UI.modalBackground.points[1].y == -7
  and UI.modalBackground.points[2].point == "BOTTOMRIGHT"
  and UI.modalBackground.points[2].relativeTo == UI.modalPanel
  and UI.modalBackground.points[2].relativePoint == "BOTTOMRIGHT"
  and UI.modalBackground.points[2].x == -7 and UI.modalBackground.points[2].y == 7)
check("界面：新建区域弹窗缩小到 360×270（原 440×306）",
  UI.modalPanel.size[1] == 360 and UI.modalPanel.size[2] == 270)
check("界面：新建区域底部按钮 130×22 居中、左保存右取消",
  UI.modalConfirm:GetText() == "保存" and UI.modalCancel:GetText() == "取消"
  and UI.modalConfirm.size[1] == 130 and UI.modalConfirm.size[2] == 22
  and UI.modalCancel.size[1] == 130 and UI.modalCancel.size[2] == 22
  and UI.modalConfirm.lastPoint.point == "BOTTOMRIGHT"
  and UI.modalConfirm.lastPoint.relativeTo == UI.modalPanel
  and UI.modalConfirm.lastPoint.relativePoint == "BOTTOM"
  and UI.modalConfirm.lastPoint.x == -5 and UI.modalConfirm.lastPoint.y == 18
  and UI.modalCancel.lastPoint.point == "BOTTOMLEFT"
  and UI.modalCancel.lastPoint.relativeTo == UI.modalPanel
  and UI.modalCancel.lastPoint.relativePoint == "BOTTOM"
  and UI.modalCancel.lastPoint.x == 5 and UI.modalCancel.lastPoint.y == 18)
check("界面：新建区域类型按 CDM 的 LayoutDropdown 写法：SetupMenu + CreateRadio，菜单锚在按钮上方",
  UI.areaTypeDropdown and UI.areaTypeDropdown.ftype == "DropdownButton"
  and UI.areaTypeDropdown.template == "WowStyle1DropdownTemplate"
  and UI.areaTypeDropdown.size[1] == 320 and UI.areaTypeDropdown.size[2] == 30
  and type(UI.areaTypeDropdown._menuGenerator) == "function"
  and UI.areaTypeDropdown.menuAnchor
  and UI.areaTypeDropdown.menuAnchor.point == "BOTTOMLEFT"
  and UI.areaTypeDropdown.menuAnchor.relativeTo == UI.areaTypeDropdown
  and UI.areaTypeDropdown.menuAnchor.relativePoint == "TOPLEFT")
local typeOptions = areaTypeDropdownOptions()
check("界面：区域类型下拉的 radio 菜单有技能/追踪/目标三项，默认选中技能区域",
  #typeOptions == 3 and typeOptions[1].text == "技能区域"
  and typeOptions[2].text == "追踪区域" and typeOptions[3].text == "目标区域"
  and typeOptions[1].isSelected(typeOptions[1].value) == true
  and typeOptions[2].isSelected(typeOptions[2].value) == false
  and typeOptions[3].isSelected(typeOptions[3].value) == false)
click(UI.modalConfirm)
check("配置：空名称提交后仍留在对话框并显示错误",
  C.dialog and C.dialog.kind == "create" and hasText(UI.modalPanel, "区域名称不能为空"))
UI.modalNameBox:SetText("追踪")
chooseAreaType("track")
check("配置：下拉切换类型时保留已填名称，并更新下拉显示文字",
  UI.modalNameBox:GetText() == "追踪" and C.dialog.areaType == "track"
  and UI.areaTypeDropdown:GetText() == "追踪区域")
click(UI.modalConfirm)
local trackArea = NS.Areas.Find("area_1")
check("配置：创建追踪区域并自动选中它",
  trackArea and trackArea.type == "track" and trackArea.name == "追踪"
  and C.view == "area" and C.selectedAreaId == "area_1")
check("引导：创建第一个区域后 HelpTip 自动隐藏", HELPTIPS.active[C.frame] == nil)
check("界面：成功创建关闭弹窗后也清空弹窗临时控件引用",
  C.dialog == nil and not UI.modal:IsShown()
  and UI.modalTitle == nil and UI.modalNameBox == nil and UI.modalConfirm == nil
  and UI.modalCancel == nil and UI.areaTypeDropdown == nil)
check("界面：区域页不再显示名称/类型页面标题，「显示」分区直接位于内容顶部",
  UI.areaTitle ~= nil and UI.areaTitle:GetText() == "追踪" and UI.areaTitle.parent == UI.fixedHead
  and not hasText(UI.rightContent, "追踪（追踪区域）")
  and UI.displayHeader.lastPoint.relativeTo == UI.rightContent
  and UI.displayHeader.lastPoint.point == "TOPLEFT"
  and UI.displayHeader.lastPoint.x == 7 and UI.displayHeader.lastPoint.y == 0)
check("配置：新区域显示区为空、不显示区列出该类型全部可用方式",
  #UI.shownTiles == 0 and #UI.hiddenTiles == #NS.Areas.EligibleOptions("track")
  and #NS.Areas.Find("area_1").skills == 0)
local proxy1 = E.GetProxy("area_1")
check("配置：新建区域立即注册编辑模式代理",
  proxy1 and LIB.frameSelections[proxy1] and #(LIB.frameSettings[proxy1] or {}) == 4
  and LIB.frameDefaults[proxy1].label == "Ding: 追踪")
check("界面：右侧区域标签用区域名首字「追」，tooltipText 为完整区域名",
  areaRow("area_1")._glyph and areaRow("area_1")._glyph:GetText() == "追"
  and areaRow("area_1").tooltipText == "追踪")

click(UI.plusTab)
UI.modalNameBox:SetText("追踪")
click(UI.modalConfirm)
check("配置：重名创建被拒绝并显示原因",
  #NS.Areas.List() == 1 and C.dialog and hasText(UI.modalPanel, "已经有同名区域"))
click(UI.modalCancel)
check("配置：取消创建不留下对话框", C.dialog == nil and not UI.modal:IsShown())
check("界面：取消关闭弹窗后也清空弹窗临时控件引用",
  UI.modalTitle == nil and UI.modalNameBox == nil and UI.modalConfirm == nil
  and UI.modalCancel == nil and UI.areaTypeDropdown == nil)

click(UI.plusTab)
UI.modalNameBox:SetText("爆发")
chooseAreaType("skill")
click(UI.modalConfirm)
local skillArea = NS.Areas.Find("area_2")
check("配置：创建技能区域成功，id 递增", skillArea and skillArea.type == "skill"
  and skillArea.name == "爆发" and #NS.Areas.List() == 2)
local sortHint = HELPTIPS.active[C.frame] and HELPTIPS.active[C.frame].info
check("引导：新建技能区域后，显示标题上弹出排序 HelpTip（懂了、箭头指向显示标题）",
  sortHint ~= nil
  and sortHint.text == "左右拖动图标可调整顺序：最左侧优先级最高，越往右优先级越低；超出显示数量上限时，只显示靠前的图标"
  and sortHint.buttonStyle == HelpTip.ButtonStyle.GotIt
  and sortHint.targetPoint == HelpTip.Point.BottomEdgeCenter
  and sortHint.alignment == HelpTip.Alignment.Center
  and sortHint.autoHideWhenTargetHides == true
  and HELPTIPS.lastParent == C.frame
  and HELPTIPS.lastRelative == UI.displayHeader)
click(UI.plusTab)
UI.modalNameBox:SetText("目标区")
chooseAreaType("target")
click(UI.modalConfirm)
local targetArea = NS.Areas.Find("area_3")
check("配置：创建目标区域成功", targetArea and targetArea.type == "target" and #NS.Areas.List() == 3)
check("引导：新建追踪/目标区域不弹排序 HelpTip，切换时原提示消失",
  HELPTIPS.active[C.frame] == nil)

-- 3. 区域页：固定头、区域标签、两段图标池、8 列、tooltip、拖放添加/排序/移除/取消。
click(areaRow("area_2"))
check("配置：点击右侧区域标签切到技能区域页", C.view == "area" and C.selectedAreaId == "area_2")
check("引导：再次打开已有技能区域不重复弹排序 HelpTip", HELPTIPS.active[C.frame] == nil)
check("标签：选中区域标签 checked，其余未选中；区域名首字为「爆」",
  areaRow("area_2").checked == true and UI.homeTab.checked == false
  and areaRow("area_1").checked == false and areaRow("area_3").checked == false
  and areaRow("area_2")._glyph:GetText() == "爆"
  and areaRow("area_1")._glyph:GetText() == "追" and areaRow("area_3")._glyph:GetText() == "目"
  and #UI.tabs == 5 and UI.plusTab.lastPoint.relativeTo == areaRow("area_3"))
check("界面：显示区为空时放一个 CDM 同款空槽位（cdm-empty，42×42），不再显示说明文字",
  #UI.shownTiles == 0 and UI.displayEmptySlot ~= nil and UI.displayEmptySlot._empty == true
  and UI.displayEmptySlot._icon.atlas == "cdm-empty"
  and UI.displayEmptySlot.size[1] == 42 and UI.displayEmptySlot.size[2] == 42
  and UI.displayEmptySlot.lastPoint and UI.displayEmptySlot.lastPoint.point == "TOPLEFT"
  and UI.displayEmptySlot.lastPoint.y == 0
  and UI.displayEmptySlot.mouseEnabled == true
  and type(UI.displayEmptySlot.scripts.OnEnter) == "function"
  and type(UI.displayEmptySlot.scripts.OnLeave) == "function"
  and UI.displayEmptySlot.scripts.OnClick == nil and UI.displayEmptySlot.scripts.OnMouseUp == nil
  and UI.displayEmptySlot.scripts.OnDragStart == nil)
local emptySlot = UI.displayEmptySlot
hover(emptySlot, true)
check("界面：空槽位鼠标经过显示原生高亮描边",
  emptySlot._highlight ~= nil and emptySlot._highlight.shown == true
  and emptySlot._highlight.texture == "Interface\\Buttons\\ButtonHilight-Square"
  and emptySlot._highlight.blendMode == "ADD"
  and emptySlot._highlight.layer == "HIGHLIGHT"
  and emptySlot._highlight.allPoints == true and emptySlot._highlight.alpha == nil)
hover(emptySlot, false)
check("界面：空槽位鼠标移出后高亮消失", emptySlot._highlight.shown == false)
check("界面：不显示区有可用技能时没有空槽位", #UI.hiddenTiles > 0 and UI.hiddenEmptySlot == nil)
check("说明：区域页底部不再有类型说明或拖动提示文字",
  UI.areaDescription == nil and UI.noteText == nil and UI.noteHintText == nil
  and not hasText(UI.rightContent, "显示区从左到右就是优先级"))
local areaTopCopy = {}
for _, item in ipairs(UI.rightContent._dynamic or {}) do
  if type(item.GetText) == "function" then areaTopCopy[#areaTopCopy + 1] = item:GetText() end
end
areaTopCopy = table.concat(areaTopCopy, "\n")
check("说明：区域页滚动内容不再包含页面标题或常驻说明",
  not areaTopCopy:find("爆发（技能区域）", 1, true)
  and not areaTopCopy:find("显示区从左到右就是优先级", 1, true))
check("界面：区域页区域名固定在 fixedHead，显示/不显示为 368 宽居中标题；显示区直接在内容顶部",
  UI.areaTitle ~= nil and UI.areaTitle.parent == UI.fixedHead
  and UI.displayHeader.template == "ListHeaderThreeSliceTemplate"
  and UI.hiddenHeader.template == "ListHeaderThreeSliceTemplate"
  and UI.displayHeader.ftype == "Button" and UI.hiddenHeader.ftype == "Button"
  and UI.displayHeader.size[1] == 368 and UI.hiddenHeader.size[1] == 368
  and UI.displayHeader.lastPoint.relativeTo == UI.rightContent
  and UI.displayHeader.lastPoint.x == 7 and UI.displayHeader.lastPoint.y == 0
  and UI.hiddenHeader.lastPoint.relativeTo == UI.rightContent
  and UI.hiddenHeader.lastPoint.x == 7 and UI.hiddenHeader.lastPoint.y == -96)
check("界面：技能区域标题显示 13 号白色「技能区域」标签：距标题 2px、下移 2px，标题仍居中",
  UI.areaTypeLabel ~= nil and UI.areaTypeLabel.parent == UI.fixedHead
  and UI.areaTypeLabel:GetText() == "技能区域"
  and UI.areaTypeLabel.font == "Fonts\\ARKai_T.ttf" and UI.areaTypeLabel.fontSize == 13
  and UI.areaTypeLabel.color and UI.areaTypeLabel.color[1] == 1
  and UI.areaTypeLabel.color[2] == 1 and UI.areaTypeLabel.color[3] == 1
  and UI.areaTypeLabel.lastPoint and UI.areaTypeLabel.lastPoint.point == "LEFT"
  and UI.areaTypeLabel.lastPoint.relativeTo == UI.areaTitle
  and UI.areaTypeLabel.lastPoint.relativePoint == "RIGHT"
  and UI.areaTypeLabel.lastPoint.x == 2 and UI.areaTypeLabel.lastPoint.y == -2
  and UI.areaTitle.lastPoint and UI.areaTitle.lastPoint.point == "CENTER"
  and UI.areaTitle.lastPoint.relativeTo == UI.fixedHead
  and UI.areaTitle.lastPoint.x == 0 and UI.areaTitle.lastPoint.y == -20.5)
local gearButton, deleteButton = UI.renameButton, UI.deleteButton
check("界面：区域页两枚操作图标固定在 fixedHead：24×24 完整 Pencil-Icon + 20×20 红色禁止",
  gearButton and deleteButton and gearButton.parent == UI.fixedHead and deleteButton.parent == UI.fixedHead
  and gearButton.size[1] == 24 and gearButton.size[2] == 24
  and gearButton.textures[1].atlas == "Pencil-Icon"
  and gearButton.lastPoint and gearButton.lastPoint.point == "CENTER"
  and gearButton.lastPoint.relativeTo == UI.fixedHead and gearButton.lastPoint.relativePoint == "TOPRIGHT"
  and gearButton.lastPoint.x == -14 and gearButton.lastPoint.y == -20.5
  and deleteButton.size[1] == 20 and deleteButton.size[2] == 20
  and deleteButton.textures[1].texture == "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
  and deleteButton.lastPoint and deleteButton.lastPoint.point == "RIGHT"
  and deleteButton.lastPoint.relativeTo == gearButton
  and deleteButton.lastPoint.relativePoint == "LEFT"
  and deleteButton.lastPoint.x == -4 and deleteButton.lastPoint.y == 0)
hover(gearButton, true)
check("界面：重命名图标悬停显示单行「重命名区域」提示",
  TOOLTIP.shown and #TOOLTIP.lines == 1 and TOOLTIP.lines[1] == "重命名区域")
hover(gearButton, false)
check("界面：重命名图标移出后 Tooltip 隐藏", TOOLTIP.shown == false)
hover(deleteButton, true)
check("界面：红色删除图标悬停显示单行「删除区域」提示",
  TOOLTIP.shown and #TOOLTIP.lines == 1 and TOOLTIP.lines[1] == "删除区域")
click(deleteButton)
check("界面：点击红色删除图标打开现有删除确认，不直接删区域，并先收起提示",
  C.dialog and C.dialog.kind == "delete" and UI.modal:IsShown()
  and NS.Areas.Find("area_2") ~= nil and TOOLTIP.shown == false)
click(UI.modalCancel)
check("界面：取消删除确认后区域与选中不变",
  C.dialog == nil and NS.Areas.Find("area_2") ~= nil and C.selectedAreaId == "area_2")
hover(deleteButton, false)
hover(UI.displayHeader, true)
check("界面：技能区域「显示」标题 Tooltip 按定稿提示左右拖动排序、左侧优先与超出上限时只显示靠前图标",
  TOOLTIP.shown and #TOOLTIP.lines == 1
  and TOOLTIP.lines[1] == "左右拖动图标可调整顺序：最左侧优先级最高，越往右优先级越低；超出显示数量上限时，只显示靠前的图标")
hover(UI.displayHeader, false)

--[==[ 旧区域页左侧行/16px 齿轮/5 列/底部常驻说明用例（已由上面新布局用例取代）。
-- 3. 区域页：两段图标池、5 列、tooltip、拖放添加/排序/移除/取消。
click(areaRow("area_2"))
check("配置：点击左侧区域切到技能区域页", C.view == "area" and C.selectedAreaId == "area_2")
check("界面：显示区为空时放一个 CDM 同款空槽位（cdm-empty，38×38），不再显示说明文字",
  #UI.shownTiles == 0 and UI.displayEmptySlot ~= nil and UI.displayEmptySlot._empty == true
  and UI.displayEmptySlot._icon.atlas == "cdm-empty"
  and UI.displayEmptySlot.size[1] == 38 and UI.displayEmptySlot.size[2] == 38
  and UI.displayEmptySlot.lastPoint and UI.displayEmptySlot.lastPoint.point == "TOPLEFT"
  and UI.displayEmptySlot.lastPoint.y == -2
  and UI.displayEmptySlot.mouseEnabled == true
  and type(UI.displayEmptySlot.scripts.OnEnter) == "function"
  and type(UI.displayEmptySlot.scripts.OnLeave) == "function"
  and UI.displayEmptySlot.scripts.OnClick == nil and UI.displayEmptySlot.scripts.OnMouseUp == nil
  and UI.displayEmptySlot.scripts.OnDragStart == nil)
local emptySlot = UI.displayEmptySlot
hover(emptySlot, true)
check("界面：空槽位鼠标经过显示原生高亮描边",
  emptySlot._highlight ~= nil and emptySlot._highlight.shown == true
  and emptySlot._highlight.texture == "Interface\\Buttons\\ButtonHilight-Square"
  and emptySlot._highlight.blendMode == "ADD"
  and emptySlot._highlight.layer == "HIGHLIGHT"
  and emptySlot._highlight.allPoints == true and emptySlot._highlight.alpha == nil)
hover(emptySlot, false)
check("界面：空槽位鼠标移出后高亮消失", emptySlot._highlight.shown == false)
check("界面：不显示区有可用技能时没有空槽位", #UI.hiddenTiles > 0 and UI.hiddenEmptySlot == nil)
check("说明：技能区域页的类型说明 + 拖动提示已移到右栏内容底部",
  UI.areaDescription
  and UI.areaDescription:GetText():find("显示区从左到右就是优先级", 1, true)
  and UI.areaDescription:GetText():find("拖动图标可在「显示／不显示」间移动", 1, true)
  and UI.areaDescription.lastPoint and UI.areaDescription.lastPoint.relativeTo == UI.rightContent
  and UI.areaDescription.lastPoint.y < -100)
check("说明：底部说明文字变量与控件已删", UI.noteText == nil and UI.noteHintText == nil)
local areaTopCopy = {}
for _, item in ipairs(UI.rightContent._dynamic or {}) do
  if type(item.GetText) == "function" then areaTopCopy[#areaTopCopy + 1] = item:GetText() end
end
areaTopCopy = table.concat(areaTopCopy, "\n")
check("说明：区域页滚动内容不再包含页面标题，仍保留底部说明",
  not areaTopCopy:find("爆发（技能区域）", 1, true)
  and areaTopCopy:find("显示区从左到右就是优先级", 1, true)
  and areaTopCopy:find("拖动图标可在「显示／不显示」间移动", 1, true))
check("界面：区域页没有顶部重命名/删除大按钮", UI.renameButton == nil and UI.deleteButton == nil)
check("界面：显示/不显示使用原生 ListHeaderThreeSliceTemplate 标题",
  UI.displayHeader.template == "ListHeaderThreeSliceTemplate"
  and UI.hiddenHeader.template == "ListHeaderThreeSliceTemplate"
  and UI.displayHeader.ftype == "Button" and UI.hiddenHeader.ftype == "Button")
check("界面：选中区域使用原生 Options_List_Active；齿轮和红删除按钮只随选中行显示",
  UI.areaRows[2]._rowBg.atlas == "Options_List_Active" and UI.areaRows[2]._actionButton:IsShown() == true
  and UI.areaRows[2]._deleteButton:IsShown() == true
  and UI.areaRows[1]._actionButton:IsShown() == false
  and UI.areaRows[1]._deleteButton:IsShown() == false
  and UI.homeTab._rowBg.shown == false)
check("界面：区域行高 26、步距 30，与新建按钮和技能池行统一",
  UI.areaRows[1].size[2] == 26 and UI.areaRows[2].lastPoint.y == -30
  and UI.areaRows[1].lastPoint.y == 0)
local gearButton = UI.areaRows[2]._actionButton
local deleteButton = UI.areaRows[2]._deleteButton
check("界面：重命名按钮改用原生铅笔 Pencil-Icon atlas，16×16 在行右侧",
  gearButton.size[1] == 16 and gearButton.size[2] == 16
  and gearButton.textures[1].atlas == "Pencil-Icon"
  and gearButton.lastPoint and gearButton.lastPoint.point == "RIGHT"
  and gearButton.lastPoint.relativeTo == UI.areaRows[2]
  and gearButton.lastPoint.x == 0 and gearButton.lastPoint.y == 0)
check("界面：红色删除按钮与编辑模式同款贴图，16×16 钉在齿轮左侧 3px",
  deleteButton.size[1] == 16 and deleteButton.size[2] == 16
  and deleteButton.textures[1].texture == "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
  and deleteButton.lastPoint and deleteButton.lastPoint.point == "RIGHT"
  and deleteButton.lastPoint.relativeTo == gearButton
  and deleteButton.lastPoint.relativePoint == "LEFT"
  and deleteButton.lastPoint.x == -3 and deleteButton.lastPoint.y == 0)
hover(gearButton, true)
check("界面：齿轮悬停显示单行「重命名区域」提示",
  TOOLTIP.shown and #TOOLTIP.lines == 1 and TOOLTIP.lines[1] == "重命名区域")
hover(gearButton, false)
check("界面：齿轮移出后 Tooltip 隐藏", TOOLTIP.shown == false)
hover(deleteButton, true)
check("界面：红色删除按钮悬停显示单行「删除区域」提示",
  TOOLTIP.shown and #TOOLTIP.lines == 1 and TOOLTIP.lines[1] == "删除区域")
click(deleteButton)
check("界面：点击红色删除按钮打开现有删除确认，不直接删区域，并先收起提示",
  C.dialog and C.dialog.kind == "delete" and UI.modal:IsShown()
  and NS.Areas.Find("area_2") ~= nil and TOOLTIP.shown == false)
click(UI.modalCancel)
check("界面：取消删除确认后区域与选中不变",
  C.dialog == nil and NS.Areas.Find("area_2") ~= nil and C.selectedAreaId == "area_2")
hover(deleteButton, false)
hover(UI.areaRows[1], true)
check("界面：未选中区域悬浮使用原生 Options_List_Hover",
  UI.areaRows[1]._rowBg.shown == true and UI.areaRows[1]._rowBg.atlas == "Options_List_Hover"
  and UI.areaRows[1]._actionButton:IsShown() == false
  and UI.areaRows[1]._deleteButton:IsShown() == false)
hover(UI.areaRows[1], false)
check("界面：移出后悬浮底消失", UI.areaRows[1]._rowBg.shown == false)

--]==]

check("界面：技能区域显示区为空，不显示区含全部可用技能方式",
  #UI.shownTiles == 0 and #UI.hiddenTiles == #NS.Areas.EligibleOptions("skill")
  and UI.hiddenTiles[1]._source == "hidden")
check("界面：不显示区图标每行 8 个、42×42、列距 4，行距随两行字高变化",
  UI.hiddenTiles[8].lastPoint.x == 7 * 46
  and UI.hiddenTiles[9].lastPoint.x == 0
  and UI.hiddenTiles[9].lastPoint.y == -(UI.hiddenTiles[1].size[2] + 8)
  and UI.hiddenTiles[1].size[1] == 42)
local hiddenGhostCooldown = modeTile(UI.hiddenTiles, "ghostly_strike", "cooldown")
check("界面：图标下方有模式小字", hiddenGhostCooldown._caption:GetText() == "冷却")
local skillAreaTipsChecked = checkAreaTooltipTexts("skill", UI.hiddenTiles)
check("界面：技能区域图标完整 Tooltip 覆盖所有可用模式",
  skillAreaTipsChecked == #NS.Areas.EligibleOptions("skill"),
  tostring(skillAreaTipsChecked) .. "/" .. tostring(#NS.Areas.EligibleOptions("skill")))

check("界面：两个分组标题为可点击原生标题并显示原生展开箭头",
  UI.displayHeader.headerText == "显示" and UI.hiddenHeader.headerText == "不显示"
  and UI.displayHeader.Right.atlas == "Options_ListExpand_Right_Expanded"
  and UI.hiddenHeader.Right.atlas == "Options_ListExpand_Right_Expanded"
  and UI.displayHeader.titleColors[false] ~= nil and UI.displayHeader.titleColors[true] ~= nil)
local hiddenOptionsBeforeCollapse = #UI.hiddenTiles
click(UI.displayHeader)
check("折叠：点击显示标题收起该区，换原生折叠箭头并隐藏内容",
  C.collapsed["area_2"] and C.collapsed["area_2"].show == true
  and UI.displayHeader.collapsed == true
  and UI.displayHeader.Right.atlas == "Options_ListExpand_Right"
  and UI.displayGrid:IsShown() == false and #UI.shownTiles == 0
  and UI.hiddenHeader.lastPoint.relativeTo == UI.rightContent
  and UI.hiddenHeader.lastPoint.x == 7 and UI.hiddenHeader.lastPoint.y == -37)
click(UI.displayHeader)
check("折叠：再次点击显示标题展开并恢复内容",
  not C.collapsed["area_2"].show and UI.displayHeader.collapsed == false
  and UI.displayHeader.Right.atlas == "Options_ListExpand_Right_Expanded"
  and UI.displayGrid:IsShown() == true and #UI.hiddenTiles == hiddenOptionsBeforeCollapse)
click(UI.hiddenHeader)
check("折叠：点击不显示标题收起，箭头与图标区同步",
  C.collapsed["area_2"].hidden == true and UI.hiddenHeader.collapsed == true
  and UI.hiddenHeader.Right.atlas == "Options_ListExpand_Right"
  and UI.hiddenGrid:IsShown() == false and #UI.hiddenTiles == 0)
C.Refresh()
check("折叠：状态只记在本次窗口会话内，刷新后仍保持折叠",
  UI.hiddenHeader.collapsed == true and not UI.hiddenGrid:IsShown()
  and #UI.hiddenTiles == 0 and #skillArea.skills == 0)
click(UI.hiddenHeader)
check("折叠：展开后恢复全部不显示图标，关联数据未变",
  not C.collapsed["area_2"].hidden and UI.hiddenHeader.collapsed == false
  and UI.hiddenHeader.Right.atlas == "Options_ListExpand_Right_Expanded"
  and UI.hiddenGrid:IsShown() and #UI.hiddenTiles == hiddenOptionsBeforeCollapse
  and #skillArea.skills == 0)

-- CDM 式拖动状态机：拾取音效、原生抓取图标、源图标变灰、插入线、右键取消。
local probeTile = modeTile(UI.hiddenTiles, "ghostly_strike", "ready")
local pickupsBeforeProbe = #DRAGGED_ITEM.pickups
startDrag(probeTile)
assignGeometry()
CURSOR_X, CURSOR_Y = 80, 491
updateDrag()
check("拖动：拾取音效、源图标变灰并取起原生拖动图标",
  SOUNDS_PLAYED[#SOUNDS_PLAYED] == SOUNDKIT.UI_CURSOR_PICKUP_OBJECT
  and probeTile._icon.desaturated == true
  and #DRAGGED_ITEM.pickups == pickupsBeforeProbe + 1
  and UI.dragMonitor:IsShown() and UI.dragMonitor.events.GLOBAL_MOUSE_UP == true)
check("拖动：光标在显示标题上时显示原生 CDM-vertical 插入标记",
  UI.dragMarker:IsShown() and UI.dragMarker._texture.atlas == "CDM-vertical"
  and C.drag.hover and C.drag.hover.kind == "shownAppend")
mouseUp("RightButton")
advance(0)
check("拖动：右键取消恢复原样、隐藏标记并卸载临时监听",
  C.drag == nil and probeTile._icon.desaturated == false
  and not UI.dragMarker:IsShown() and not UI.dragMonitor:IsShown()
  and UI.dragMonitor.events.GLOBAL_MOUSE_UP == nil
  and #skillArea.skills == 0
  and SOUNDS_PLAYED[#SOUNDS_PLAYED] == SOUNDKIT.UI_CURSOR_DROP_OBJECT)

local firstPickups = #DRAGGED_ITEM.pickups
dragTo(modeTile(UI.hiddenTiles, "strike", "ready"), UI.displayHeader)
check("拖放：从不显示拖到显示区标题追加到显示区",
  #skillArea.skills == 1 and skillArea.skills[1].skill == "strike"
  and skillArea.skills[1].mode == "ready"
  and #UI.shownTiles == 1 and UI.shownTiles[1]._caption:GetText() == "就绪"
  and #UI.hiddenTiles == #NS.Areas.EligibleOptions("skill") - 1
  and modeTile(UI.hiddenTiles, "strike", "ready") == nil)
check("拖放：开始拖动时取起图标，结束时清理",
  #DRAGGED_ITEM.pickups == firstPickups + 1 and DRAGGED_ITEM.clears > 0 and C.drag == nil
  and not UI.dragMarker:IsShown() and not UI.dragMonitor:IsShown()
  and UI.dragMonitor.events.GLOBAL_MOUSE_UP == nil
  and SOUNDS_PLAYED[#SOUNDS_PLAYED] == SOUNDKIT.UI_CURSOR_DROP_OBJECT)

local firstShown = UI.shownTiles[1]
local riposteSource = modeTile(UI.hiddenTiles, "riposte", "ready")
startDrag(riposteSource)
assignGeometry()
CURSOR_X = firstShown._rect.left + firstShown._rect.width * 0.8
CURSOR_Y = firstShown._rect.bottom + firstShown._rect.height / 2
updateDrag()
check("拖动：光标在目标图标右半侧时选择后插并显示原生竖线",
  C.drag.hover and C.drag.hover.kind == "shownTile" and C.drag.hover.index == 1
  and C.drag.hover.after == true and UI.dragMarker:IsShown()
  and UI.dragMarker.lastPoint.relativeTo == firstShown._icon
  and UI.dragMarker.lastPoint.relativePoint == "RIGHT" and UI.dragMarker.lastPoint.x == 4)
mouseUp("LeftButton")
advance(0)
check("拖放：拖到图标右半侧时插入到它后面",
  #skillArea.skills == 2 and skillArea.skills[1].skill == "strike"
  and skillArea.skills[2].skill == "riposte")
check("拖放：界面显示的显示区顺序与数据一致",
  UI.shownTiles[1]._skillId == "strike" and UI.shownTiles[2]._skillId == "riposte")

local LEARN = { 1329283, 1329549, 14278, 14251, 14183, 14177 }
for _, id in ipairs(LEARN) do LEARNED[id] = true end
IN_COMBAT, CAN_ATTACK, TARGET_DEAD, CD_READY = true, true, false, true
setUnit("target", "GUID-CONFIG", "CONFIG")
NS.RefreshLearned()
NS.RefreshDisplay()
check("显示：关联顺序驱动实际显示的优先级",
  table.concat(visibleSkills("area_2"), ",") == "strike,riposte",
  table.concat(visibleSkills("area_2"), ","))

UI.shownTiles[1]._left, UI.shownTiles[1]._right = 0, 46
dragTo(UI.shownTiles[2], UI.shownTiles[1], 5)
NS.RefreshDisplay()
check("拖放：在显示区内拖到目标左侧可调整优先级",
  skillArea.skills[1].skill == "riposte" and skillArea.skills[2].skill == "strike"
  and table.concat(visibleSkills("area_2"), ",") == "riposte,strike"
  and #((E.GetProxy("area_2").preview or {}).textures or {}) == 2,
  table.concat(visibleSkills("area_2"), ","))

local beforeCancel = copyValue(skillArea.skills)
cancelDrag(UI.shownTiles[1])
check("拖放：未落在目标上会恢复原样", C.drag == nil
  and skillArea.skills[1].skill == beforeCancel[1].skill
  and skillArea.skills[2].skill == beforeCancel[2].skill)

dragTo(UI.shownTiles[1], UI.hiddenHeader)
check("拖放：从显示区拖回不显示区即移除",
  #skillArea.skills == 1 and skillArea.skills[1].skill == "strike"
  and #UI.shownTiles == 1 and modeTile(UI.hiddenTiles, "riposte", "ready") ~= nil)

-- 界面不再产生重复项；旧存档里的重复仍逐项存在并可移除。
skillArea.skills[#skillArea.skills + 1] = { skill = "strike", mode = "ready" }
C.Refresh()
check("重复：界面不允许新增同键项，但旧重复项仍保留显示",
  #UI.shownTiles == 2 and modeTile(UI.hiddenTiles, "strike", "ready") == nil)
dragTo(UI.shownTiles[2], UI.hiddenHeader)
check("重复：拖出一个旧重复项，另一个仍保留",
  #skillArea.skills == 1 and skillArea.skills[1].skill == "strike")
dragTo(UI.shownTiles[1], UI.hiddenHeader)
check("拖放：显示区删空后预览为空",
  #skillArea.skills == 0 and #UI.shownTiles == 0
  and #((E.GetProxy("area_2").preview or {}).textures or {}) == 0)

-- 原生 CDM 源码里左键单击图标也会进入拾取状态，再点一次才放下。
local clickSource = modeTile(UI.hiddenTiles, "ghostly_strike", "ready")
local clickMouseUp = clickSource:GetScript("OnMouseUp")
assert(clickMouseUp, "左键单击拾取脚本缺失")
clickMouseUp(clickSource, "LeftButton", true)
assignGeometry()
CURSOR_X, CURSOR_Y = 80, 491
updateDrag()
check("拖动：左键单击也能拾取并显示标题上的插入线",
  C.drag ~= nil and C.drag.eatNextMouseUp == "LeftButton"
  and UI.dragMarker:IsShown() and #skillArea.skills == 0)
mouseUp("LeftButton")
check("单击拾取：本次松开被原生状态机吃掉，不提前放下",
  C.drag ~= nil and C.drag.eatNextMouseUp == nil and #skillArea.skills == 0)
mouseUp("LeftButton")
advance(0)
check("单击拾取：再点显示区放下，加入并清理状态",
  #skillArea.skills == 1 and skillArea.skills[1].skill == "ghostly_strike"
  and #UI.shownTiles == 1 and C.drag == nil and not UI.dragMarker:IsShown())
dragTo(UI.shownTiles[1], UI.hiddenHeader)
check("单击拾取：拖出恢复显示区为空，后续用例继续", #skillArea.skills == 0 and #UI.shownTiles == 0)

-- 4. track / target：两段拖放但不允许排序，最终顺序由客户端决定。
click(areaRow("area_1"))
check("说明：追踪区域页不再显示底部说明，固定在顶部的是区域名「追踪」",
  UI.areaDescription == nil and UI.noteText == nil and UI.noteHintText == nil
  and UI.areaTitle:GetText() == "追踪")
check("界面：追踪区域标题右侧类型标签为「追踪区域」",
  UI.areaTypeLabel ~= nil and UI.areaTypeLabel:GetText() == "追踪区域"
  and UI.areaTypeLabel.lastPoint and UI.areaTypeLabel.lastPoint.relativeTo == UI.areaTitle)
GameTooltip:Hide()
hover(UI.displayHeader, true)
check("track：「显示」标题不再挂顺序提示，悬停不弹 Tooltip",
  UI.displayHeader:GetScript("OnEnter") == nil and UI.displayHeader:GetScript("OnLeave") == nil
  and TOOLTIP.shown == false)
hover(UI.displayHeader, false)
check("track：不显示区只列当前类型可用的追踪光环",
  #UI.hiddenTiles == #NS.Areas.EligibleOptions("track"))
local badTrack = false
for _, tile in ipairs(UI.hiddenTiles) do if tile._mode ~= "selfbuff" then badTrack = true end end
check("track：不显示区不混入其他模式", not badTrack)
local trackAreaTipsChecked = checkAreaTooltipTexts("track", UI.hiddenTiles)
check("界面：追踪区域图标完整 Tooltip 覆盖所有可用模式",
  trackAreaTipsChecked == #NS.Areas.EligibleOptions("track"),
  tostring(trackAreaTipsChecked) .. "/" .. tostring(#NS.Areas.EligibleOptions("track")))
local sapTile = modeTile(UI.hiddenTiles, "sap", "selfbuff")
sapSkill.modes.selfbuff.description = "敌人身上有你的闷棍光环时显示。"
hover(sapTile, true)
check("track：区域图标 Tooltip 也用该技能的独立描述（和技能池同一份）",
  textLinesEqual(TOOLTIP.lines, { "闷棍 · 追踪", "敌人身上有你的闷棍光环时显示。" }),
  textLinesDiff(TOOLTIP.lines, { "闷棍 · 追踪", "敌人身上有你的闷棍光环时显示。" }))
hover(sapTile, false)
sapSkill.modes.selfbuff.description = sapOriginalDescription
dragTo(sapTile, UI.displayHeader)
advance(0)
local trackFrame = containerFor("area_1")
check("track：拖入后客户端候选立即包含对应光环",
  trackFrame and trackFrame.group.opts.candidateFilters.includeSpellIDs[1324484] == true)
dragTo(modeTile(UI.hiddenTiles, "gouge", "selfbuff"), UI.displayHeader)
advance(0)
local beforeTrackOrder = { "sap", "gouge" }
check("track：显示区按加入顺序排列",
  #trackArea.skills == 2 and trackArea.skills[1].skill == beforeTrackOrder[1]
  and trackArea.skills[2].skill == beforeTrackOrder[2])
UI.shownTiles[2]._left, UI.shownTiles[2]._right = 0, 46
dragTo(UI.shownTiles[2], UI.shownTiles[1], 5)
check("track：显示区内拖动不改变顺序", trackArea.skills[1].skill == "sap"
  and trackArea.skills[2].skill == "gouge")
dragTo(UI.shownTiles[1], UI.hiddenHeader)
dragTo(UI.shownTiles[1], UI.hiddenHeader)
advance(0)
trackFrame = containerFor("area_1")
check("track：删空后候选集合为空且不会变成显示全部",
  trackFrame and type(trackFrame.group.opts.candidateFilters.includeSpellIDs) == "table"
  and next(trackFrame.group.opts.candidateFilters.includeSpellIDs) == nil)

click(areaRow("area_3"))
check("说明：目标区域页不再显示底部说明，固定在顶部的是区域名「目标区」",
  UI.areaDescription == nil and UI.noteText == nil and UI.noteHintText == nil
  and UI.areaTitle:GetText() == "目标区")
check("界面：目标区域标题右侧类型标签为「目标区域」",
  UI.areaTypeLabel ~= nil and UI.areaTypeLabel:GetText() == "目标区域"
  and UI.areaTypeLabel.lastPoint and UI.areaTypeLabel.lastPoint.relativeTo == UI.areaTitle)
GameTooltip:Hide()
hover(UI.displayHeader, true)
check("target：「显示」标题不再挂顺序提示，悬停不弹 Tooltip",
  UI.displayHeader:GetScript("OnEnter") == nil and UI.displayHeader:GetScript("OnLeave") == nil
  and TOOLTIP.shown == false)
hover(UI.displayHeader, false)
check("target：不显示区只列目标光环", #UI.hiddenTiles == #NS.Areas.EligibleOptions("target"))
local deathMarkTargetTile = modeTile(UI.hiddenTiles, "death_mark", "targetdebuff")
check("target：死亡印记 targetdebuff 可配置", deathMarkTargetTile ~= nil)
local targetAreaTipsChecked = checkAreaTooltipTexts("target", UI.hiddenTiles)
check("界面：目标区域图标完整 Tooltip 覆盖所有可用模式",
  targetAreaTipsChecked == #NS.Areas.EligibleOptions("target"),
  tostring(targetAreaTipsChecked) .. "/" .. tostring(#NS.Areas.EligibleOptions("target")))
local cheapTile = modeTile(UI.hiddenTiles, "cheap_shot", "targetdebuff")
dragTo(cheapTile, UI.displayHeader)
advance(0)
local targetFrame = containerFor("area_3")
check("target：拖入后候选包含偷袭光环",
  targetFrame and targetFrame.group.opts.candidateFilters.includeSpellIDs[1833] == true)

-- 5. 旧存档失效关联不被自动删除，tooltip 标为不可用，拖出可移除。
click(areaRow("area_2"))
skillArea.skills = { { skill = "strike", mode = "ready" }, { skill = "missing_skill", mode = "ready" } }
C.Refresh()
check("旧数据：失效关联仍在显示区，图标标为失效",
  #UI.shownTiles == 2 and UI.shownTiles[2]._usable == false
  and UI.shownTiles[2]._caption:GetText() == "失效")
hover(UI.shownTiles[2], true)
check("旧数据：失效关联 tooltip 说明当前区域不可用",
  TOOLTIP.lines[1] == "未知技能 · 就绪"
  and TOOLTIP.lines[2] == "这条关联在当前区域不可用。")
hover(UI.shownTiles[2], false)
dragTo(UI.shownTiles[2], UI.hiddenHeader)
check("旧数据：失效关联可拖出移除", #skillArea.skills == 1 and skillArea.skills[1].skill == "strike")

-- 6. 区域改名/删除：行内操作菜单，来源是区域行选中态。
DingCharacterDB.areaLayout.test.area_2 = { maxCount = 3, align = "center" }
DingCharacterDB.areaLayout["星"] = { area_2 = { hidden = true } }
local beforeRenameProxy = E.GetProxy("area_2")
local otherProxy = E.GetProxy("area_3")
local oldArea1Proxy = E.GetProxy("area_1")
click(areaRow("area_2"))
local menusBeforeRename = #MENU_OPENED
clickRename("area_2")
check("齿轮：点击直接打开重命名窗口，不再弹二级菜单",
  C.dialog and C.dialog.kind == "rename" and #MENU_OPENED == menusBeforeRename
  and UI.modalNameBox:GetText() == "爆发")
check("界面：重命名弹窗缩小到 360×210，按钮 130×22 居中左保存右取消",
  UI.modalPanel.size[1] == 360 and UI.modalPanel.size[2] == 210
  and UI.modalBorder and UI.modalBorder.template == "DialogBorderTemplate"
  and UI.modalBorder.parent == UI.modalPanel and UI.modalTitle:GetText() == "重命名区域"
  and UI.modalConfirm:GetText() == "保存" and UI.modalCancel:GetText() == "取消"
  and UI.modalConfirm.size[1] == 130 and UI.modalConfirm.size[2] == 22
  and UI.modalConfirm.lastPoint.point == "BOTTOMRIGHT"
  and UI.modalConfirm.lastPoint.relativeTo == UI.modalPanel
  and UI.modalConfirm.lastPoint.x == -5 and UI.modalConfirm.lastPoint.y == 18
  and UI.modalCancel.lastPoint.point == "BOTTOMLEFT"
  and UI.modalCancel.lastPoint.relativeTo == UI.modalPanel
  and UI.modalCancel.lastPoint.x == 5 and UI.modalCancel.lastPoint.y == 18)
UI.modalNameBox:SetText("新爆发")
click(UI.modalConfirm)
check("行菜单：改名只改显示名，id/类型/技能/布局数据保持不变",
  skillArea.name == "新爆发" and skillArea.id == "area_2" and skillArea.type == "skill"
  and skillArea.skills[1].skill == "strike"
  and DingCharacterDB.areaLayout.test.area_2.maxCount == 3
  and DingCharacterDB.areaLayout["星"].area_2.hidden == true)
local renamedProxy = E.GetProxy("area_2")
check("行菜单：改名立即重注册代理并更新显示名",
  renamedProxy and renamedProxy ~= beforeRenameProxy
  and LIB.frameSelections[renamedProxy] and LIB.frameDefaults[renamedProxy].label == "Ding: 新爆发"
  and LIB.frameSelections[beforeRenameProxy] == nil and LIB.frameSettings[beforeRenameProxy] == nil
  and LIB.frameDefaults[beforeRenameProxy] == nil and LIB.frameButtons[beforeRenameProxy] == nil)
check("行菜单：改名不影响其他区域代理", E.GetProxy("area_3") == otherProxy and E.GetProxy("area_1") == oldArea1Proxy)
check("行菜单：代理总数不因改名增长", countKeys(LIB.frameSelections) == #NS.Areas.List())
check("界面：改名后右侧标签首字与 tooltipText 立即更新",
  areaRow("area_2")._glyph:GetText() == "新" and areaRow("area_2").tooltipText == "新爆发")

click(areaRow("area_1"))
clickRename("area_1")
UI.modalNameBox:SetText("目标区")
click(UI.modalConfirm)
check("行菜单：重名改名被拒绝并显示原因",
  NS.Areas.Find("area_1").name == "追踪" and C.dialog and hasText(UI.modalPanel, "已经有同名区域"))
click(UI.modalCancel)
check("行菜单：取消改名不留下对话框", C.dialog == nil and not UI.modal:IsShown())

-- 7. 高级选项里的区域勾选块跟随增删改名。
local advContainer = CreateFrame("Frame", nil, EditModeManagerFrame)
local fakeScrollChild = { AdvancedOptionsContainer = advContainer }
local fakeScroll = CreateFrame("ScrollFrame", nil, EditModeManagerFrame)
fakeScroll.GetScrollChild = function() return fakeScrollChild end
EditModeManagerFrame.AccountSettings = { SettingsContainer = fakeScroll }
EditModeManagerFrame.IsShown = function() return true end
EditModeManagerFrame.Layout = function() end
E.SyncPanel()
check("面板：高级选项块按当前区域建立", E.panelChecks and #E.panelChecks == 3)
click(UI.plusTab)
UI.modalNameBox:SetText("监控")
chooseAreaType("skill")
click(UI.modalConfirm)
local extraArea = NS.Areas.Find("area_4")
check("面板：新建后高级选项块立即多出对应行",
  extraArea and E.panelChecks and #E.panelChecks == 4
  and E.panelChecks[4].id == "area_4"
  and E.panelChecks[4].frame.parent.Label:GetText() == "监控")
click(areaRow("area_4"))
clickRename("area_4")
UI.modalNameBox:SetText("监控二")
click(UI.modalConfirm)
check("面板：改名后高级选项行文字立即更新", E.panelChecks[4].frame.parent.Label:GetText() == "监控二")
clickDelete("area_4")
click(UI.modalConfirm)
check("面板：删除后高级选项块立即少一行", #E.panelChecks == 3 and E.panelChecks[4] == nil)

-- 8. 删除：取消、确认、跨布局清理、代理注销、原生显示对象清理、选中回落。
click(areaRow("area_3"))
DingCharacterDB.areaLayout["星"].area_3 = { maxCount = 1 }
advance(0)
local deleteProxy = E.GetProxy("area_3")
local deleteFrame = containerFor("area_3")
clickDelete("area_3")
check("删除按钮：点击直接打开删除确认并说明跨布局影响", C.dialog and C.dialog.kind == "delete"
  and hasText(UI.modalPanel, "删除后无法撤销") and hasText(UI.modalPanel, "所有布局"))
check("界面：删除弹窗缩小到 360×180，按钮 130×22 居中左删除右取消",
  UI.modalPanel.size[1] == 360 and UI.modalPanel.size[2] == 180
  and UI.modalBorder and UI.modalBorder.template == "DialogBorderTemplate"
  and UI.modalBorder.parent == UI.modalPanel and UI.modalTitle:GetText() == "删除区域"
  and UI.modalConfirm:GetText() == "删除" and UI.modalCancel:GetText() == "取消"
  and UI.modalConfirm.size[1] == 130 and UI.modalConfirm.size[2] == 22
  and UI.modalConfirm.lastPoint.point == "BOTTOMRIGHT"
  and UI.modalConfirm.lastPoint.relativeTo == UI.modalPanel
  and UI.modalConfirm.lastPoint.x == -5 and UI.modalConfirm.lastPoint.y == 18
  and UI.modalCancel.lastPoint.point == "BOTTOMLEFT"
  and UI.modalCancel.lastPoint.relativeTo == UI.modalPanel
  and UI.modalCancel.lastPoint.x == 5 and UI.modalCancel.lastPoint.y == 18)
click(UI.modalCancel)
check("删除按钮：取消删除不改变区域与代理", NS.Areas.Find("area_3") ~= nil and E.GetProxy("area_3") == deleteProxy)
clickDelete("area_3")
click(UI.modalConfirm)
check("删除按钮：确认删除后区域与所有布局记录消失",
  NS.Areas.Find("area_3") == nil and DingCharacterDB.areaLayout.test.area_3 == nil
  and DingCharacterDB.areaLayout["星"].area_3 == nil and #NS.Areas.List() == 2)
check("删除：代理注册、配置、默认位置和按钮全部清理",
  E.GetProxy("area_3") == nil and LIB.frameSelections[deleteProxy] == nil
  and LIB.frameSettings[deleteProxy] == nil and LIB.frameDefaults[deleteProxy] == nil
  and LIB.frameButtons[deleteProxy] == nil and _G["DingEdit_area_3"] == nil)
check("删除：客户端容器名清理", deleteFrame ~= nil and _G["DingArea_area_3"] == nil
  and containerFor("area_3") == nil)
advance(0)
local stillDisplayed = false
for _, entry in ipairs(NS.lastAreas or {}) do if entry.area.id == "area_3" then stillDisplayed = true end end
check("删除：刷新结果不再包含该区域", not stillDisplayed)
check("删除：当前选中区域被删后选择相邻区域，区域页顶部标题同步为相邻区域名",
  C.view == "area" and C.selectedAreaId == "area_2" and UI.areaTitle ~= nil
  and UI.areaTitle:GetText() == "新爆发"
  and UI.areaTypeLabel ~= nil and UI.areaTypeLabel:GetText() == "技能区域"
  and UI.areaTypeLabel.lastPoint and UI.areaTypeLabel.lastPoint.relativeTo == UI.areaTitle
  and not hasText(UI.rightContent, "新爆发（技能区域）")
  and #UI.areaTabs == 2 and UI.plusTab.lastPoint.relativeTo == UI.areaTabs[2])

-- 9. 编辑模式互斥与进入编辑模式的原生入口。
C.Close()
C.Open()
check("配置：页面正常重开，回到技能池后区域类型标签已清空",
  C.frame:IsShown() and C.view == "pool" and UI.areaTypeLabel == nil)
local openCountBefore = #NS.Areas.List()
E.editing = true
local createdWhileEditing, createErr = NS.Areas.Create("不允许", "skill")
check("配置：编辑模式中拒绝区域结构与关联修改", not createdWhileEditing and createErr ~= nil
  and #NS.Areas.List() == openCountBefore)
local addedWhileEditing, addErr = NS.Areas.AddSkill("area_1", "sap", "selfbuff")
check("配置：编辑模式中拒绝技能关联修改", not addedWhileEditing and addErr ~= nil)
C.Close()
local openedWhileEditing = C.Open()
check("配置：编辑模式中不能打开配置窗口", openedWhileEditing == false and not C.frame:IsShown())
E.editing = false
C.Open()
fireLibCallback("enter")
check("配置：原生进入编辑模式回调会关闭窗口", not C.frame:IsShown())
E.editing = false
E.staged = {}
E.dirty = false

C.Open()
SHOW_UI_PANEL_CALLS = {}
local realCanEnter = EditModeManagerFrame.CanEnterEditMode
EditModeManagerFrame.CanEnterEditMode = function() return false end
click(UI.enterEditModeButton)
check("配置：原生判断不可进入时不调用 ShowUIPanel，窗口保留",
  #SHOW_UI_PANEL_CALLS == 0 and C.frame:IsShown())
EditModeManagerFrame.CanEnterEditMode = realCanEnter
click(UI.enterEditModeButton)
check("配置：可以进入时经原生 ShowUIPanel 打开编辑模式",
  #SHOW_UI_PANEL_CALLS == 1 and SHOW_UI_PANEL_CALLS[1] == EditModeManagerFrame and not C.frame:IsShown())

C.Open()
local realShowUIPanel = ShowUIPanel
ShowUIPanel = function() error("mock native failure") end
click(UI.enterEditModeButton)
check("配置：原生入口报错时窗口保留", C.frame:IsShown())
ShowUIPanel = realShowUIPanel
C.Close()

-- 10. 删除中间/末尾区域时选中回落，最终持久数据一致。
C.Open()
local midArea = NS.Areas.Create("待删中间", "target")
local tailArea = NS.Areas.Create("待删末尾", "target")
C.Refresh()
click(areaRow(midArea.id))
clickDelete(midArea.id)
click(UI.modalConfirm)
check("删除：删除中间区域后选中后一个",
  NS.Areas.Find(midArea.id) == nil and C.view == "area" and C.selectedAreaId == tailArea.id)
clickDelete(tailArea.id)
click(UI.modalConfirm)
check("删除：删除末尾区域后选中前一个，回到原来两区域",
  NS.Areas.Find(tailArea.id) == nil and C.selectedAreaId == "area_2" and #NS.Areas.List() == 2)
SlashCmdList["DING"]("")
check("配置：窗口改动直接进入角色存档表，不新建独立状态",
  DingCharacterDB.areas[1].id == "area_1" and DingCharacterDB.areas[1].name == "追踪"
  and DingCharacterDB.areas[2].id == "area_2" and DingCharacterDB.areas[2].name == "新爆发"
  and #DingCharacterDB.areas == 2)
check("配置：关闭重开后数据与列表仍一致", (function()
C.Close(); C.Open()
return #NS.Areas.List() == 2 and #UI.areaTabs == 2 and #UI.tabs == 4
  and UI.poolCells and #UI.poolCells == 20
end)())

-- 11. 未学会：技能池和区域页都可查看/配置，图标灰显；运行时技能判定仍忽略。
setSkillLearned("ghostly_strike", false)
fire("SPELLS_CHANGED")
check("未学会：SPELLS_CHANGED 让开着的技能池刷新，未学会图标仍在池中且置灰",
  C.view == "pool" and #UI.poolCells == 20
  and poolCell("ghostly_strike") ~= nil
  and poolCell("ghostly_strike").textures[1].desaturated == true
  and poolCell("kidney_shot").textures[1].desaturated == false)
hover(poolCell("ghostly_strike"), true)
local expectedUnlearnedTip = expectedPoolLines("ghostly_strike")
expectedUnlearnedTip[#expectedUnlearnedTip + 1] = "未学会（可配置，当前不会在战斗中显示）"
check("未学会：技能池 Tooltip 提示可配置但当前不会在战斗中显示",
  textLinesEqual(TOOLTIP.lines, expectedUnlearnedTip)
  and TOOLTIP.lineObjects[#expectedUnlearnedTip].fontObject == nil,
  textLinesDiff(TOOLTIP.lines, expectedUnlearnedTip))
hover(poolCell("ghostly_strike"), false)

click(areaRow("area_2"))
skillArea.skills = {
  { skill = "strike", mode = "ready" },
  { skill = "ghostly_strike", mode = "cooldown" },
  { skill = "riposte", mode = "ready" },
}
C.Refresh()
NS.EditMode.ApplyLayout(NS.GetActiveLayoutName())
check("未学会：已配置的未学会关联仍显示在显示区，数据和原位置不丢",
  #skillArea.skills == 3 and #UI.shownTiles == 3
  and UI.shownTiles[1]._index == 1 and UI.shownTiles[2]._index == 2
  and UI.shownTiles[3]._index == 3
  and UI.shownTiles[1]._skillId == "strike"
  and UI.shownTiles[2]._skillId == "ghostly_strike"
  and UI.shownTiles[3]._skillId == "riposte")
local ghostShown = modeTile(UI.shownTiles, "ghostly_strike", "cooldown")
local strikeShown = modeTile(UI.shownTiles, "strike", "ready")
check("未学会：显示区里未学会图标灰显、已学会正常",
  ghostShown ~= nil and ghostShown._learned == false and ghostShown._icon.desaturated == true
  and strikeShown ~= nil and strikeShown._learned == true and strikeShown._icon.desaturated == false,
  tostring(ghostShown and ghostShown._learned) .. "/" .. tostring(ghostShown and ghostShown._icon.desaturated)
    .. "/" .. tostring(strikeShown and strikeShown._learned) .. "/" .. tostring(strikeShown and strikeShown._icon.desaturated))
local ghostConfigPreview = E.GetProxy("area_2").preview
check("未学会：配置窗口预览不显示未学会图标（与 CDM 同规则），只留已学会的 2 枚",
  ghostConfigPreview ~= nil and #(ghostConfigPreview.textures or {}) == 2
  and ghostConfigPreview.textures[1].texture == NS.GetSkillTexture(NS.GetSkill("strike"))
  and ghostConfigPreview.textures[2].texture == NS.GetSkillTexture(NS.GetSkill("riposte")),
  tostring(ghostConfigPreview and #(ghostConfigPreview.textures or {})))
local badHidden = false
for _, tile in ipairs(UI.hiddenTiles) do
  if (tile._skillId == "strike" and tile._mode == "ready")
      or (tile._skillId == "riposte" and tile._mode == "ready")
      or (tile._skillId == "ghostly_strike" and tile._mode == "cooldown") then
    badHidden = true
  end
end
local ghostReadyHidden = modeTile(UI.hiddenTiles, "ghostly_strike", "ready")
check("未学会：不显示区也列出未配置的未学会技能方式并灰显",
  not badHidden
  and ghostReadyHidden ~= nil and ghostReadyHidden._learned == false
  and ghostReadyHidden._icon.desaturated == true
  and modeTile(UI.hiddenTiles, "kidney_shot", "cooldown") ~= nil)
check("未学会：运行时技能判定仍不通过", NS.IsSkillModeVisible(NS.GetSkill("ghostly_strike"), "cooldown",
  NS.GetSkill("ghostly_strike").modes.cooldown) == false)

skillArea.skills[#skillArea.skills + 1] = { skill = "missing_skill", mode = "ready" }
C.Refresh()
check("未学会：真正失效的旧关联仍以「失效」入口逐项显示",
  #UI.shownTiles == 4 and UI.shownTiles[4]._usable == false
  and UI.shownTiles[4]._caption:GetText() == "失效"
  and UI.shownTiles[4]._index == 4)
dragTo(UI.shownTiles[4], UI.hiddenHeader)
check("未学会：失效关联仍可拖出，未学会关联数据依旧保留",
  #skillArea.skills == 3 and skillArea.skills[2].skill == "ghostly_strike")

dragTo(UI.shownTiles[2], UI.hiddenHeader)
check("未学会：已配置的未学会项可拖回不显示区，暂从显示配置移除",
  #skillArea.skills == 2
  and skillArea.skills[1].skill == "strike" and skillArea.skills[2].skill == "riposte"
  and modeTile(UI.hiddenTiles, "ghostly_strike", "cooldown") ~= nil)
dragTo(modeTile(UI.hiddenTiles, "ghostly_strike", "cooldown"), UI.displayHeader)
check("未学会：未学会技能也能从「不显示」拖入「显示」区",
  #skillArea.skills == 3 and skillArea.skills[3].skill == "ghostly_strike"
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown") ~= nil
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._icon.desaturated == true)

local premedTile = modeTile(UI.hiddenTiles, "premeditation", "ready")
dragTo(premedTile, UI.shownTiles[1], 5)
check("未学会：从不显示插到可见项之前仍用真实 _index，未学会旧项保留",
  #skillArea.skills == 4 and skillArea.skills[1].skill == "premeditation"
  and skillArea.skills[4].skill == "ghostly_strike"
  and #UI.shownTiles == 4 and UI.shownTiles[1]._index == 1 and UI.shownTiles[4]._index == 4)

dragTo(UI.shownTiles[4], UI.shownTiles[1], 5)
check("未学会：显示区内排序也包括未学会项，按真实索引移动",
  #skillArea.skills == 4 and skillArea.skills[1].skill == "ghostly_strike"
  and UI.shownTiles[1]._skillId == "ghostly_strike" and UI.shownTiles[1]._index == 1
  and UI.shownTiles[1]._learned == false and UI.shownTiles[1]._icon.desaturated == true)

setSkillLearned("ghostly_strike", true)
fire("TRAIT_CONFIG_UPDATED")
check("未学会：窗口开着重新学会，TRAIT_CONFIG_UPDATED 后原位恢复彩色",
  C.view == "area" and #UI.shownTiles == 4
  and #skillArea.skills == 4
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown") ~= nil
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._index == 1
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._icon.desaturated == false
  and #NS.EditMode.GetProxy("area_2").preview.textures == 3)
setSkillLearned("ghostly_strike", false)
fire("PLAYER_TALENT_UPDATE")
check("未学会：PLAYER_TALENT_UPDATE 后未学会项留在显示区并灰显",
  #UI.shownTiles == 4 and modeTile(UI.shownTiles, "ghostly_strike", "cooldown") ~= nil
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._icon.desaturated == true
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._learned == false
  and #skillArea.skills == 4
  and #NS.EditMode.GetProxy("area_2").preview.textures == 3)
setSkillLearned("ghostly_strike", true)
fire("SPELLS_CHANGED")
check("未学会：重新学会并经 SPELLS_CHANGED 刷新后四条关联都恢复彩色",
  #UI.shownTiles == 4
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._index == 1
  and modeTile(UI.shownTiles, "ghostly_strike", "cooldown")._icon.desaturated == false
  and #NS.EditMode.GetProxy("area_2").preview.textures == 3)
click(UI.homeTab)
check("未学会：重新学会后技能池图标恢复颜色",
  C.view == "pool" and poolCell("ghostly_strike").textures[1].desaturated == false)
hover(poolCell("ghostly_strike"), true)
check("未学会：已学会 Tooltip 不再带「未学会」行",
  textLinesEqual(TOOLTIP.lines, expectedPoolLines("ghostly_strike")),
  textLinesDiff(TOOLTIP.lines, expectedPoolLines("ghostly_strike")))
hover(poolCell("ghostly_strike"), false)

-- 毒针是奇袭天赋，是否能学会只看天赋点数；法术书里查不到它的 ID 不代表未学会。
LEARNED[1329328] = false
TRAIT_RANKS[105712] = 0
fire("SPELLS_CHANGED")
check("毒针：天赋未点时技能池置灰", C.view == "pool" and poolCell("poison_needle") ~= nil
  and poolCell("poison_needle").textures[1].desaturated == true)
hover(poolCell("poison_needle"), true)
local expectedPoisonUnlearnedTip = expectedPoolLines("poison_needle")
expectedPoisonUnlearnedTip[#expectedPoisonUnlearnedTip + 1] = "未学会（可配置，当前不会在战斗中显示）"
check("毒针：天赋未点时 Tooltip 提示未学会",
  textLinesEqual(TOOLTIP.lines, expectedPoisonUnlearnedTip),
  textLinesDiff(TOOLTIP.lines, expectedPoisonUnlearnedTip))
hover(poolCell("poison_needle"), false)
TRAIT_RANKS[105712] = 1
fire("TRAIT_CONFIG_UPDATED")
check("毒针：天赋 1 点后法术书未学也恢复彩色", C.view == "pool"
  and poolCell("poison_needle") ~= nil and poolCell("poison_needle").textures[1].desaturated == false)
hover(poolCell("poison_needle"), true)
check("毒针：天赋 1 点后 Tooltip 不再提示未学会",
  textLinesEqual(TOOLTIP.lines, expectedPoolLines("poison_needle")),
  textLinesDiff(TOOLTIP.lines, expectedPoolLines("poison_needle")))
hover(poolCell("poison_needle"), false)
TRAIT_RANKS[105712] = 0
fire("TRAIT_CONFIG_UPDATED")
check("毒针：取消天赋后又变回未学会",
  poolCell("poison_needle") ~= nil and poolCell("poison_needle").textures[1].desaturated == true)
TRAIT_RANKS[105712] = 1
fire("TRAIT_CONFIG_UPDATED")
check("毒针：重新点出天赋后恢复已学会",
  poolCell("poison_needle") ~= nil and poolCell("poison_needle").textures[1].desaturated == false)

-- 12. 配置窗口：复用编辑模式预览（只读）、选中高亮、技能同步；预览不补位。
C.Open()
local E = NS.EditMode
local activeLayoutName = NS.GetActiveLayoutName()
local skillCfg = NS.GetAreaLayout(activeLayoutName, "area_2", true)
skillCfg.hidden = nil
skillCfg.maxCount = 5
skillCfg.align = "left"
skillCfg.iconSize = nil
skillCfg.spacing = nil
local trackCfg = NS.GetAreaLayout(activeLayoutName, "area_1", true)
trackCfg.hidden = nil
local area2 = assert(NS.Areas.Find("area_2"))
local area1 = assert(NS.Areas.Find("area_1"))
E.currentLayout = activeLayoutName
E.ApplyLayout(activeLayoutName)
-- 非战斗状态：运行时不一定有可见图标，但配置预览必须照常显示配置内容。
IN_COMBAT, CD_READY, CAN_ATTACK = false, false, true
NS.RefreshDisplay()
local p1, p2 = E.GetProxy("area_1"), E.GetProxy("area_2")
local trackFrame = containerFor("area_1")
check("预览：打开配置窗口进入只读预览态（非编辑模式）",
  C.frame:IsShown() and E.configPreviewOpen == true and E.editing == false)
check("预览：非战斗状态仍显示非隐藏区域的编辑模式预览",
  p2 and p2.preview and p2.preview:IsShown()
  and p1 and p1.preview and p1.preview:IsShown())
check("预览：内容来自己配置技能，不依赖运行时可见状态",
  #area2.skills == 4 and #p2.preview.textures == 4
  and p2.preview.textures[1].texture == NS.GetSkillTexture(NS.GetSkill(area2.skills[1].skill)))
check("预览：配置窗口复用编辑模式预览框体，运行时区域已隐藏",
  p2.preview == E.GetProxy("area_2").preview
  and trackFrame ~= nil and trackFrame:IsShown() == false)
check("预览：只读，不显示 LibEditMode 的选中/拖动框，也不给代理加鼠标脚本",
  E.library.frameSelections[p2] and E.library.frameSelections[p2]:IsShown() == false
  and p2.movable ~= true and p2.mouseEnabled == nil
  and next(p2.scripts or {}) == nil)

check("预览：已配置图标数少于 maxCount 时只画全部配置图标，不补位",
  (function()
    skillCfg.maxCount = 10
    E.ApplyLayout(activeLayoutName)
    return #p2.preview.textures == #area2.skills
      and p2.size[1] == #area2.skills * 50 + (#area2.skills - 1) * 6
  end)())
check("预览：配置图标数大于 maxCount 时截断到 maxCount",
  (function()
    skillCfg.maxCount = 2
    E.ApplyLayout(activeLayoutName)
    return #p2.preview.textures == 2 and p2.size[1] == 2 * 50 + 6
  end)())
check("预览：存档 maxCount 缺省时按默认值 5，配置 4 条仍全部显示",
  (function()
    skillCfg.maxCount = nil
    E.ApplyLayout(activeLayoutName)
    return NS.GetAreaDisplay(activeLayoutName, "area_2").maxCount == 5
      and #p2.preview.textures == #area2.skills
  end)())

click(areaRow("area_2"))
local highlightFrame = NS.configHighlightFrame
check("高亮：选中区域时描边锚在只读预览代理（不是运行时框体）",
  highlightFrame and highlightFrame:IsShown()
  and NS.configHighlightAreaId == "area_2"
  and highlightFrame.lastPoint and highlightFrame.lastPoint.point == "BOTTOMRIGHT"
  and highlightFrame.lastPoint.relativeTo == p2)
check("高亮：沿用编辑模式同款九宫格高亮图集，只读且不接收鼠标脚本",
  highlightFrame.template == "DisableUntrustedLayoutScriptsTemplate"
  and highlightFrame._nineSliceKit == "editmode-actionbar-highlight"
  and highlightFrame._nineSliceLayout
  and highlightFrame._nineSliceLayout.TopLeftCorner
  and highlightFrame._nineSliceLayout.Center
  and highlightFrame.mouseEnabled == nil
  and next(highlightFrame.scripts or {}) == nil)

-- 右键：显示区图标弹出原生 CDM 样式上下文菜单，分配到不显示等同于拖回不显示。
local tileForMenu = assert(modeTile(UI.shownTiles, "premeditation", "ready"))
local menuCountBefore = #MENU_OPENED
local tileMouseUp = assert(tileForMenu:GetScript("OnMouseUp"))
tileMouseUp(tileForMenu, "RightButton", true)
check("右键：显示区技能图标菜单保留「分配到不显示」并增加「音效」入口",
  #MENU_OPENED == menuCountBefore + 1
  and MENU_OPENED[#MENU_OPENED].owner == tileForMenu
  and #MENU_OPENED[#MENU_OPENED].root.buttons == 2
  and MENU_OPENED[#MENU_OPENED].root.buttons[1].text == "分配到不显示"
  and MENU_OPENED[#MENU_OPENED].root.buttons[2].text == "音效")
local hiddenTileForMenu = assert(modeTile(UI.hiddenTiles, "kidney_shot", "cooldown"))
local menuCountBeforeHidden = #MENU_OPENED
hiddenTileForMenu:GetScript("OnMouseUp")(hiddenTileForMenu, "RightButton", true)
check("右键：不显示区图标打开原生菜单，仅含「分配到显示」一项",
  #MENU_OPENED == menuCountBeforeHidden + 1
  and MENU_OPENED[#MENU_OPENED].owner == hiddenTileForMenu
  and #MENU_OPENED[#MENU_OPENED].root.buttons == 1
  and MENU_OPENED[#MENU_OPENED].root.buttons[1].text == "分配到显示")
local skillsBeforeMenuRemove = #area2.skills
MENU_OPENED[menuCountBefore + 1].root.buttons[1].callback()
advance(0)
check("右键：分配到不显示立即移除关联并刷新界面与预览",
  #area2.skills == skillsBeforeMenuRemove - 1
  and modeTile(UI.shownTiles, "premeditation", "ready") == nil
  and modeTile(UI.hiddenTiles, "premeditation", "ready") ~= nil
  and #p2.preview.textures == #area2.skills)
local hiddenPremedTile = assert(modeTile(UI.hiddenTiles, "premeditation", "ready"))
local hiddenAddMenuIndex = #MENU_OPENED + 1
hiddenPremedTile:GetScript("OnMouseUp")(hiddenPremedTile, "RightButton", true)
check("右键：不显示区图标的菜单同样只有一个「分配到显示」",
  #MENU_OPENED == hiddenAddMenuIndex
  and MENU_OPENED[hiddenAddMenuIndex].root.buttons[1].text == "分配到显示")
MENU_OPENED[hiddenAddMenuIndex].root.buttons[1].callback()
advance(0)
check("右键：分配到显示追加到显示区末尾并立即刷新界面与预览",
  #area2.skills == skillsBeforeMenuRemove
  and area2.skills[#area2.skills].skill == "premeditation"
  and modeTile(UI.shownTiles, "premeditation", "ready") ~= nil
  and UI.shownTiles[#UI.shownTiles]._skillId == "premeditation"
  and modeTile(UI.hiddenTiles, "premeditation", "ready") == nil
  and #p2.preview.textures == #area2.skills)

-- 空区域：预览不画图标，代理仍保留最小 1 枚宽占位；配置窗口选中时照常描边。
click(areaRow("area_1"))
check("高亮：选中 0 个配置图标的空区域也给空代理描边",
  #area1.skills == 0 and #(p1.preview.textures or {}) == 0 and p1.preview:IsShown()
  and p1.size[1] == 50
  and highlightFrame:IsShown() and highlightFrame.lastPoint.relativeTo == p1)

-- 布局隐藏的区域既不显示预览也不点亮；取消隐藏后恢复。
NS.SetAreaHidden("area_1", true)
advance(0)
check("预览：被布局隐藏的区域不显示预览、不高亮",
  p1.preview:IsShown() == false and highlightFrame:IsShown() == false)
NS.SetAreaHidden("area_1", false)
advance(0)
check("预览：取消隐藏后预览与选中高亮恢复",
  p1.preview:IsShown() == true and highlightFrame:IsShown() == true
  and highlightFrame.lastPoint.relativeTo == p1)

-- 配置窗口里调整技能关联：预览立即重建并保持只读/高亮。
click(areaRow("area_2"))
local oldPreview = p2.preview
local beforeSkillCount = #area2.skills
local removed = area2.skills[1]
dragTo(UI.shownTiles[1], UI.hiddenHeader)
check("预览：配置窗口移除技能后立即重建预览并减少图标",
  #area2.skills == beforeSkillCount - 1
  and p2.preview ~= oldPreview and oldPreview:IsShown() == false and oldPreview.parent == nil
  and #p2.preview.textures == beforeSkillCount - 1 and p2.preview:IsShown()
  and highlightFrame:IsShown() and highlightFrame.lastPoint.relativeTo == p2)
dragTo(modeTile(UI.hiddenTiles, removed.skill, removed.mode), UI.displayHeader)
check("预览：配置窗口加回技能后预览立即恢复对应图标",
  #area2.skills == beforeSkillCount
  and #p2.preview.textures == beforeSkillCount and p2.preview:IsShown()
  and highlightFrame:IsShown() and highlightFrame.lastPoint.relativeTo == p2)

click(UI.homeTab)
check("高亮：选回技能池后清除", NS.configHighlightAreaId == nil and not highlightFrame:IsShown())

C.Close()
advance(0)
check("预览：关闭配置窗口后隐藏只读预览并清除高亮",
  E.configPreviewOpen == false and not p2.preview:IsShown()
  and NS.configHighlightAreaId == nil and not highlightFrame:IsShown())
check("预览：关闭配置窗口后运行时区域恢复显示", trackFrame:IsShown() == true)

C.Open()
click(areaRow("area_2"))
check("预览：重开配置窗口后只读预览与高亮恢复", p2.preview:IsShown() and highlightFrame:IsShown())
fireLibCallback("enter")
check("预览：进入编辑模式关闭配置窗口，预览交回可拖的编辑模式",
  not C.frame:IsShown() and E.configPreviewOpen == false
  and E.editing == true and p2.preview:IsShown() and NS.configHighlightAreaId == nil
  and highlightFrame:IsShown() == false)
E.OnExit()
advance(0.1)

-- 13. 不显示区为空时的 CDM 空槽位。
local savedArea2Skills = {}
for i, assoc in ipairs(area2.skills) do
  savedArea2Skills[i] = { skill = assoc.skill, mode = assoc.mode }
end
C.Open()
area2.skills = {}
for _, option in ipairs(NS.Areas.EligibleOptions("skill")) do
  area2.skills[#area2.skills + 1] = { skill = option.skill.id, mode = option.mode }
end
click(areaRow("area_2"))
check("界面：不显示区为空时也放一个 CDM 同款空槽位",
  #UI.hiddenTiles == 0 and UI.hiddenEmptySlot ~= nil
  and UI.hiddenEmptySlot._empty == true and UI.hiddenEmptySlot._icon.atlas == "cdm-empty"
  and UI.displayEmptySlot == nil and #UI.shownTiles > 0)
area2.skills = savedArea2Skills
E.ApplyLayout(activeLayoutName)
C.Refresh()
check("界面：不显示区恢复可选技能后空槽位消失",
  #UI.hiddenTiles > 0 and UI.hiddenEmptySlot == nil)
C.Close()

-- 14. 技能池分组顺序：从当前激活天赋配置的组信息与节点 groupIDs 统计点数，按点数倒序；
--     同分按 API orderIndex（奇袭→战斗→敏锐）。顺序重算只接 PLAYER_ENTERING_WORLD 和 PLAYER_TALENT_UPDATE。
local function poolGroupOrderText()
  local names = {}
  for i, groupId in ipairs(UI.poolGroupOrder or {}) do
    if groupId == GROUP_GENERAL then names[i] = "general"
    elseif groupId == GROUP_ASSASSINATION then names[i] = "assassination"
    elseif groupId == GROUP_COMBAT then names[i] = "combat"
    elseif groupId == GROUP_SUBTLETY then names[i] = "subtlety"
    else names[i] = tostring(groupId) end
  end
  return table.concat(names, ",")
end

ResetTalentGroupPoints()
C.RefreshTalentGroupOrder()
C.Open()
check("天赋排序：全 0 点时按 API 原始顺序排 通用→奇袭→战斗→敏锐",
  poolGroupOrderText() == "general,assassination,combat,subtlety")
check("天赋排序：标题文案来自 API displayName，通用固定第一",
  UI.poolHeaders[GROUP_ASSASSINATION].headerText == "奇袭"
  and UI.poolHeaders[GROUP_COMBAT].headerText == "战斗"
  and UI.poolHeaders[GROUP_SUBTLETY].headerText == "敏锐"
  and UI.poolHeaders[GROUP_GENERAL].headerText == "通用"
  and UI.poolGroupOrder[1] == GROUP_GENERAL)

SetTalentGroupPoints(GROUP_COMBAT, 16)
SetTalentGroupPoints(GROUP_SUBTLETY, 31)
C.Refresh()
check("天赋排序：打开窗口和普通 Refresh 不重算点数（仍用旧缓存顺序）",
  poolGroupOrderText() == "general,assassination,combat,subtlety")

fire("TRAIT_CONFIG_UPDATED")
advance(0)
fire("ACTIVE_COMBAT_CONFIG_CHANGED")
advance(0)
check("天赋排序：TRAIT_CONFIG_UPDATED / ACTIVE_COMBAT_CONFIG_CHANGED 不再触发顺序重算",
  poolGroupOrderText() == "general,assassination,combat,subtlety")
fire("PLAYER_TALENT_UPDATE")
advance(0)
check("天赋排序：PLAYER_TALENT_UPDATE 后按投入点数倒序重排为 通用→敏锐→战斗→奇袭",
  poolGroupOrderText() == "general,subtlety,combat,assassination")

local talentSpacerBefore = UI.poolHeaderSpace
UI.rightScroll:SetVerticalScroll(40)
local realRefreshTalentOrder = C.RefreshTalentGroupOrder
local talentOrderCalls = 0
C.RefreshTalentGroupOrder = function(...)
  talentOrderCalls = talentOrderCalls + 1
  return realRefreshTalentOrder(...)
end
fire("PLAYER_TALENT_UPDATE")
fire("PLAYER_TALENT_UPDATE")
fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_TALENT_UPDATE")
fire("TRAIT_CONFIG_UPDATED")
fire("ACTIVE_COMBAT_CONFIG_CHANGED")
fire("SPELLS_CHANGED")
advance(0)
C.RefreshTalentGroupOrder = realRefreshTalentOrder
check("天赋排序：同帧 PLAYER_TALENT_UPDATE / PLAYER_ENTERING_WORLD 合并重算一次；顺序没变不重建界面、滚动位置保留",
  talentOrderCalls == 1 and UI.poolHeaderSpace == talentSpacerBefore
  and UI.rightScroll:GetVerticalScroll() == 40)

SetTalentGroupPoints(GROUP_SUBTLETY, 0)
SetTalentGroupPoints(GROUP_ASSASSINATION, 10)
SetTalentGroupPoints(GROUP_COMBAT, 20)
fire("TRAIT_CONFIG_UPDATED")
advance(0)
fire("ACTIVE_COMBAT_CONFIG_CHANGED")
advance(0)
fire("SPELLS_CHANGED")
advance(0)
check("天赋排序：其余天赋/技能事件不触发顺序重算，仍用旧缓存",
  poolGroupOrderText() == "general,subtlety,combat,assassination")
fire("PLAYER_TALENT_UPDATE")
advance(0)
check("天赋排序：PLAYER_TALENT_UPDATE 后按新点数重排 通用→战斗→奇袭→敏锐",
  poolGroupOrderText() == "general,combat,assassination,subtlety")

SetTalentGroupPoints(GROUP_ASSASSINATION, 10)
SetTalentGroupPoints(GROUP_COMBAT, 10)
SetTalentGroupPoints(GROUP_SUBTLETY, 10)
fire("PLAYER_TALENT_UPDATE")
advance(0)
check("天赋排序：三块同分时按 API orderIndex 奇袭→战斗→敏锐",
  poolGroupOrderText() == "general,assassination,combat,subtlety")

local tieOrder = poolGroupOrderText()
local realGetGroupDisplayInfo = C_Traits.GetGroupDisplayInfoByTreeID
C_Traits.GetGroupDisplayInfoByTreeID = function() return nil end
local failedChange = C.RefreshTalentGroupOrder()
C_Traits.GetGroupDisplayInfoByTreeID = realGetGroupDisplayInfo
check("天赋排序：组信息 API 读不到时返回 false、保留旧排序",
  failedChange == false and poolGroupOrderText() == tieOrder)
local realGetNodeInfo = C_Traits.GetNodeInfo
C_Traits.GetNodeInfo = function() error("blocked") end
failedChange = C.RefreshTalentGroupOrder()
C_Traits.GetNodeInfo = realGetNodeInfo
check("天赋排序：节点 API 报错时返回 false、保留旧排序",
  failedChange == false and poolGroupOrderText() == tieOrder)

SetTalentGroupPoints(GROUP_ASSASSINATION, 0)
SetTalentGroupPoints(GROUP_COMBAT, 0)
SetTalentGroupPoints(GROUP_SUBTLETY, 31)
fire("SPELLS_CHANGED")
advance(0)
check("天赋排序：SPELLS_CHANGED 不重算顺序，仍为同分时的奇袭→战斗→敏锐顺序",
  poolGroupOrderText() == "general,assassination,combat,subtlety")

C.Close()
fire("PLAYER_TALENT_UPDATE")
advance(0)
C.Open()
check("天赋排序：窗口关闭时 PLAYER_TALENT_UPDATE 只更新缓存，重开直接显示新顺序",
  poolGroupOrderText() == "general,subtlety,assassination,combat", poolGroupOrderText())

C.Close()
ResetTalentGroupPoints()
C.RefreshTalentGroupOrder()

-- 关闭配置窗口的“已保存”提示（照原生 CDM 的 UIErrorsFrame:AddExternalWarningMessage）。
do
  local function resetNoticeWindow()
    C.Close()
    advance(0)
    E.editing, E.configPreviewOpen = false, false
    E.staged, E.dirty, E.savedDuringExit = {}, false, false
    DingCharacterDB = {
      nextAreaId = 2,
      areas = { { id = "area_1", type = "skill", name = "提醒", skills = {} } },
      areaLayout = { test = {} },
      activeScheme = "默认", otherSchemes = {},
    }
    NS.GetCharacterDB()
    C.Close()
    MENU_OPENED = {}
    UI_ERROR_MESSAGES = {}
    advance(0)
  end

  resetNoticeWindow()
  C.Open()
  C.view, C.selectedAreaId = "area", "area_1"
  C.Refresh()
  assignGeometry()
  dragTo(UI.hiddenTiles[1], UI.displayHeader)
  check("已保存提示：改动后关闭配置窗口前标记为本次有变化", C.changed == true)
  C.Close()
  check("已保存提示：改动后关闭配置窗口，用原生 UIErrorsFrame 系统提示显示一次「Ding 配置已保存」",
    #UI_ERROR_MESSAGES == 1 and UI_ERROR_MESSAGES[1] == "Ding 配置已保存")
  C.Open()
  C.Close()
  check("已保存提示：提示后标记清零，重开未改动关闭不再提示", #UI_ERROR_MESSAGES == 1)

  resetNoticeWindow()
  C.Open()
  C.Close()
  check("已保存提示：打开后未改动直接关闭不提示", #UI_ERROR_MESSAGES == 0)

  resetNoticeWindow()
  C.Open()
  C.view, C.selectedAreaId = "area", "area_1"
  C.Refresh()
  click(UI.plusTab)
  click(UI.modalCancel)
  C.Close()
  check("已保存提示：打开并取消新建弹窗不算配置变化", #UI_ERROR_MESSAGES == 0)

  resetNoticeWindow()
  C.Open()
  C.view, C.selectedAreaId = "area", "area_1"
  C.Refresh()
  assignGeometry()
  dragTo(UI.hiddenTiles[1], UI.displayHeader)
  C.frame:Hide()
  C.frame:GetScript("OnHide")(C.frame)
  check("已保存提示：Esc/直接隐藏窗口走的 OnHide 路径同样提示并清零",
    #UI_ERROR_MESSAGES == 1 and UI_ERROR_MESSAGES[1] == "Ding 配置已保存" and C.changed == false)

  resetNoticeWindow()
  NS.GetCharacterDB().otherSchemes["另一个"] = { areas = {}, areaLayout = {}, sounds = {}, nextAreaId = 1 }
  C.Open()
  C.ApplySchemeSwitch("另一个")
  C.Close()
  check("已保存提示：只切换方案不算配置变化，关闭不提示",
    NS.GetCharacterDB().activeScheme == "另一个" and #UI_ERROR_MESSAGES == 0)

  resetNoticeWindow()
  NS.GetCharacterDB().areas[1].skills = { { skill = "strike", mode = "ready" } }
  C.Open()
  C.view, C.selectedAreaId = "area", "area_1"
  C.Refresh()
  MENU_OPENED = {}
  local soundTile = assert(modeTile(UI.shownTiles, "strike", "ready"))
  soundTile:GetScript("OnMouseUp")(soundTile, "RightButton", true)
  local soundMenu = MENU_OPENED[#MENU_OPENED].root.buttons[2]
  soundMenu.radios[2].setSelected()
  advance(0.1)
  C.Close()
  check("已保存提示：选择音效算配置变化，关闭时提示",
    NS.Sound.Get("strike", "ready") == "01_ding" and #UI_ERROR_MESSAGES == 1
    and UI_ERROR_MESSAGES[1] == "Ding 配置已保存")

  resetNoticeWindow()
  NS.GetCharacterDB().areas[1].skills = { { skill = "strike", mode = "ready" } }
  NS.Sound.Set("strike", "ready", "01_ding")
  C.Open()
  C.view, C.selectedAreaId = "area", "area_1"
  C.Refresh()
  MENU_OPENED = {}
  soundTile = assert(modeTile(UI.shownTiles, "strike", "ready"))
  soundTile:GetScript("OnMouseUp")(soundTile, "RightButton", true)
  soundMenu = MENU_OPENED[#MENU_OPENED].root.buttons[2]
  soundMenu.radios[2].setSelected()
  advance(0.1)
  C.Close()
  check("已保存提示：再次选择当前已有音效不算变化，不提示", #UI_ERROR_MESSAGES == 0)

  resetNoticeWindow()
  C.Open()
  click(UI.plusTab)
  UI.modalNameBox:SetText("新提醒")
  click(UI.modalConfirm)
  check("已保存提示：新建区域算配置变化", #NS.Areas.List() == 2 and C.changed == true)
  C.Close()
  check("已保存提示：新建区域后关闭提示",
    #UI_ERROR_MESSAGES == 1 and UI_ERROR_MESSAGES[1] == "Ding 配置已保存")

  resetNoticeWindow()
  C.Open()
  C.view, C.selectedAreaId = "area", "area_1"
  C.Refresh()
  clickRename("area_1")
  UI.modalNameBox:SetText("提醒")
  click(UI.modalConfirm)
  C.Close()
  check("已保存提示：区域改名保存为原名不算变化，不提示", #UI_ERROR_MESSAGES == 0)

  resetNoticeWindow()
  C.Open()
  C.OpenSchemeCopyDialog("默认")
  UI.modalNameBox:SetText("副本")
  click(UI.modalConfirm)
  check("方案复制弹窗：保存成功后把副本设为当前方案", NS.Schemes.Exists("副本")
    and NS.Schemes.GetActiveName() == "副本" and C.dialog == nil)
  C.Close()
  check("已保存提示：复制方案成功后关闭提示",
    NS.Schemes.Exists("副本") and NS.Schemes.GetActiveName() == "副本"
    and #UI_ERROR_MESSAGES == 1
    and UI_ERROR_MESSAGES[1] == "Ding 配置已保存")

  C.Open()
  C.OpenSchemeCopyDialog("默认")
  UI.modalNameBox:SetText("默认")
  click(UI.modalConfirm)
  check("方案复制弹窗：重名失败不切换当前方案",
    NS.Schemes.GetActiveName() == "副本" and C.dialog and C.dialog.error == "已经有同名方案。"
    and #UI_ERROR_MESSAGES == 1)
  C.Close()
  check("方案复制弹窗：重名失败后关闭窗口不增加已保存提示", #UI_ERROR_MESSAGES == 1)

  C.Close()
  DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
  NS.GetCharacterDB()
  UI_ERROR_MESSAGES = {}
  advance(0)
end

-- 15. 区域数量上限 8：数据入口、导入校验、＋ 标签置灰与 tooltip。
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
NS.GetCharacterDB()
E.editing = false
local _limitNames = { "一", "二", "三", "四", "五", "六", "七", "八", "九" }
check("区域上限：常量 MAX_AREAS=8", NS.Areas.MAX_AREAS == 8)
for i = 1, 8 do
  local area, err = NS.Areas.Create(_limitNames[i], "skill")
  check("区域上限：第 " .. i .. " 个仍可创建", area ~= nil and err == nil)
end
local _ninth, _ninthErr = NS.Areas.Create(_limitNames[9], "skill")
check("区域上限：第 9 个创建被拒绝并返回「最多 8 个区域。」",
  _ninth == nil and _ninthErr == "最多 8 个区域。" and #NS.Areas.List() == 8)
local _importAreas = {}
for i = 1, 9 do
  _importAreas[i] = { id = "area_" .. i, type = "skill", name = _limitNames[i], skills = {} }
end
local _importOk, _importErr = NS.Transfer.NormalizeImport({ name = "超限方案", areas = _importAreas })
check("区域上限：导入超过 8 个区域整单拒绝且不截断",
  _importOk == nil and _importErr == "最多 8 个区域。")
C.Open()
check("区域上限：8 个区域时右侧有首页 + 8 个区域标签 + 置灰的＋标签",
  #UI.areaTabs == 8 and #UI.tabs == 10 and UI.plusTab.mouseClickEnabled == false
  and UI.plusTab._dingDisabled == true and UI.plusTab._customOnMouseUp == nil
  and UI.plusTab.tooltipText == "最多 8 个区域。"
  and UI.plusTab.Icon.alpha == 0.5 and UI.plusTab.Icon.desaturated == true)
check("区域上限：8 个标签字标都在", #C.tabGlyphTexts == 8
  and table.concat(C.tabGlyphTexts, "") == "一二三四五六七八")
local _plusClick = UI.plusTab:GetScript("OnClick")
if _plusClick then _plusClick(UI.plusTab) end
check("区域上限：置灰＋标签点击不会打开新建弹窗", C.dialog == nil)
NS.Areas.Delete("area_8")
C.Refresh()
check("区域上限：删掉一个后＋标签恢复可用、tooltip 变回新建区域",
  #UI.areaTabs == 7 and UI.plusTab._dingDisabled == nil and type(UI.plusTab._customOnMouseUp) == "function"
  and UI.plusTab.tooltipText == "新建区域")
click(UI.plusTab)
check("区域上限：恢复后点击＋可打开现有新建弹窗", C.dialog and C.dialog.kind == "create")
click(UI.modalCancel)
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()

C.Open()
C.collapsed["area_1"] = { show = true }
click(UI.plusTab)
UI.modalNameBox:SetText("排序")
chooseAreaType("skill")
click(UI.modalConfirm)
local collapsedHintArea = NS.Areas.Find("area_1")
check("引导：新建技能区域时即使显示区已折叠且无图标也弹排序 HelpTip",
  collapsedHintArea and collapsedHintArea.type == "skill"
  and C.collapsed["area_1"] and C.collapsed["area_1"].show == true
  and UI.displayHeader.collapsed == true
  and HELPTIPS.active[C.frame] ~= nil
  and HELPTIPS.active[C.frame].info.text == "左右拖动图标可调整顺序：最左侧优先级最高，越往右优先级越低；超出显示数量上限时，只显示靠前的图标"
  and HELPTIPS.lastRelative == UI.displayHeader)
HELPTIPS.active[C.frame] = nil
C.Refresh()
check("引导：排序 HelpTip 关闭后刷新不重复，折叠状态保持",
  HELPTIPS.active[C.frame] == nil and UI.displayHeader.collapsed == true)
click(UI.plusTab)
UI.modalNameBox:SetText("再次排序")
chooseAreaType("skill")
click(UI.modalConfirm)
check("引导：每次新建技能区域都会重新弹排序 HelpTip",
  NS.Areas.Find("area_2") ~= nil and HELPTIPS.active[C.frame] ~= nil
  and HELPTIPS.lastRelative == UI.displayHeader)
C.Close()
C.collapsed = {}
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()
advance(0)

-- 16. 右侧区域标签字标：取名称第一个字符（字母/数字/-/_ 与汉字一视同仁），不再按类型图标兜底。
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
NS.GetCharacterDB()
E.editing = false
local _glyphCases = {
  { name = "asdas", areaType = "skill", glyph = "a" },
  { name = "Raid1", areaType = "skill", glyph = "R" },
  { name = "1号", areaType = "track", glyph = "1" },
  { name = "a重", areaType = "target", glyph = "a" },
  { name = "-abc", areaType = "skill", glyph = "-" },
  { name = "_a", areaType = "skill", glyph = "_" },
  { name = "重要", areaType = "skill", glyph = "重" },
}
for i, case in ipairs(_glyphCases) do
  local area, err = NS.Areas.Create(case.name, case.areaType)
  check("字标：区域「" .. case.name .. "」创建成功", area ~= nil and err == nil)
end
C.Open()
for i, case in ipairs(_glyphCases) do
  local area = NS.Areas.Find("area_" .. i)
  local tab = areaRow("area_" .. i)
  check("字标：「" .. case.name .. "」显示名称第一个字符「" .. case.glyph .. "」而不是区域类型图标",
    area and area.name == case.name
    and tab and tab._glyph and tab._glyph:GetText() == case.glyph
    and tab.Icon.shown == false and tab.Icon.atlas == nil
    and tab.tooltipText == case.name)
end
check("字标：字母/数字/符号/汉字名称的字标顺序与名称首字符一致",
  #C.tabGlyphTexts == #_glyphCases and table.concat(C.tabGlyphTexts, "") == "aR1a-_重")
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()
advance(0)
C.Open()
check("引导：区域数回到 0 时 HelpTip 再次出现",
  HELPTIPS.active[C.frame] ~= nil
  and HELPTIPS.active[C.frame].info.text == "新建区域后配置区域内监控，点击这里新建第一个区域")
local hintArea = NS.Areas.Create("引导测试", "skill")
C.Refresh()
check("引导：有区域时不显示 HelpTip", HELPTIPS.active[C.frame] == nil)
NS.Areas.Delete(hintArea.id)
C.Refresh()
check("引导：删掉最后一个区域后 HelpTip 再次出现", HELPTIPS.active[C.frame] ~= nil)
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()

-- 17. 原生编辑模式高级选项：只有当前方案有区域时才显示「Ding」标题和勾选块。
C.Close()
DingCharacterDB = {
  nextAreaId = 2,
  areas = { { id = "area_1", type = "skill", name = "已有", skills = {} } },
  areaLayout = { test = {} },
  activeScheme = "默认", otherSchemes = {},
}
NS.GetCharacterDB()
E.editing = false
local _layoutCalls = 0
EditModeManagerFrame.Layout = function() _layoutCalls = _layoutCalls + 1 end
E.OnSchemesChanged()
check("面板空方案：有区域时显示标题与勾选块",
  E.panelTitle and E.panelTitle:IsShown() and E.panelBlock and E.panelBlock:IsShown()
  and #E.panelChecks == 1)
local _emptyLayoutCalls = _layoutCalls
local _emptyOk = NS.Schemes.Create("空标题")
check("面板空方案：新建空方案后 Ding 标题和空勾选块都不显示",
  _emptyOk == true and NS.Schemes.GetActiveName() == "空标题" and #NS.Areas.List() == 0
  and E.panelTitle and not E.panelTitle:IsShown()
  and E.panelBlock and not E.panelBlock:IsShown()
  and #E.panelChecks == 0 and advContainer.DingTitle == E.panelTitle
  and advContainer.DingContainer == E.panelBlock and _layoutCalls > _emptyLayoutCalls,
  string.format("ok=%s active=%s n=%s title=%s block=%s checks=%s titleRef=%s blockRef=%s layout=%s/%s",
    tostring(_emptyOk), tostring(NS.Schemes.GetActiveName()), tostring(#NS.Areas.List()),
    tostring(E.panelTitle and E.panelTitle:IsShown()), tostring(E.panelBlock and E.panelBlock:IsShown()),
    tostring(E.panelChecks and #E.panelChecks), tostring(advContainer.DingTitle == E.panelTitle),
    tostring(advContainer.DingContainer == E.panelBlock), tostring(_emptyLayoutCalls), tostring(_layoutCalls)))
local _firstArea = assert(NS.Areas.Create("首个", "skill"))
check("面板空方案：添加第一个区域后标题与勾选块立即显示",
  E.panelTitle:IsShown() and E.panelBlock:IsShown()
  and #E.panelChecks == 1 and E.panelChecks[1].id == _firstArea.id)
NS.GetAreaLayout(NS.GetActiveLayoutName(), _firstArea.id, true).hidden = true
E.SyncPanel()
check("面板空方案：唯一区域被隐藏但仍在方案中，标题继续显示",
  E.panelTitle:IsShown() and E.panelBlock:IsShown() and #E.panelChecks == 1)
local _deleteOk = NS.Areas.Delete(_firstArea.id)
check("面板空方案：删到 0 个区域后标题与空勾选块再次隐藏",
  _deleteOk == true and #NS.Areas.List() == 0
  and not E.panelTitle:IsShown() and not E.panelBlock:IsShown() and #E.panelChecks == 0)
check("面板空方案：切回有区域的方案后标题与勾选块恢复显示",
  NS.Schemes.Switch("默认") == true and #NS.Areas.List() == 1
  and E.panelTitle:IsShown() and E.panelBlock:IsShown() and #E.panelChecks == 1)
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()
E.OnSchemesChanged()
advance(0)

do -- 18. 区域排序数据入口：A.MoveAreaTo 只改当前方案的 areas 顺序。
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
NS.GetCharacterDB()
E.editing = false
E.staged = {}
E.dirty = false
for _, name in ipairs({ "甲", "乙", "丙", "丁" }) do
  assert(NS.Areas.Create(name, "skill"))
end
local function sortedAreaIds()
  local ids = {}
  for i, area in ipairs(NS.Areas.List()) do ids[i] = area.id end
  return table.concat(ids, ",")
end
check("区域排序：初始为创建顺序", sortedAreaIds() == "area_1,area_2,area_3,area_4")
check("区域排序：后移一位",
  NS.Areas.MoveAreaTo("area_1", 2) == true and sortedAreaIds() == "area_2,area_1,area_3,area_4")
check("区域排序：前移到第一位",
  NS.Areas.MoveAreaTo("area_4", 1) == true and sortedAreaIds() == "area_4,area_2,area_1,area_3")
check("区域排序：targetIndex 超过上限按末位处理",
  NS.Areas.MoveAreaTo("area_4", 99) == true and sortedAreaIds() == "area_2,area_1,area_3,area_4", sortedAreaIds())
check("区域排序：targetIndex 小于 1 按首位处理",
  NS.Areas.MoveAreaTo("area_4", -5) == true and sortedAreaIds() == "area_4,area_2,area_1,area_3", sortedAreaIds())
check("区域排序：原位置不动成功且顺序不变",
  NS.Areas.MoveAreaTo("area_2", 2) == true and sortedAreaIds() == "area_4,area_2,area_1,area_3")
local _badMove, _badMoveErr = NS.Areas.MoveAreaTo("area_999", 1)
check("区域排序：未知 id 拒绝", _badMove == nil and _badMoveErr == "找不到这个区域。")
E.editing = true
local _editMove, _editMoveErr = NS.Areas.MoveAreaTo("area_4", 2)
E.editing = false
check("区域排序：编辑模式中拒绝修改",
  _editMove == nil and _editMoveErr == "请先退出编辑模式。" and sortedAreaIds() == "area_4,area_2,area_1,area_3")
check("区域排序：非数字 targetIndex 按原位置处理",
  NS.Areas.MoveAreaTo("area_4", "x") == true and sortedAreaIds() == "area_4,area_2,area_1,area_3")
check("区域排序：复制方案保留顺序",
  NS.Schemes.Copy("默认", "排序副本") == true and sortedAreaIds() == "area_4,area_2,area_1,area_3"
  and NS.Schemes.GetActiveName() == "排序副本")
check("区域排序：切回原方案顺序仍在",
  NS.Schemes.Switch("默认") == true and sortedAreaIds() == "area_4,area_2,area_1,area_3")
local _exportedOrder = assert(NS.Transfer.ExportScheme("默认"))
local _orderPlan = assert(NS.Transfer.PlanImport(_exportedOrder))
local _payloadIds = {}
for i, area in ipairs(_orderPlan.payload.areas) do _payloadIds[i] = area.id end
check("区域排序：导出/导入载荷保留区域顺序",
  table.concat(_payloadIds, ",") == "area_4,area_2,area_1,area_3")
check("区域排序：导入为新方案后顺序保持",
  NS.Transfer.ApplyImport(_orderPlan, "排序导入", true) == true
  and sortedAreaIds() == "area_4,area_2,area_1,area_3")
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()
E.OnSchemesChanged()
advance(0)
end
do -- 19. 区域标签右键菜单：仅区域标签、两项纯文字、不切页，沿用现有重命名/删除弹窗。
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
NS.GetCharacterDB()
E.editing = false
E.staged = {}
E.dirty = false
for _, name in ipairs({ "甲", "乙", "丙", "丁" }) do
  assert(NS.Areas.Create(name, "skill"))
end
C.Open()
click(areaRow("area_2"))
check("标签右键：当前页为区域 area_2", C.view == "area" and C.selectedAreaId == "area_2")
local _tabForMenu = areaRow("area_4")
local _tabMenuCount = #MENU_OPENED
_tabForMenu._customOnMouseUp(_tabForMenu, "RightButton", true)
local _tabMenu = MENU_OPENED[#MENU_OPENED]
check("标签右键：区域标签弹出原生上下文菜单，只有「重命名」「删除」两项纯文字",
  #MENU_OPENED == _tabMenuCount + 1 and _tabMenu.owner == _tabForMenu
  and #_tabMenu.root.buttons == 2
  and _tabMenu.root.buttons[1].text == "重命名" and _tabMenu.root.buttons[2].text == "删除"
  and #_tabMenu.root.radios == 0 and _tabMenu.root.dividers == 0)
check("标签右键：右键不切换当前页", C.view == "area" and C.selectedAreaId == "area_2")
local _homeMenuCount = #MENU_OPENED
UI.homeTab._customOnMouseUp(UI.homeTab, "RightButton", true)
UI.plusTab._customOnMouseUp(UI.plusTab, "RightButton", true)
check("标签右键：首页和＋不弹区域菜单", #MENU_OPENED == _homeMenuCount)

local _renameMenuTab = areaRow("area_4")
_renameMenuTab._customOnMouseUp(_renameMenuTab, "RightButton", true)
MENU_OPENED[#MENU_OPENED].root.buttons[1].callback()
check("标签右键：重命名打开现有弹窗并作用于被点标签，不切换当前页",
  C.dialog ~= nil and C.dialog.kind == "rename" and C.dialog.areaId == "area_4"
  and UI.modal:IsShown() and C.selectedAreaId == "area_2")
click(UI.modalCancel)
check("标签右键：取消重命名不改名、不切页",
  C.dialog == nil and NS.Areas.Find("area_4").name == "丁" and C.selectedAreaId == "area_2")

local _renameTab2 = areaRow("area_4")
_renameTab2._customOnMouseUp(_renameTab2, "RightButton", true)
MENU_OPENED[#MENU_OPENED].root.buttons[1].callback()
UI.modalNameBox:SetText("戊")
click(UI.modalConfirm)
check("标签右键：保存重命名后标签名称与字标更新、仍留在原页",
  NS.Areas.Find("area_4").name == "戊" and C.selectedAreaId == "area_2"
  and areaRow("area_4") ~= nil and areaRow("area_4").tooltipText == "戊"
  and areaRow("area_4")._glyph and areaRow("area_4")._glyph:GetText() == "戊")

local _deleteTab = areaRow("area_4")
_deleteTab._customOnMouseUp(_deleteTab, "RightButton", true)
MENU_OPENED[#MENU_OPENED].root.buttons[2].callback()
check("标签右键：删除打开现有确认弹窗",
  C.dialog ~= nil and C.dialog.kind == "delete" and C.dialog.areaId == "area_4" and UI.modal:IsShown())
click(UI.modalConfirm)
check("标签右键：删除非当前标签后留在当前页、区域与标签都移除",
  NS.Areas.Find("area_4") == nil and #NS.Areas.List() == 3
  and C.view == "area" and C.selectedAreaId == "area_2"
  and areaRow("area_4") == nil and #UI.areaTabs == 3 and #UI.tabs == 5)

local function deleteSelectedViaTab(id)
  local tab = assert(areaRow(id), "缺少要删除的区域标签：" .. tostring(id))
  tab._customOnMouseUp(tab, "RightButton", true)
  MENU_OPENED[#MENU_OPENED].root.buttons[2].callback()
  assert(C.dialog and C.dialog.kind == "delete")
  click(UI.modalConfirm)
end
deleteSelectedViaTab("area_2")
check("标签右键：删除当前选中区域仍沿用旧规则选中下一个区域",
  NS.Areas.Find("area_2") == nil and C.view == "area" and C.selectedAreaId == "area_3")
deleteSelectedViaTab("area_3")
check("标签右键：删除选中的末尾区域时选中上一个区域", C.selectedAreaId == "area_1")
deleteSelectedViaTab("area_1")
check("标签右键：删除最后一个选中区域回到首页",
  C.view == "pool" and C.selectedAreaId == nil and #UI.areaTabs == 0)

local _savedMenuUtil = MenuUtil
local _noMenuBefore = #MENU_OPENED
MenuUtil = nil
local _noMenuArea = assert(NS.Areas.Create("戊", "skill"))
C.Refresh()
local _noMenuTab = areaRow(_noMenuArea.id)
_noMenuTab._customOnMouseUp(_noMenuTab, "RightButton", true)
check("标签右键：MenuUtil 不可用时静默不弹菜单", #MENU_OPENED == _noMenuBefore)
MenuUtil = _savedMenuUtil
end

do -- 20. 区域排序通知：编辑模式高级选项的 Ding 勾选行按新顺序重建，代理不动。
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
NS.GetCharacterDB()
E.editing = false
E.staged = {}
E.dirty = false
for _, name in ipairs({ "甲", "乙", "丙" }) do
  assert(NS.Areas.Create(name, "skill"))
end
E.OnSchemesChanged()
local function panelCheckIds()
  local ids = {}
  for i, item in ipairs(E.panelChecks or {}) do ids[i] = item.id end
  return table.concat(ids, ",")
end
check("区域排序：编辑模式高级选项 Ding 勾选行初始按区域顺序",
  panelCheckIds() == "area_1,area_2,area_3" and #E.panelChecks == 3)
local _proxyBeforeReorder = _G["DingEdit_area_1"]
check("区域排序：排序前存在区域代理", _proxyBeforeReorder ~= nil)
NS.Areas.MoveAreaTo("area_3", 1)
check("区域排序：通知后编辑模式 Ding 勾选行按新顺序重建，区域代理不重建",
  panelCheckIds() == "area_3,area_1,area_2"
  and E.panelTitle and E.panelTitle:IsShown() and E.panelBlock ~= nil
  and _G["DingEdit_area_1"] == _proxyBeforeReorder)
C.Close()
DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
NS.GetCharacterDB()
E.OnSchemesChanged()
advance(0)
end

do -- 21. 区域标签拖动排序：状态机、缓动、落点、取消与清理；独立于技能图标拖动。
  C.Close()
  DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
  NS.GetCharacterDB()
  E.editing = false
  E.staged = {}
  E.dirty = false
  for _, name in ipairs({ "甲", "乙", "丙", "丁" }) do
    assert(NS.Areas.Create(name, "skill"))
  end
  C.Open()
  local hostTop, hostRight = 609, 446
  C.frame._rect = { left = 16, bottom = 0, width = 430, height = 609 }
  local function dragOrderIds()
    local out = {}
    for i, area in ipairs(NS.Areas.List()) do out[i] = area.id end
    return table.concat(out, ",")
  end
  local function dragTabOf(id)
    for _, tab in ipairs(UI.areaTabs or {}) do
      if tab._areaId == id then return tab end
    end
  end
  local function slotCenterY(slot)
    return hostTop - 28 - slot * 58 - 27.5
  end
  local function countSound(id)
    local n = 0
    for _, value in ipairs(SOUNDS_PLAYED) do if value == id then n = n + 1 end end
    return n
  end
  local function updateTabDrag()
    local monitor = UI.tabDragMonitor
    local fn = monitor and monitor:GetScript("OnUpdate")
    if fn then fn(monitor, 0) end
  end

  check("标签拖动：隐藏的 OnUpdate 监视器已创建且未注册事件",
    UI.tabDragMonitor ~= nil and UI.tabDragMonitor:IsShown() == false
    and next(UI.tabDragMonitor.events) == nil)
  click(dragTabOf("area_2"))
  check("标签拖动：普通左键点击仍切页且不进入拖动",
    C.view == "area" and C.selectedAreaId == "area_2" and C.tabDrag == nil)
  UI.rightScroll:SetVerticalScroll(37)
  check("标签拖动：先设置右栏滚动位置作为保持断言", UI.rightScroll:GetVerticalScroll() == 37)

  local beforePickup = countSound(SOUNDKIT.UI_CURSOR_PICKUP_OBJECT)
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  local sourceTab = dragTabOf("area_1")
  sourceTab:GetScript("OnDragStart")(sourceTab)
  check("标签拖动：OnDragStart 进入拖动状态、播一次拿起音、显示监视器",
    C.tabDrag ~= nil and C.tabDrag.phase == "dragging"
    and C.tabDrag.sourceId == "area_1" and C.tabDrag.pos == 1
    and countSound(SOUNDKIT.UI_CURSOR_PICKUP_OBJECT) == beforePickup + 1
    and UI.tabDragMonitor:IsShown() == true)
  check("标签拖动：开始时标签改绝对锚点但位置不变，被拖标签抬到同列上层",
    UI.homeTab.lastPoint.relativeTo == C.frame and UI.homeTab.lastPoint.y == -28
    and sourceTab.lastPoint.relativeTo == C.frame and sourceTab.lastPoint.y == -86
    and dragTabOf("area_4").lastPoint.y == -260
    and UI.plusTab.lastPoint.relativeTo == C.frame
    and math.abs(UI.plusTab.lastPoint.y * UI.plusTab.scale - (-28 - 4 * 58 - 55 - 3 * (40 / 55))) < 0.01
    and sourceTab:GetFrameLevel() > dragTabOf("area_2"):GetFrameLevel())
  check("标签拖动：开始拖动不改数据顺序，选中页与右栏滚动位置不变",
    dragOrderIds() == "area_1,area_2,area_3,area_4" and C.selectedAreaId == "area_2"
    and UI.rightScroll:GetVerticalScroll() == 37)

  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(3)
  updateTabDrag()
  check("标签拖动：指针到第三槽后候选落点更新，数据仍未改",
    C.tabDrag.pos == 3 and dragOrderIds() == "area_1,area_2,area_3,area_4")
  advance(0.05)
  updateTabDrag()
  local midY = dragTabOf("area_2").lastPoint.y
  check("标签拖动：越过邻位后其他标签按缓动让位，不是瞬间跳位",
    midY > -144 and midY < -86, tostring(midY))
  advance(0.15)
  updateTabDrag()
  check("标签拖动：缓动到位后其余区域标签与＋落到新槽位，被拖标签跟手",
    dragTabOf("area_2").lastPoint.y == -86 and dragTabOf("area_3").lastPoint.y == -144
    and dragTabOf("area_4").lastPoint.y == -260
    and math.abs(UI.plusTab.lastPoint.y * UI.plusTab.scale - (-28 - 4 * 58 - 55 - 3 * (40 / 55))) < 0.01
    and sourceTab.lastPoint.y == -202
    and dragOrderIds() == "area_1,area_2,area_3,area_4")
  sourceTab._customOnMouseUp(sourceTab, "LeftButton", true)
  check("标签拖动：拖动期间松开左键不会切页", C.selectedAreaId == "area_2")

  local beforeDropSound = countSound(SOUNDKIT.UI_CURSOR_DROP_OBJECT)
  sourceTab:GetScript("OnDragStop")(sourceTab)
  check("标签拖动：松手进入落位缓动时播一次放下音，等待落位、不立即写数据",
    C.tabDrag ~= nil and C.tabDrag.phase == "settle" and C.tabDrag.result == "commit"
    and C.tabDrag.pos == 3 and dragOrderIds() == "area_1,area_2,area_3,area_4"
    and countSound(SOUNDKIT.UI_CURSOR_DROP_OBJECT) == beforeDropSound + 1)
  advance(0.2)
  updateTabDrag()
  check("标签拖动：缓动落位后提交新顺序并按新顺序重建标签",
    dragOrderIds() == "area_2,area_3,area_1,area_4" and C.tabDrag == nil
    and UI.tabDragMonitor:IsShown() == false
    and #UI.areaTabs == 4 and dragTabOf("area_2").checked == true
    and C.selectedAreaId == "area_2" and UI.rightScroll:GetVerticalScroll() == 37
    and C.changed == true)
  check("标签拖动：提交后标签恢复常规锚点链，＋仍固定在最后",
    UI.areaTabs[1].lastPoint.relativeTo == UI.homeTab
    and UI.areaTabs[1].lastPoint.y == -3
    and UI.areaTabs[4].lastPoint.relativeTo == UI.areaTabs[3]
    and UI.plusTab.lastPoint.relativeTo == UI.areaTabs[4]
    and UI.plusTab.lastPoint.y == -3 and UI.homeTab.lastPoint.y == -28)
  check("标签拖动：提交后编辑模式高级选项勾选行同步新顺序",
    E.panelChecks and #E.panelChecks == 4 and E.panelChecks[1].id == "area_2"
    and E.panelChecks[4].id == "area_4")

  -- 右键取消：拖动中右键只取消，不弹右键菜单。
  C.changed = false
  local menusBeforeCancel = #MENU_OPENED
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  local cancelTab = dragTabOf("area_2")
  cancelTab:GetScript("OnDragStart")(cancelTab)
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(4)
  updateTabDrag()
  check("标签拖动：右键取消前候选落点已变", C.tabDrag ~= nil and C.tabDrag.pos == 4)
  dragTabOf("area_3")._customOnMouseUp(dragTabOf("area_3"), "RightButton", true)
  check("标签拖动：拖动中右键转为取消、不弹右键菜单",
    C.tabDrag ~= nil and C.tabDrag.phase == "settle" and C.tabDrag.result == "cancel"
    and #MENU_OPENED == menusBeforeCancel)
  advance(0.2)
  updateTabDrag()
  check("标签拖动：右键取消缓动回原位、不写数据、不标记改动",
    dragOrderIds() == "area_2,area_3,area_1,area_4" and C.tabDrag == nil
    and C.changed == false and UI.tabDragMonitor:IsShown() == false)

  -- 移出标签列松手：按取消处理，不写数据。
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  local outTab = dragTabOf("area_2")
  outTab:GetScript("OnDragStart")(outTab)
  CURSOR_X, CURSOR_Y = 100, slotCenterY(4)
  updateTabDrag()
  outTab:GetScript("OnDragStop")(outTab)
  check("标签拖动：移出标签列松手按取消处理",
    C.tabDrag ~= nil and C.tabDrag.phase == "settle" and C.tabDrag.result == "cancel")
  advance(0.2)
  updateTabDrag()
  check("标签拖动：移出取消不改顺序、不标记改动",
    dragOrderIds() == "area_2,area_3,area_1,area_4" and C.tabDrag == nil and C.changed == false)

  -- 原位松手：取消，不写数据。
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  local sameTab = dragTabOf("area_2")
  sameTab:GetScript("OnDragStart")(sameTab)
  updateTabDrag()
  sameTab:GetScript("OnDragStop")(sameTab)
  check("标签拖动：原位松手按取消处理",
    C.tabDrag ~= nil and C.tabDrag.phase == "settle" and C.tabDrag.result == "cancel")
  advance(0.2)
  updateTabDrag()
  check("标签拖动：原位松手不改顺序、不标记改动",
    dragOrderIds() == "area_2,area_3,area_1,area_4" and C.tabDrag == nil and C.changed == false)

  -- 拖动中 Refresh：取消拖动、按当前数据重建标签，不写数据。
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  local refreshTab = dragTabOf("area_2")
  refreshTab:GetScript("OnDragStart")(refreshTab)
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(4)
  updateTabDrag()
  C.Refresh()
  check("标签拖动：拖动中刷新会取消拖动并重建标签",
    C.tabDrag == nil and UI.tabDragMonitor:IsShown() == false
    and dragOrderIds() == "area_2,area_3,area_1,area_4" and C.changed == false)

  -- 拖动中关闭窗口：取消拖动、不写数据。
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  local closeTab = dragTabOf("area_2")
  closeTab:GetScript("OnDragStart")(closeTab)
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(4)
  updateTabDrag()
  C.Close()
  check("标签拖动：拖动中关闭配置窗口会取消拖动、不写数据",
    C.tabDrag == nil and UI.tabDragMonitor:IsShown() == false and C.frame:IsShown() == false
    and dragOrderIds() == "area_2,area_3,area_1,area_4")

  -- 只有一个区域：禁止进入拖动；普通点击仍切页。
  DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} }, activeScheme = "默认", otherSchemes = {} }
  NS.GetCharacterDB()
  E.editing = false
  E.staged = {}
  E.dirty = false
  assert(NS.Areas.Create("独", "skill"))
  C.Open()
  local loneTab = dragTabOf("area_1")
  local beforeLoneSound = countSound(SOUNDKIT.UI_CURSOR_PICKUP_OBJECT)
  CURSOR_X, CURSOR_Y = hostRight + 30, slotCenterY(1)
  loneTab:GetScript("OnDragStart")(loneTab)
  check("标签拖动：只有一个区域时不进入拖动、不播拿起音",
    C.tabDrag == nil and countSound(SOUNDKIT.UI_CURSOR_PICKUP_OBJECT) == beforeLoneSound)
  local beforeLoneMenu = #MENU_OPENED
  loneTab._customOnMouseUp(loneTab, "LeftButton", true)
  check("标签拖动：单区域普通左键仍切页、不进入拖动",
    C.view == "area" and C.selectedAreaId == "area_1" and C.tabDrag == nil
    and #MENU_OPENED == beforeLoneMenu)

  C.Close()
  C.frame._rect = nil
  DingCharacterDB = { nextAreaId = 1, areas = {}, areaLayout = { test = {} } }
  NS.GetCharacterDB()
  E.OnSchemesChanged()
  advance(0)
end
