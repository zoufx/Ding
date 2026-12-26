-- Ding/Config.lua
-- 独立的 Ding 配置窗口：只读技能池、区域 CRUD、区域与技能关联。
-- 编辑模式里的位置/显隐/显示配置不在这里实现；这里只提供一个进入编辑模式的引导入口。
local addonName, ns = ...

local C = {}
ns.Config = C
local A = ns.Areas
local S = ns.Schemes
local T = ns.Transfer
local SND = ns.Sound
local N = ns.Names

local TYPE_LABEL = {}
for _, def in ipairs(ns.AreaTypeDefs) do TYPE_LABEL[def.value] = def.label end
local TYPE_DESCRIPTION = {
  [ns.AreaType.SKILL] = "显示区从左到右就是优先级，靠前优先显示。数量、位置和样式在编辑模式中调整。",
  [ns.AreaType.TRACK] = "只决定显示哪些自身或目标追踪的特殊光环；显示顺序由暴雪框架决定。位置和样式在编辑模式中调整。",
  [ns.AreaType.TARGET] = "只决定显示哪些你施加给当前目标的减益；显示顺序由暴雪框架决定。位置和样式在编辑模式中调整。",
}
local TYPE_DRAG_HINT = {
  [ns.AreaType.SKILL] = "拖动图标可在「显示／不显示」间移动；在显示区内拖动可调顺序。",
  [ns.AreaType.TRACK] = "拖动图标可在「显示／不显示」间移动；显示顺序由暴雪框架决定。",
  [ns.AreaType.TARGET] = "拖动图标可在「显示／不显示」间移动；显示顺序由暴雪框架决定。",
}
local MODE_LABEL = {}
for _, def in ipairs(ns.ModeDefs) do MODE_LABEL[def.value] = def.label end
local function SkillModeData(skill, mode)
  local data = type(skill) == "table" and type(skill.modes) == "table" and skill.modes[mode]
  if type(data) == "table" then return data end
end
local FOOTER_CONCEPT_TEXT = table.concat({
  "区域类型：技能区域（技能状态） | 追踪区域（自身或目标追踪的特殊光环） | 目标区域（你施加给当前目标的减益）",
  "监控类型：就绪（技能可使用）| 冷却（技能冷却中）| 缺失（需要维持的光环或状态缺失）| 追踪（自身或目标追踪的特殊光环存在时显示）| 目标（你施加给当前目标的减益存在）",
}, "\n")
local NOTE_HINT_TEXT = "在编辑模式中调整区域位置、图标样式和显隐"
local CONFIG_SAVED_MESSAGE = "Ding 配置已保存"

local function MarkConfigChanged()
  C.changed = true
end

local function ShowConfigSavedNotice()
  if C.changed then
    C.changed = false
    UIErrorsFrame:AddExternalWarningMessage(CONFIG_SAVED_MESSAGE)
  end
end

local ICON_SIZE = 38
local ICON_GAP = 8
local ICON_COLS = 5
local ICON_CELL_W = ICON_SIZE + ICON_GAP
local ICON_CELL_H = 58
local POOL_CELL_H = ICON_CELL_H
local WINDOW_WIDTH, WINDOW_HEIGHT = 540, 640
local WINDOW_LEFT, WINDOW_TOP = 16, -116
local CDM_AVOID_OFFSET = 63 -- 原生设置窗右伸标签页 55 + 8 间隔
local SIDEBAR_WIDTH = 204
local CONTENT_WIDTH = 252
local BODY_TOP = 58
local FOOTER_BOTTOM = 4
local FOOTER_HEIGHT = 22
local NOTE_GAP = 4
local NOTE_HEIGHT = 100
local BODY_BOTTOM = FOOTER_BOTTOM + FOOTER_HEIGHT + NOTE_GAP + NOTE_HEIGHT + 6
local BODY_HEIGHT = WINDOW_HEIGHT - BODY_TOP - BODY_BOTTOM
local RIGHT_SCROLL_HEIGHT = BODY_HEIGHT - 16
local LIST_ROW_HEIGHT = 26
local LIST_ROW_STEP = 30
-- 重命名用 Blizzard 宠物改名按钮的原生铅笔 atlas；删除仍用 MenuVariants.CancelButtonTexture。
local RENAME_ATLAS = "Pencil-Icon"
local DELETE_TEXTURE = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local DIVIDER_TEXTURE = "Interface\\Common\\UI-TooltipDivider-Transparent"
local MODAL_WIDTH = 360
local MODAL_BUTTON_WIDTH = 130
local MODAL_BUTTON_HEIGHT = 22

local COLOR = {
  gold = { 1.00, 0.82, 0.00 },
  text = { 0.96, 0.94, 0.88 },
  muted = { 0.70, 0.68, 0.63 },
  error = { 1.00, 0.35, 0.30 },
}

local GOLD_TEXT_PREFIX = string.format("|cff%02x%02x%02x",
  math.floor(COLOR.gold[1] * 255 + 0.5),
  math.floor(COLOR.gold[2] * 255 + 0.5),
  math.floor(COLOR.gold[3] * 255 + 0.5))

local function AddModeConditionLine(tooltip, skill, mode, withModeLabel, indent)
  local data = SkillModeData(skill, mode)
  if not data then return end
  local description = type(data.description) == "string" and data.description or ""
  local warning = type(data.cdmWarning) == "string" and data.cdmWarning or ""
  if description == "" and warning == "" then return end
  local text = description
  if warning ~= "" then
    if text ~= "" then text = text .. "，" end
    text = text .. GOLD_TEXT_PREFIX .. warning .. "|r"
  end
  if withModeLabel then
    text = (MODE_LABEL[mode] or mode) .. "：" .. text
  end
  if indent then text = indent .. text end
  tooltip:AddLine(text, 1, 1, 1, true)
end

local NATIVE_HIGHLIGHT = "Interface\\Buttons\\ButtonHilight-Square"
local NATIVE_BACKGROUND_ATLAS = "character-panel-background"

local function SetNativeTitle(frame, text)
  if frame.TitleContainer and frame.TitleContainer.TitleText then
    frame.TitleContainer.TitleText:SetText(text)
  elseif type(frame.SetTitle) == "function" then
    frame:SetTitle(text)
  end
end

local function AddNativeBackground(frame)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAtlas(NATIVE_BACKGROUND_ATLAS)
  local inset = frame.Inset or frame
  bg:SetPoint("TOPLEFT", inset, "TOPLEFT", 0, 0)
  bg:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", 0, 0)
  frame._nativeBg = bg
  return bg
end

local function AddNativeHighlight(frame, anchor)
  local highlight = frame:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetTexture(NATIVE_HIGHLIGHT)
  highlight:SetBlendMode("ADD")
  highlight:SetAlpha(0.85)
  if anchor then
    highlight:SetPoint("TOPLEFT", anchor, "TOPLEFT", -4, 4)
    highlight:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 4, -4)
  else
    highlight:SetAllPoints(frame)
  end
  highlight:SetShown(false)
  frame._highlight = highlight
  return highlight
end

local function SetNativeHighlightShown(frame, shown)
  if frame._highlight then frame._highlight:SetShown(shown and true or false) end
end

local function SetLabelColor(label, color)
  if label and color then label:SetTextColor(color[1], color[2], color[3]) end
end

local ShowSkillTooltip, HideTooltip

local function BindNativeHover(frame, label, normalColor)
  frame:SetScript("OnEnter", function(self)
    SetNativeHighlightShown(self, true)
    SetLabelColor(label, COLOR.gold)
    if self._dingTooltipSkill then ShowSkillTooltip(self, self._dingTooltipSkill) end
  end)
  frame:SetScript("OnLeave", function(self)
    local selected = self._selected == true
    SetNativeHighlightShown(self, selected)
    SetLabelColor(label, selected and COLOR.gold or (normalColor or COLOR.text))
    HideTooltip()
  end)
end

local function AddListRowVisuals(frame)
  local background = frame:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(frame)
  background:SetAtlas("Options_List_Hover", true)
  background:Hide()
  frame._rowBg = background
end

local function RefreshListRowVisual(frame, label)
  local selected = frame._selected == true
  local hovered = frame._rowHovered == true and not selected
  if frame._rowBg then
    if selected then
      frame._rowBg:SetAtlas("Options_List_Active", true)
      frame._rowBg:Show()
    elseif hovered then
      frame._rowBg:SetAtlas("Options_List_Hover", true)
      frame._rowBg:Show()
    else
      frame._rowBg:Hide()
    end
  end
  SetLabelColor(label, COLOR.text)
  if frame._actionButton then frame._actionButton:SetShown(selected) end
  if frame._deleteButton then frame._deleteButton:SetShown(selected) end
end

local function SetListRowSelected(frame, selected, label)
  frame._selected = selected and true or false
  RefreshListRowVisual(frame, label)
end

local function BindListRowHover(frame, label)
  frame:SetScript("OnEnter", function(self)
    self._rowHovered = true
    RefreshListRowVisual(self, label)
  end)
  frame:SetScript("OnLeave", function(self)
    self._rowHovered = nil
    RefreshListRowVisual(self, label)
  end)
end

local function NewLabel(parent, font, text, color, width)
  local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  if width then label:SetWidth(width) end
  if text then label:SetText(text) end
  if color then label:SetTextColor(color[1], color[2], color[3]) end
  return label
end

local function NewButton(parent, text, width, height, onClick)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, height)
  button:SetText(text)
  if onClick then button:SetScript("OnClick", onClick) end
  return button
end

local function Track(host, child)
  host._dynamic = host._dynamic or {}
  host._dynamic[#host._dynamic + 1] = child
  return child
end

local function ClearDynamic(host)
  for _, child in ipairs(host._dynamic or {}) do
    child:Hide()
    child:SetParent(nil)
  end
  host._dynamic = {}
end

local function NewScroll(parent, width, height)
  local scroll = CreateFrame("ScrollFrame", nil, parent)
  scroll:SetSize(width, height)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(width, height)
  scroll:SetScrollChild(content)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local maxScroll = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
    local current = self.GetVerticalScroll and self:GetVerticalScroll() or 0
    local nextValue = math.max(0, math.min(maxScroll or 0, current - (delta or 0) * 48))
    if self.SetVerticalScroll then self:SetVerticalScroll(nextValue) end
    if self._dingUpdateScrollBar then self._dingUpdateScrollBar() end
  end)
  scroll._dingContent = content
  return scroll, content
end

local THIN_SCROLLBAR_WIDTH = 4
local THIN_SCROLLBAR_HIT_WIDTH = 12
local THIN_SCROLLBAR_MIN_THUMB = 24

local function AttachThinScrollBar(scroll)
  local bar = CreateFrame("Slider", nil, scroll)
  bar:SetOrientation("VERTICAL")
  bar:SetSize(THIN_SCROLLBAR_HIT_WIDTH, scroll:GetHeight())
  bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
  bar:SetValueStep(0.01)
  bar:SetObeyStepOnDrag(true)
  if bar.SetFrameLevel then bar:SetFrameLevel((scroll:GetFrameLevel() or 1) + 5) end

  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetColorTexture(1, 1, 1, 0.10)
  track:SetWidth(THIN_SCROLLBAR_WIDTH)
  track:SetPoint("TOP", bar, "TOP", 0, 0)
  track:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
  bar._track = track

  local thumb = bar:CreateTexture(nil, "ARTWORK")
  thumb:SetColorTexture(0.82, 0.80, 0.74, 0.70)
  thumb:SetSize(THIN_SCROLLBAR_WIDTH, THIN_SCROLLBAR_MIN_THUMB)
  bar:SetThumbTexture(thumb)
  bar._thumb = thumb

  local syncing = false
  local function Update()
    if syncing then return end
    local range = scroll:GetVerticalScrollRange() or 0
    local viewport = scroll:GetHeight() or 0
    local visible = range > 0 and viewport > 0
    bar:SetShown(visible)
    if not visible then
      syncing = true
      bar:SetMinMaxValues(0, 1)
      bar:SetValue(0)
      syncing = false
      return
    end
    local offset = scroll:GetVerticalScroll() or 0
    if offset < 0 then offset = 0 elseif offset > range then offset = range end
    local thumbHeight = viewport * viewport / (range + viewport)
    if thumbHeight < THIN_SCROLLBAR_MIN_THUMB then thumbHeight = THIN_SCROLLBAR_MIN_THUMB end
    if thumbHeight > viewport then thumbHeight = viewport end
    syncing = true
    thumb:SetHeight(thumbHeight)
    bar:SetMinMaxValues(0, range)
    bar:SetValue(offset)
    syncing = false
  end

  bar:SetScript("OnValueChanged", function(_, value)
    if syncing then return end
    local range = scroll:GetVerticalScrollRange() or 0
    local offset = value or 0
    if offset < 0 then offset = 0 elseif offset > range then offset = range end
    scroll:SetVerticalScroll(offset)
    Update()
  end)
  bar:EnableMouseWheel(true)
  bar:SetScript("OnMouseWheel", function(_, delta)
    local wheel = scroll:GetScript("OnMouseWheel")
    if wheel then wheel(scroll, delta) end
  end)

  scroll:SetScript("OnScrollRangeChanged", function() Update() end)
  scroll:SetScript("OnVerticalScroll", function() Update() end)
  scroll._dingUpdateScrollBar = Update
  bar.Update = Update
  Update()
  return bar
end

local FALLBACK_SKILL_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local function SkillIcon(skill)
  return ns.GetSkillTexture(skill) or FALLBACK_SKILL_ICON
end

local function IsSkillLearned(skill)
  return type(skill) == "table" and type(ns.skillLearned) == "table" and ns.skillLearned[skill.id] == true
end

local function AddSkillPoolTooltipLines(tooltip, skill)
  local support = A.SkillSupport(skill)
  local areas = {}
  local supported = {}
  local supportedModes = {}
  for _, item in ipairs(support) do
    areas[#areas + 1] = TYPE_LABEL[item.areaType] or item.areaType
    for _, mode in ipairs(item.modes) do supported[mode] = true end
  end
  for _, modeDef in ipairs(ns.ModeDefs) do
    local mode = modeDef.value
    if supported[mode] then supportedModes[#supportedModes + 1] = mode end
  end
  -- 第 1 行是技能名，由 ShowSkillTooltip 在调用本函数前加入。
  local function addLine(text)
    tooltip:AddLine(text, 0.95, 0.95, 0.95, true)
  end
  addLine("支持区域：" .. (#areas > 0 and table.concat(areas, " | ") or "无"))
  if #supportedModes == 0 then
    addLine("支持监控：无")
  else
    addLine("支持监控：")
    for _, mode in ipairs(supportedModes) do
      AddModeConditionLine(tooltip, skill, mode, true, "    ")
    end
  end
  if not IsSkillLearned(skill) then
    addLine("未学会（可配置，当前不会在战斗中显示）")
  end
end

local Refresh
local BuildModal
local CloseDialog
local OpenCreateDialog
local OpenRenameDialog
local OpenDeleteDialog
local OpenSchemeCreateDialog
local OpenSchemeCopyDialog
local OpenSchemeRenameDialog
local OpenSchemeDeleteDialog
local OpenSchemeImportDialog
local OpenSchemeExportDialog
local OpenSoundCleanupDialog
local BuildSchemeDialog
local NewSectionHeader
local NewEmptyModeSlot
local ui = {}
C.ui = ui
C.dialog = nil
C.view = "pool"
C.selectedAreaId = nil
C.changed = false
C.drag = nil
C.collapsed = {}
C.poolCollapsed = {}

local function CurrentArea()
  if not C.selectedAreaId then return nil end
  return A.Find(C.selectedAreaId)
end

local function SelectView(view, areaId)
  C.view = view
  if view == "area" then C.selectedAreaId = areaId else C.selectedAreaId = nil end
  CloseDialog()
  Refresh()
  if ui.rightScroll and ui.rightScroll.SetVerticalScroll then ui.rightScroll:SetVerticalScroll(0) end
end

ShowSkillTooltip = function(owner, skill)
  if not GameTooltip then return end
  pcall(function()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(skill.name or skill.id or "未知技能", 1, 0.82, 0.42)
    AddSkillPoolTooltipLines(GameTooltip, skill)
    GameTooltip:Show()
  end)
end

HideTooltip = function()
  if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
end

local function ShowHoverHint(owner, text)
  if not GameTooltip then return end
  pcall(function()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
  end)
end

local function ShowModeTooltip(owner, skill, mode, usable)
  if not GameTooltip then return end
  pcall(function()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local title
    if skill then
      title = tostring(skill.name or skill.id) .. " · " .. tostring(MODE_LABEL[mode] or mode)
    else
      title = "未知技能 · " .. tostring(MODE_LABEL[mode] or mode)
    end
    GameTooltip:AddLine(title, 1, 0.82, 0.0, true)
    if usable then
      AddModeConditionLine(GameTooltip, skill, mode, false)
    else
      GameTooltip:AddLine("这条关联在当前区域不可用。", 1, 0.35, 0.30, true)
    end
    GameTooltip:Show()
  end)
end

local function PoolGroupCollapsed(groupId)
  return C.poolCollapsed[groupId] == true
end

local function TogglePoolGroup(groupId)
  C.poolCollapsed[groupId] = not C.poolCollapsed[groupId] or nil
  Refresh()
end

local GENERAL_GROUP_ID = "general"
local GENERAL_GROUP_LABEL = "通用"
local skillGroupOrder

local function IsSecretTalentValue(value)
  if type(issecretvalue) ~= "function" then return false end
  local ok, secret = pcall(issecretvalue, value)
  return not ok or secret == true
end

-- 天赋组、组名和点数都从当前激活配置读取；任一步读不到就返回 nil，保留上次排序。
local function ReadTalentGroups()
  if type(C_ClassTalents) ~= "table" or type(C_ClassTalents.GetActiveConfigID) ~= "function" then return nil end
  if type(C_Traits) ~= "table" then return nil end
  local okID, configID = pcall(C_ClassTalents.GetActiveConfigID)
  if not okID or type(configID) ~= "number" or configID == 0 or IsSecretTalentValue(configID) then return nil end
  local okInfo, configInfo = pcall(C_Traits.GetConfigInfo, configID)
  if not okInfo or type(configInfo) ~= "table" or type(configInfo.treeIDs) ~= "table" then return nil end

  local groups, byID = {}, {}
  for _, treeID in ipairs(configInfo.treeIDs) do
    local okDisplay, displayInfos = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
    if not okDisplay or type(displayInfos) ~= "table" then return nil end
    for _, info in ipairs(displayInfos) do
      local id, label = info.groupID, info.displayName
      if type(id) ~= "number" or type(label) ~= "string"
          or IsSecretTalentValue(id) or IsSecretTalentValue(label) or byID[id] then return nil end
      local group = {
        id = id,
        label = label,
        orderIndex = type(info.orderIndex) == "number" and info.orderIndex or #groups + 1,
        points = 0,
        baseIndex = #groups + 1,
      }
      groups[#groups + 1] = group
      byID[id] = group
    end

    local okNodes, nodeIDs = pcall(C_Traits.GetTreeNodes, treeID)
    if not okNodes or type(nodeIDs) ~= "table" then return nil end
    for _, nodeID in ipairs(nodeIDs) do
      local okNode, nodeInfo = pcall(C_Traits.GetNodeInfo, configID, nodeID)
      if not okNode or type(nodeInfo) ~= "table" then return nil end
      local rank = nodeInfo.ranksPurchased
      if type(rank) ~= "number" or IsSecretTalentValue(rank) then return nil end
      if type(nodeInfo.groupIDs) ~= "table" then return nil end
      for _, groupID in ipairs(nodeInfo.groupIDs) do
        local group = byID[groupID]
        if group then
          group.points = group.points + rank
          break
        end
      end
    end
  end
  if #groups == 0 then return nil end
  return groups
end

local function ComputeSkillGroupOrder()
  local groups = ReadTalentGroups()
  if not groups then return nil end
  table.sort(groups, function(a, b)
    if a.points ~= b.points then return a.points > b.points end
    if a.orderIndex ~= b.orderIndex then return a.orderIndex < b.orderIndex end
    return a.baseIndex < b.baseIndex
  end)
  local order = {
    { id = GENERAL_GROUP_ID, label = GENERAL_GROUP_LABEL, points = 0, order = 1 },
  }
  for i, group in ipairs(groups) do
    order[#order + 1] = {
      id = group.id,
      label = group.label,
      points = group.points,
      order = i + 1,
    }
  end
  return order
end

-- 只由 Core 在进入世界和 PLAYER_TALENT_UPDATE 时调用；打开窗口、切页和普通刷新都只读缓存。
function C.RefreshTalentGroupOrder()
  local ok, order = pcall(ComputeSkillGroupOrder)
  if not ok or type(order) ~= "table" then return false end
  local previous = skillGroupOrder
  local changed = previous == nil or #previous ~= #order
  if not changed then
    for i = 1, #order do
      if previous[i].id ~= order[i].id then
        changed = true
        break
      end
    end
  end
  skillGroupOrder = order
  if changed and C.frame and C.frame:IsShown() and C.view == "pool" then
    Refresh()
  end
  return changed
end

local function BuildSkillPool()
  local body = ui.rightContent
  local width = ui.contentWidth or 252
  local className = UnitClass("player")
  local description = Track(body, NewLabel(body, "GameFontHighlightSmall",
    "当前职业：" .. tostring(className or "") .. "；当前窗口图标仅用于展示，配置请选择左侧区域，再拖动图标到「显示」，"
      .. "悬停图标可查看技能适用区域与监控类型", COLOR.muted, width))
  description:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -2)
  description:SetJustifyH("LEFT")
  description:SetWordWrap(true)
  ui.poolDescription = description
  local descriptionHeight = description:GetStringHeight()
  local dividerGap, dividerHeight = 5, 13
  local divider = Track(body, body:CreateTexture(nil, "ARTWORK"))
  divider:SetTexture(DIVIDER_TEXTURE)
  divider:SetSize(width, dividerHeight)
  divider:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -dividerGap)
  ui.poolDivider = divider

  local cellW, cellH, cols = ICON_CELL_W, POOL_CELL_H, ICON_COLS
  local groups = skillGroupOrder
  local fallbackToGeneral = groups == nil
  if fallbackToGeneral then
    groups = { { id = GENERAL_GROUP_ID, label = GENERAL_GROUP_LABEL } }
  end
  local skillsByGroup = {}
  for _, group in ipairs(groups) do skillsByGroup[group.id] = {} end
  for _, skill in ipairs(A.Skills()) do
    local groupId = fallbackToGeneral and GENERAL_GROUP_ID or skill.group
    local list = skillsByGroup[groupId]
    if list then list[#list + 1] = skill end
  end
  -- 首页按技能归属时确定的组内顺序（Rules 的 order）；区域管理页仍用 A.Skills() 的名称排序。
  for _, list in pairs(skillsByGroup) do
    table.sort(list, function(a, b)
      if a.order ~= b.order then return (a.order or math.huge) < (b.order or math.huge) end
      return tostring(a.id) < tostring(b.id)
    end)
  end
  -- 图标网格保持原来水平居中（左右各 15 留白）的排法。
  local gridLeft = math.floor((width - ((cols - 1) * cellW + ICON_SIZE)) / 2)
  local sectionTop = 2 + descriptionHeight + dividerGap + dividerHeight + 8
  local sectionHeaderHeight = 22
  local nextTop = sectionTop
  local lastBottom = sectionTop
  local previousHeader, previousGrid, previousCollapsed
  ui.poolHeaders, ui.poolGrids, ui.poolEmptySlots = {}, {}, {}
  ui.poolGroupOrder = {}
  for _, group in ipairs(groups) do
    local groupId = group.id
    ui.poolGroupOrder[#ui.poolGroupOrder + 1] = groupId
    local skills = skillsByGroup[groupId]
    local collapsed = PoolGroupCollapsed(groupId)
    local sectionHeader = Track(body, NewSectionHeader(body, group.label, width, collapsed,
      function() TogglePoolGroup(groupId) end))
    if previousHeader == nil then
      sectionHeader:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -sectionTop)
    elseif previousCollapsed then
      sectionHeader:SetPoint("TOPLEFT", previousHeader, "BOTTOMLEFT", 0, -16)
    else
      sectionHeader:SetPoint("TOPLEFT", previousGrid, "BOTTOMLEFT", -gridLeft, -18)
    end
    local rows = math.ceil(#skills / cols)
    local gridHeight = math.max(44, rows * cellH)
    local grid = Track(body, CreateFrame("Frame", nil, body))
    grid:SetPoint("TOPLEFT", sectionHeader, "BOTTOMLEFT", gridLeft, -15)
    grid:SetSize(width - gridLeft, gridHeight)
    grid:SetShown(not collapsed)
    ui.poolHeaders[groupId], ui.poolGrids[groupId] = sectionHeader, grid
    if not collapsed then
      if #skills == 0 then
        ui.poolEmptySlots[groupId] = Track(grid, NewEmptyModeSlot(grid))
      else
        for i, skill in ipairs(skills) do
          local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
          local cell = Track(grid, CreateFrame("Button", nil, grid))
          cell:SetSize(cellW, cellH)
          cell:SetPoint("TOPLEFT", grid, "TOPLEFT", col * cellW, -row * cellH)
          cell._dingTooltipSkill = skill
          local icon = cell:CreateTexture(nil, "ARTWORK")
          icon:SetSize(ICON_SIZE, ICON_SIZE)
          icon:SetPoint("TOP", cell, "TOP", 0, -2)
          icon:SetTexture(SkillIcon(skill))
          icon:SetDesaturated(not IsSkillLearned(skill))
          local caption = cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
          caption:SetPoint("TOP", icon, "BOTTOM", 0, -1)
          caption:SetWidth(cellW)
          caption:SetJustifyH("CENTER")
          caption:SetText(skill.name or skill.id or "")
          caption:SetTextColor(COLOR.muted[1], COLOR.muted[2], COLOR.muted[3])
          cell._caption = caption
          AddNativeHighlight(cell, icon)
          BindNativeHover(cell, nil, COLOR.text)
          cell._skillId = skill.id
          ui.poolCells[#ui.poolCells + 1] = cell
        end
      end
    end
    if collapsed then
      lastBottom = nextTop + sectionHeaderHeight
      nextTop = lastBottom + 16
    else
      local gridTop = nextTop + sectionHeaderHeight + 15
      lastBottom = gridTop + gridHeight
      nextTop = lastBottom + 18
    end
    previousHeader, previousGrid, previousCollapsed = sectionHeader, grid, collapsed
  end
  ui.rightContent:SetSize(width, math.max(RIGHT_SCROLL_HEIGHT, lastBottom + 16))
end

local function SkillKey(skillId, mode)
  return tostring(skillId) .. "\0" .. tostring(mode)
end

local function PlayUISound(key)
  if type(PlaySound) == "function" and type(SOUNDKIT) == "table" then
    local id = SOUNDKIT[key]
    if id then pcall(PlaySound, id) end
  end
end

local function GetDragCursor()
  if type(GetCursorPosition) ~= "function" then return nil end
  local ok, x, y = pcall(GetCursorPosition)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  local scale = 1
  if type(GetAppropriateTopLevelParent) == "function" then
    local parentOk, top = pcall(GetAppropriateTopLevelParent)
    if parentOk and top and type(top.GetScale) == "function" then
      local scaleOk, value = pcall(top.GetScale, top)
      if scaleOk and type(value) == "number" and value > 0 then scale = value end
    end
  elseif UIParent and type(UIParent.GetScale) == "function" then
    local scaleOk, value = pcall(UIParent.GetScale, UIParent)
    if scaleOk and type(value) == "number" and value > 0 then scale = value end
  end
  return x / scale, y / scale
end

local function GetFrameBounds(frame)
  if not frame then return nil end
  if type(frame.IsShown) == "function" and not frame:IsShown() then return nil end
  if type(frame.GetRect) ~= "function" then return nil end
  local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
  if not ok or type(left) ~= "number" or type(bottom) ~= "number"
      or type(width) ~= "number" or type(height) ~= "number" then
    return nil
  end
  return left, bottom, left + width, bottom + height
end

local function PointInBounds(x, y, left, bottom, right, top)
  return left and x >= left and x <= right and y >= bottom and y <= top
end

local UpdateDrag, CommitDrag, HandleGlobalMouseUp

local function ClearDrag()
  local drag = C.drag
  if not drag then return end
  C.drag = nil
  if drag.icon and type(drag.icon.SetDesaturated) == "function" then
    pcall(drag.icon.SetDesaturated, drag.icon, not drag.usable)
  end
  if ui.dragMarker then ui.dragMarker:Hide() end
  if type(CooldownViewerDraggedItem_Clear) == "function" then
    pcall(CooldownViewerDraggedItem_Clear)
  end
  if ui.dragMonitor then
    ui.dragMonitor:UnregisterEvent("GLOBAL_MOUSE_UP")
    ui.dragMonitor:Hide()
  end
end

local function StartDrag(tile, areaId, source, index, skillId, mode, icon, usable)
  ClearDrag()
  local drag = {
    areaId = areaId, source = source, index = index,
    skillId = skillId, mode = mode, icon = icon, usable = usable,
  }
  C.drag = drag
  if icon and type(icon.SetDesaturated) == "function" then
    pcall(icon.SetDesaturated, icon, true)
  end
  HideTooltip()
  PlayUISound("UI_CURSOR_PICKUP_OBJECT")
  if icon and type(icon.GetTextureFileID) == "function"
      and type(CooldownViewerDraggedItem_Pickup) == "function" then
    local ok, fileId = pcall(icon.GetTextureFileID, icon)
    if ok and fileId then pcall(CooldownViewerDraggedItem_Pickup, fileId) end
  end
  if ui.dragMonitor then
    ui.dragMonitor:RegisterEvent("GLOBAL_MOUSE_UP")
    ui.dragMonitor:Show()
  end
  if UpdateDrag then UpdateDrag() end
end

local function ScheduleAreaRefresh()
  C_Timer.After(0, function()
    if C.frame and C.frame:IsShown() then Refresh() end
  end)
end

local function HandleRemovedSoundRefs(refs)
  if not refs or #refs == 0 then return end
  local pending, seen = {}, {}
  for _, ref in ipairs(refs) do
    local skillId, mode = ref and ref.skill, ref and ref.mode
    local key = SND.Key(skillId, mode)
    if key and not seen[key] and SND.Get(skillId, mode) then
      seen[key] = true
      local stillUsed = false
      for _, area in ipairs(A.List()) do
        for _, assoc in ipairs(area.skills or {}) do
          if assoc.skill == skillId and assoc.mode == mode then
            stillUsed = true
            break
          end
        end
        if stillUsed then break end
      end
      if stillUsed then
        pending[#pending + 1] = { skill = skillId, mode = mode }
      else
        SND.Clear(skillId, mode)
      end
    end
  end
  if #pending > 0 then OpenSoundCleanupDialog(pending) end
end

local function FindNearestShownTile(x, y)
  local bestTile, bestIndex = nil, nil
  local nearestVertical, nearestHorizontal = math.huge, math.huge
  for index, tile in ipairs(ui.shownTiles or {}) do
    local left, right = tile:GetLeft(), tile:GetRight()
    local bottom, top = tile:GetBottom(), tile:GetTop()
    if type(left) == "number" and type(right) == "number"
        and type(bottom) == "number" and type(top) == "number" then
      local centerX, centerY = (left + right) / 2, (bottom + top) / 2
      local verticalDistance = math.abs(centerY - y)
      if y > bottom and y < top then verticalDistance = 0 end
      local horizontalDistance = math.abs(centerX - x)
      if verticalDistance < nearestVertical
          or (verticalDistance == nearestVertical and horizontalDistance < nearestHorizontal) then
        bestTile, bestIndex = tile, index
        nearestVertical, nearestHorizontal = verticalDistance, horizontalDistance
      end
    end
  end
  return bestTile, bestTile and bestTile._index
end

local function ResolveDragTarget(drag, x, y)
  if not drag or not ui.displayHeader or not ui.hiddenHeader then return nil end
  local area = A.Find(drag.areaId)
  if not area then return nil end
  local hLeft, hBottom, hRight, hTop = GetFrameBounds(ui.hiddenHeader)
  local gLeft, gBottom, gRight, gTop = GetFrameBounds(ui.hiddenGrid)
  if PointInBounds(x, y, hLeft, hBottom, hRight, hTop)
      or PointInBounds(x, y, gLeft, gBottom, gRight, gTop) then
    if drag.source == "shown" then return { kind = "hidden" } end
    return nil
  end
  local dLeft, dBottom, dRight, dTop = GetFrameBounds(ui.displayHeader)
  local sLeft, sBottom, sRight, sTop = GetFrameBounds(ui.displayGrid)
  if not dLeft or not sLeft then return nil end
  local inDisplay = PointInBounds(x, y, dLeft, dBottom, dRight, dTop)
    or PointInBounds(x, y, sLeft, sBottom, sRight, sTop)
  if not inDisplay then return nil end
  local lastTile = (ui.shownTiles or {})[#(ui.shownTiles or {})]
  local append = {
    kind = "shownAppend", after = lastTile ~= nil,
    anchor = lastTile and lastTile._icon or ui.displayGrid,
  }
  if PointInBounds(x, y, dLeft, dBottom, dRight, dTop) then
    if drag.source == "hidden" then return append end
    if drag.source == "shown" and area.type == ns.AreaType.SKILL then return append end
    return nil
  end
  if area.type ~= ns.AreaType.SKILL then
    if drag.source == "hidden" then return append end
    return nil
  end
  local tile, index = FindNearestShownTile(x, y)
  if not tile then
    if drag.source == "hidden" then return append end
    return nil
  end
  local centerX = tile:GetCenter()
  return {
    kind = "shownTile", index = index,
    after = type(centerX) == "number" and x >= centerX,
    anchor = tile._icon,
  }
end

UpdateDrag = function()
  local drag = C.drag
  if not drag then return end
  local x, y = GetDragCursor()
  local hover = x and ResolveDragTarget(drag, x, y) or nil
  drag.hover = hover
  local marker = ui.dragMarker
  if not marker then return end
  if hover and hover.anchor then
    marker:ClearAllPoints()
    if hover.after then
      marker:SetPoint("CENTER", hover.anchor, "RIGHT", 4, 0)
    else
      marker:SetPoint("CENTER", hover.anchor, "LEFT", -4, 0)
    end
    marker:Show()
  else
    marker:Hide()
  end
end

CommitDrag = function()
  local drag = C.drag
  if not drag then return end
  local area = A.Find(drag.areaId)
  local hover = drag.hover
  local ok, err = true, nil
  local changed = false
  local removedRef
  if area and hover then
    if hover.kind == "hidden" then
      if drag.source == "shown" then
        removedRef = { skill = drag.skillId, mode = drag.mode }
        ok, err = A.RemoveSkill(area.id, drag.index)
        if ok then changed = true end
      end
    elseif hover.kind == "shownAppend" then
      if drag.source == "hidden" then
        ok, err = A.AddSkill(area.id, drag.skillId, drag.mode)
        if ok then changed = true end
      elseif drag.source == "shown" and area.type == ns.AreaType.SKILL then
        local list = area.skills or {}
        if drag.index ~= #list then
          ok, err = A.MoveSkillTo(area.id, drag.index, #list)
          if ok then changed = true end
        end
      end
    elseif hover.kind == "shownTile" then
      if drag.source == "hidden" then
        local insertIndex
        if area.type == ns.AreaType.SKILL then insertIndex = hover.index + (hover.after and 1 or 0) end
        ok, err = A.AddSkill(area.id, drag.skillId, drag.mode, insertIndex)
        if ok then changed = true end
      elseif drag.source == "shown" and area.type == ns.AreaType.SKILL and hover.index ~= drag.index then
        local targetPost = hover.index - ((drag.index < hover.index) and 1 or 0)
        local finalIndex = targetPost + (hover.after and 1 or 0)
        if finalIndex ~= drag.index then
          ok, err = A.MoveSkillTo(area.id, drag.index, finalIndex)
          if ok then changed = true end
        end
      end
    end
  end
  if not ok and err then
    C.ShowTransientError(err)
    PlayUISound("COOLDOWN_LAYOUT_MANAGER_PLACEMENT_ERROR")
  end
  if changed then MarkConfigChanged() end
  ClearDrag()
  ScheduleAreaRefresh()
  if ok and removedRef then HandleRemovedSoundRefs({ removedRef }) end
end

HandleGlobalMouseUp = function(button)
  local drag = C.drag
  if not drag then return end
  if drag.eatNextMouseUp == button then
    drag.eatNextMouseUp = nil
    return
  end
  PlayUISound("UI_CURSOR_DROP_OBJECT")
  if button == "LeftButton" then
    CommitDrag()
  elseif button == "RightButton" then
    ClearDrag()
  end
end

local GOLD_COLOR_OBJECT = CreateColor(1, 0.82, 0, 1)

NewSectionHeader = function(parent, text, width, collapsed, onToggle)
  local header = CreateFrame("Button", nil, parent, "ListHeaderThreeSliceTemplate")
  header:SetSize(width, 22)
  header:SetHeaderText(text)
  if GOLD_COLOR_OBJECT then
    header:SetTitleColor(false, GOLD_COLOR_OBJECT)
    header:SetTitleColor(true, GOLD_COLOR_OBJECT)
  end
  if header.UpdateCollapsedState then header:UpdateCollapsedState(collapsed) end
  header:SetClickHandler(function(_, button)
    if button == "LeftButton" then onToggle() end
  end)
  return header
end

local function RemoveSkillFromShown(area, index)
  local assoc = area.skills and area.skills[index]
  local removedRef = assoc and { skill = assoc.skill, mode = assoc.mode } or nil
  local ok, err = A.RemoveSkill(area.id, index)
  if not ok and err then
    C.ShowTransientError(err)
    PlayUISound("COOLDOWN_LAYOUT_MANAGER_PLACEMENT_ERROR")
  end
  if ok then MarkConfigChanged() end
  if ok and removedRef then HandleRemovedSoundRefs({ removedRef }) end
  ScheduleAreaRefresh()
end

local function AddSkillToShown(area, skillId, mode)
  local ok, err = A.AddSkill(area.id, skillId, mode)
  if not ok and err then
    C.ShowTransientError(err)
    PlayUISound("COOLDOWN_LAYOUT_MANAGER_PLACEMENT_ERROR")
  end
  if ok then MarkConfigChanged() end
  ScheduleAreaRefresh()
end

local function AddSoundPreviewButton(row, soundId)
  if type(row.AddInitializer) ~= "function" or type(MenuTemplates) ~= "table"
      or type(MenuTemplates.AttachUtilityButton) ~= "function" then
    return
  end
  row:AddInitializer(function(button)
    local preview = MenuTemplates.AttachUtilityButton(button, SND.BADGE_TEXTURE, 16, 16)
    if not preview then return end
    if preview.SetPoint then preview:SetPoint("RIGHT", button, "RIGHT", -4, 0) end
    if MenuTemplates.SetUtilityButtonTooltipText then
      pcall(MenuTemplates.SetUtilityButtonTooltipText, preview, "试听")
    end
    if MenuTemplates.SetUtilityButtonClickHandler then
      pcall(MenuTemplates.SetUtilityButtonClickHandler, preview, function()
        SND.Play(soundId)
      end)
    end
  end)
end

local function OpenShownTileMenu(tile, area, index)
  if type(MenuUtil) ~= "table" or type(MenuUtil.CreateContextMenu) ~= "function" then return end
  MenuUtil.CreateContextMenu(tile, function(_, rootDescription)
    rootDescription:CreateButton("分配到不显示", function()
      RemoveSkillFromShown(area, index)
    end)
    local assoc = area.skills and area.skills[index]
    local skill = assoc and ns.GetSkill(assoc.skill)
    if skill and A.CanMonitor(area.type, skill, assoc.mode) then
      if type(rootDescription.CreateDivider) == "function" then rootDescription:CreateDivider() end
      local soundMenu = rootDescription:CreateButton("音效")
      if soundMenu and type(soundMenu.CreateRadio) == "function" then
        soundMenu:CreateRadio("无", function()
          return SND.Get(assoc.skill, assoc.mode) == nil
        end, function()
          if SND.Get(assoc.skill, assoc.mode) ~= nil then
            SND.Set(assoc.skill, assoc.mode, nil)
            MarkConfigChanged()
          end
          ScheduleAreaRefresh()
        end, "")
        for _, option in ipairs(SND.GetOptions()) do
          local row = soundMenu:CreateRadio(option.label, function()
            return SND.Get(assoc.skill, assoc.mode) == option.id
          end, function()
            if SND.Get(assoc.skill, assoc.mode) ~= option.id then
              SND.Set(assoc.skill, assoc.mode, option.id)
              MarkConfigChanged()
            end
            ScheduleAreaRefresh()
          end, option.id)
          if row then AddSoundPreviewButton(row, option.id) end
        end
      end
    end
  end)
end

local function OpenHiddenTileMenu(tile, area, skillId, mode)
  if type(MenuUtil) ~= "table" or type(MenuUtil.CreateContextMenu) ~= "function" then return end
  MenuUtil.CreateContextMenu(tile, function(_, rootDescription)
    rootDescription:CreateButton("分配到显示", function()
      AddSkillToShown(area, skillId, mode)
    end)
  end)
end

local function NewModeTile(parent, area, skillId, mode, source, index)
  local tile = CreateFrame("Button", nil, parent)
  tile:SetSize(ICON_CELL_W, ICON_CELL_H)
  tile:RegisterForDrag("LeftButton")
  local skill = ns.GetSkill(skillId)
  local usable = skill and A.CanMonitor(area.type, skill, mode) or false
  local learned = skill ~= nil and IsSkillLearned(skill)
  local icon = tile:CreateTexture(nil, "ARTWORK")
  icon:SetSize(ICON_SIZE, ICON_SIZE)
  icon:SetPoint("TOP", tile, "TOP", 0, -2)
  icon:SetTexture(SkillIcon(skill))
  icon:SetDesaturated(not usable or not learned)
  local soundId = source == "shown" and usable and SND.Get(skillId, mode) or nil
  if soundId then
    local badge = tile:CreateTexture(nil, "OVERLAY")
    badge:SetTexture(SND.BADGE_TEXTURE)
    badge:SetSize(13, 13)
    badge:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, -1)
    tile._soundBadge = badge
  end
  tile._soundId = soundId
  local caption = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  caption:SetPoint("TOP", icon, "BOTTOM", 0, -1)
  caption:SetWidth(ICON_CELL_W)
  caption:SetJustifyH("CENTER")
  if skill then caption:SetText(MODE_LABEL[mode] or tostring(mode))
  else caption:SetText("失效") end
  if usable then
    caption:SetTextColor(COLOR.muted[1], COLOR.muted[2], COLOR.muted[3])
  else
    caption:SetTextColor(COLOR.error[1], COLOR.error[2], COLOR.error[3])
  end
  AddNativeHighlight(tile, icon)
  tile._skillId, tile._mode, tile._source, tile._index = skillId, mode, source, index
  tile._icon, tile._caption, tile._usable, tile._learned = icon, caption, usable, learned
  tile:SetScript("OnEnter", function(self)
    SetNativeHighlightShown(self, true)
    ShowModeTooltip(self, skill, mode, usable)
  end)
  tile:SetScript("OnLeave", function(self)
    SetNativeHighlightShown(self, false)
    HideTooltip()
  end)
  tile:SetScript("OnDragStart", function(self)
    StartDrag(self, area.id, source, index, skillId, mode, icon, usable)
  end)
  tile:SetScript("OnMouseUp", function(self, button, upInside)
    if button == "LeftButton" and not C.drag and (upInside == nil or upInside) then
      StartDrag(self, area.id, source, index, skillId, mode, icon, usable)
      if C.drag then C.drag.eatNextMouseUp = "LeftButton" end
    elseif button == "RightButton" and not C.drag and (upInside == nil or upInside) then
      HideTooltip()
      if source == "shown" then
        OpenShownTileMenu(self, area, index)
      elseif source == "hidden" then
        OpenHiddenTileMenu(self, area, skillId, mode)
      end
    end
  end)
  return tile
end

NewEmptyModeSlot = function(parent)
  local slot = CreateFrame("Frame", nil, parent)
  slot:SetSize(ICON_SIZE, ICON_SIZE)
  slot:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -2)
  slot:EnableMouse(true)
  local icon = slot:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(slot)
  icon:SetAtlas("cdm-empty")
  -- 与原生 CDM 空槽位一致：高亮贴图铺满整个 38×38 槽位，不透明度默认 1，不向外扩。
  local highlight = slot:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints(slot)
  highlight:SetTexture(NATIVE_HIGHLIGHT)
  highlight:SetBlendMode("ADD")
  highlight:Hide()
  slot._highlight = highlight
  slot:SetScript("OnEnter", function(self)
    SetNativeHighlightShown(self, true)
  end)
  slot:SetScript("OnLeave", function(self)
    SetNativeHighlightShown(self, false)
  end)
  slot._icon = icon
  slot._empty = true
  return slot
end

local function AreaSectionCollapsed(areaId, key)
  local state = C.collapsed[areaId]
  return state and state[key] == true or false
end

local function ToggleAreaSection(areaId, key)
  local state = C.collapsed[areaId]
  if not state then
    state = {}
    C.collapsed[areaId] = state
  end
  state[key] = not state[key] or nil
  Refresh()
end

local function NewDragMarker(parent)
  local marker = CreateFrame("Frame", nil, parent)
  marker:SetSize(8, 52)
  local texture = marker:CreateTexture(nil, "ARTWORK")
  texture:SetSize(52, 52)
  texture:SetPoint("CENTER", marker, "CENTER", 0, 0)
  texture:SetAtlas("CDM-vertical", true)
  marker._texture = texture
  marker:Hide()
  return marker
end

local function BuildArea()
  local area = CurrentArea()
  if not area then
    C.view = "pool"
    BuildSkillPool()
    return
  end
  local body = ui.rightContent
  local width = ui.contentWidth or 252

  local list = area.skills or {}
  local present = {}
  for _, assoc in ipairs(list) do present[SkillKey(assoc.skill, assoc.mode)] = true end
  local hiddenOptions = {}
  for _, option in ipairs(A.EligibleOptions(area.type)) do
    if not present[SkillKey(option.skill.id, option.mode)] then
      hiddenOptions[#hiddenOptions + 1] = option
    end
  end
  -- 已配置的条目全部显示（包括未学会的，灰显保留，学会后恢复显示）。
  local shownEntries = {}
  for i, assoc in ipairs(list) do
    shownEntries[#shownEntries + 1] = { assoc = assoc, index = i }
  end

  local showCollapsed = AreaSectionCollapsed(area.id, "show")
  local hiddenCollapsed = AreaSectionCollapsed(area.id, "hidden")
  local showHeader = Track(body, NewSectionHeader(body, "显示", width, showCollapsed,
    function() ToggleAreaSection(area.id, "show") end))
  showHeader:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -2)
  local shownRows = math.ceil(#shownEntries / ICON_COLS)
  local showHeight = math.max(44, shownRows * ICON_CELL_H)
  local showGrid = Track(body, CreateFrame("Frame", nil, body))
  showGrid:SetPoint("TOPLEFT", showHeader, "BOTTOMLEFT", 13, -15)
  showGrid:SetSize(width - 13, showHeight)
  showGrid:SetShown(not showCollapsed)
  ui.displayHeader, ui.displayGrid, ui.shownTiles = showHeader, showGrid, {}
  if not showCollapsed then
    if #shownEntries == 0 then
      ui.displayEmptySlot = Track(showGrid, NewEmptyModeSlot(showGrid))
    end
    for n, entry in ipairs(shownEntries) do
      local assoc = entry.assoc
      local col, row = (n - 1) % ICON_COLS, math.floor((n - 1) / ICON_COLS)
      local tile = NewModeTile(showGrid, area, assoc.skill, assoc.mode, "shown", entry.index)
      tile:SetPoint("TOPLEFT", showGrid, "TOPLEFT", col * ICON_CELL_W, -row * ICON_CELL_H)
      ui.shownTiles[#ui.shownTiles + 1] = tile
    end
  end

  local hiddenHeader = Track(body, NewSectionHeader(body, "不显示", width, hiddenCollapsed,
    function() ToggleAreaSection(area.id, "hidden") end))
  if showCollapsed then
    hiddenHeader:SetPoint("TOPLEFT", showHeader, "BOTTOMLEFT", 0, -16)
  else
    hiddenHeader:SetPoint("TOPLEFT", showGrid, "BOTTOMLEFT", -13, -18)
  end
  local hiddenRows = math.ceil(#hiddenOptions / ICON_COLS)
  local hiddenHeight = math.max(44, hiddenRows * ICON_CELL_H)
  local hiddenGrid = Track(body, CreateFrame("Frame", nil, body))
  hiddenGrid:SetPoint("TOPLEFT", hiddenHeader, "BOTTOMLEFT", 13, -15)
  hiddenGrid:SetSize(width - 13, hiddenHeight)
  hiddenGrid:SetShown(not hiddenCollapsed)
  ui.hiddenHeader, ui.hiddenGrid, ui.hiddenTiles = hiddenHeader, hiddenGrid, {}
  if not hiddenCollapsed then
    if #hiddenOptions == 0 then
      ui.hiddenEmptySlot = Track(hiddenGrid, NewEmptyModeSlot(hiddenGrid))
    end
    for i, option in ipairs(hiddenOptions) do
      local col, row = (i - 1) % ICON_COLS, math.floor((i - 1) / ICON_COLS)
      local tile = NewModeTile(hiddenGrid, area, option.skill.id, option.mode, "hidden", nil)
      tile:SetPoint("TOPLEFT", hiddenGrid, "TOPLEFT", col * ICON_CELL_W, -row * ICON_CELL_H)
      ui.hiddenTiles[#ui.hiddenTiles + 1] = tile
    end
  end

  local marker = Track(body, NewDragMarker(body))
  if marker.SetFrameLevel then marker:SetFrameLevel((body:GetFrameLevel() or 1) + 5) end
  ui.dragMarker = marker

  local afterShow = showCollapsed and 16 or (15 + showHeight + 18)
  local hiddenPart = hiddenCollapsed and 0 or (15 + hiddenHeight)
  local contentHeight = 2 + 22 + afterShow + 22 + hiddenPart + 16
  local description = Track(body, NewLabel(body, "GameFontHighlightSmall",
    (TYPE_DESCRIPTION[area.type] or "") .. "\n" .. (TYPE_DRAG_HINT[area.type] or ""), COLOR.muted, width))
  local descriptionTop = contentHeight - 4
  description:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -descriptionTop)
  description:SetJustifyH("LEFT")
  description:SetWordWrap(true)
  ui.areaDescription = description
  local descriptionHeight = description:GetStringHeight()
  ui.rightContent:SetSize(width, descriptionTop + descriptionHeight + 16)
end

local function BuildAreaRows()
  local scroll, content = ui.areaScroll, ui.areaListContent
  ClearDynamic(content)
  ui.areaRows = {}
  local list = A.List()
  for i, area in ipairs(list) do
    local row = Track(content, CreateFrame("Button", nil, content))
    row:SetSize(180, LIST_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * LIST_ROW_STEP)
    local selected = C.view == "area" and C.selectedAreaId == area.id
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", row, "LEFT", 12, 0)
    label:SetWidth(140)
    label:SetJustifyH("LEFT")
    label:SetText(area.name or area.id)
    local gearButton = CreateFrame("Button", nil, row)
    gearButton:SetSize(16, 16)
    gearButton:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    gearButton:EnableMouse(true)
    local gearTexture = gearButton:CreateTexture(nil, "ARTWORK")
    gearTexture:SetAllPoints(gearButton)
    gearTexture:SetAtlas(RENAME_ATLAS, false)
    gearButton:SetScript("OnEnter", function(self) ShowHoverHint(self, "重命名区域") end)
    gearButton:SetScript("OnLeave", HideTooltip)
    gearButton:SetScript("OnClick", function()
      HideTooltip()
      OpenRenameDialog(area.id)
    end)
    gearButton:Hide()
    local deleteButton = CreateFrame("Button", nil, row)
    deleteButton:SetSize(16, 16)
    deleteButton:SetPoint("RIGHT", gearButton, "LEFT", -3, 0)
    deleteButton:EnableMouse(true)
    local deleteTexture = deleteButton:CreateTexture(nil, "ARTWORK")
    deleteTexture:SetAllPoints(deleteButton)
    deleteTexture:SetTexture(DELETE_TEXTURE)
    deleteButton:SetScript("OnEnter", function(self) ShowHoverHint(self, "删除区域") end)
    deleteButton:SetScript("OnLeave", HideTooltip)
    deleteButton:SetScript("OnClick", function()
      HideTooltip()
      OpenDeleteDialog(area.id)
    end)
    deleteButton:Hide()
    row._actionButton = gearButton
    row._deleteButton = deleteButton
    AddListRowVisuals(row)
    SetListRowSelected(row, selected, label)
    row._areaId = area.id
    row._name = label
    row:SetScript("OnClick", function()
      SelectView("area", area.id)
    end)
    BindListRowHover(row, label)
    ui.areaRows[#ui.areaRows + 1] = row
  end
  content:SetSize(180, math.max(1, #list * LIST_ROW_STEP + 4))
end

local function RefreshHomeSelected()
  if not ui.homeButton then return end
  SetListRowSelected(ui.homeButton, C.view == "pool", ui.homeText)
end

-- 选中区域联动运行时只读高亮；选技能池/无选中/窗口关闭/进入编辑模式时清掉。
local function SyncConfigHighlight(areaId)
  if type(ns.SetConfigHighlightArea) == "function" then
    ns.SetConfigHighlightArea(areaId)
  end
end

Refresh = function()
  if not C.frame then return end
  if ui.schemeDropdown and type(ui.schemeDropdown.GenerateMenu) == "function" then
    pcall(ui.schemeDropdown.GenerateMenu, ui.schemeDropdown)
  end
  if C.view == "area" and not CurrentArea() then
    C.view = "pool"
    C.selectedAreaId = nil
  end
  RefreshHomeSelected()
  BuildAreaRows()
  ui.poolCells = {}
  ui.displayHeader, ui.displayGrid, ui.shownTiles = nil, nil, {}
  ui.hiddenHeader, ui.hiddenGrid, ui.hiddenTiles = nil, nil, {}
  ui.displayEmptySlot, ui.hiddenEmptySlot = nil, nil
  ui.dragMarker = nil
  ClearDynamic(ui.rightContent)
  if C.view == "pool" then BuildSkillPool() else BuildArea() end
  if ui.areaScroll and ui.areaScroll.SetVerticalScroll then ui.areaScroll:SetVerticalScroll(0) end
  if ui.rightScroll and ui.rightScroll.SetVerticalScroll then ui.rightScroll:SetVerticalScroll(0) end
  if ui.rightScroll and ui.rightScroll.UpdateScrollChildRect then pcall(ui.rightScroll.UpdateScrollChildRect, ui.rightScroll) end
  if ui.areaScroll and ui.areaScroll.UpdateScrollChildRect then pcall(ui.areaScroll.UpdateScrollChildRect, ui.areaScroll) end
  if ui.rightScrollBar and ui.rightScrollBar.Update then ui.rightScrollBar:Update() end
  local highlightAreaId = nil
  if C.frame:IsShown() and C.view == "area" then highlightAreaId = C.selectedAreaId end
  SyncConfigHighlight(highlightAreaId)
end

local function SetModalLayerTitle(titleText, descText, height, width)
  local host = ui.modalPanel
  width = width or MODAL_WIDTH
  host:SetSize(width, height)
  ClearDynamic(host)
  local title = Track(host, NewLabel(host, "GameFontHighlight", titleText or "", nil, width - 40))
  title:SetPoint("TOP", host, "TOP", 0, -20)
  title:SetJustifyH("CENTER")
  title:SetWordWrap(false)
  ui.modalTitle = title
  local desc = Track(host, NewLabel(host, "GameFontHighlightSmall", descText or "", COLOR.muted, width - 40))
  desc:SetPoint("TOPLEFT", host, "TOPLEFT", 20, -42)
  desc:SetJustifyH("LEFT")
  desc:SetWordWrap(true)
  return desc
end

local function FinishModalButtons(confirmText, confirmFn, cancelText, cancelFn)
  local host = ui.modalPanel
  local cancel = Track(host, NewButton(host, cancelText or "取消", MODAL_BUTTON_WIDTH, MODAL_BUTTON_HEIGHT,
    function()
      if cancelFn then cancelFn() else CloseDialog() end
    end))
  cancel:SetPoint("BOTTOMLEFT", host, "BOTTOM", 5, 18)
  local confirm = Track(host, NewButton(host, confirmText, MODAL_BUTTON_WIDTH, MODAL_BUTTON_HEIGHT, confirmFn))
  confirm:SetPoint("BOTTOMRIGHT", host, "BOTTOM", -5, 18)
  ui.modalConfirm = confirm
  ui.modalCancel = cancel
  return confirm
end

local function ModalError(text)
  local host = ui.modalPanel
  local err = Track(host, NewLabel(host, "GameFontNormalSmall", text or "", COLOR.error, host:GetWidth() - 40))
  err:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 20, 50)
  err:SetJustifyH("LEFT")
  return err
end

-- 名称框前端只做静默过滤：用户输入/粘贴/输入法上屏后立即去掉不合规字符并截到上限。
-- OnTextChanged 的 userInput 为 false 时是 SetText 等程序写入（例如旧名称预填），不在这里改动。
local function BindNameInput(box, sanitize, maxChars)
  box:SetMaxLetters(maxChars)
  box:SetScript("OnTextChanged", function(self, userInput)
    if not userInput or self._dingNameFiltering then return end
    if self.IsInIMECompositionMode and self:IsInIMECompositionMode() then return end
    local text = self:GetText() or ""
    local clean = sanitize(text)
    if clean == text then return end
    self._dingNameFiltering = true
    self:SetText(clean)
    self._dingNameFiltering = false
    if self.SetCursorPosition then self:SetCursorPosition(#clean) end
  end)
end

local function BuildCreateOrRenameDialog()
  local d = C.dialog
  local creating = d.kind == "create"
  local desc = SetModalLayerTitle(
    creating and "新建区域" or "重命名区域",
    creating and "填写名称并选择类型；类型创建后不可修改。" or "只修改区域名称，不影响类型和技能关联。",
    creating and 270 or 210)
  local host = ui.modalPanel
  local nameLabel = Track(host, NewLabel(host, "GameFontHighlightSmall", "区域名称", COLOR.muted))
  nameLabel:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -12)
  local box = Track(host, CreateFrame("EditBox", nil, host, "InputBoxTemplate"))
  box:SetSize(MODAL_WIDTH - 40, 28)
  box:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -6)
  box:SetAutoFocus(true)
  box:SetFontObject(GameFontHighlight or ChatFontNormal)
  box:SetTextInsets(8, 8, 4, 4)
  box:SetText(d.name or "")
  BindNameInput(box, N.SanitizeAreaInput, N.AREA_MAX_CHARS)
  box:SetScript("OnEnterPressed", function(self)
    d.name = self:GetText()
    ui.modalConfirm:GetScript("OnClick")(ui.modalConfirm)
  end)
  box:SetScript("OnEscapePressed", function(self)
    CloseDialog()
  end)
  box:HighlightText()
  ui.modalNameBox = box
  d.name = d.name or ""

  if creating then
    local typeLabel = Track(host, NewLabel(host, "GameFontHighlightSmall", "区域类型", COLOR.muted))
    typeLabel:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -12)
    local dropdown = Track(host, CreateFrame("DropdownButton", nil, host, "WowStyle1DropdownTemplate"))
    dropdown:SetSize(MODAL_WIDTH - 40, 30)
    dropdown:SetPoint("TOPLEFT", typeLabel, "BOTTOMLEFT", 0, -4)
    -- 与 CDM 的 LayoutDropdown 相同：SetupMenu + CreateRadio，菜单向左上展开。
    if type(AnchorUtil) == "table" and type(AnchorUtil.CreateAnchor) == "function" then
      dropdown:SetMenuAnchor(AnchorUtil.CreateAnchor("BOTTOMLEFT", dropdown, "TOPLEFT", 0, 0))
    end
    dropdown:SetDefaultText((TYPE_LABEL[d.areaType] or d.areaType) .. "区域")
    dropdown:SetupMenu(function(_, rootDescription)
      for _, areaTypeDef in ipairs(ns.AreaTypeDefs) do
        local areaType = areaTypeDef.value
        local optionType = areaType
        rootDescription:CreateRadio((TYPE_LABEL[optionType] or optionType) .. "区域",
          function(value) return d.areaType == (value or optionType) end,
          function(value)
            d.name = ui.modalNameBox and ui.modalNameBox:GetText() or d.name
            d.areaType = value or optionType
          end, optionType)
      end
    end)
    ui.areaTypeDropdown = dropdown
  end
  if d.error then ModalError(d.error) end
  FinishModalButtons("保存", function()
    local name = ui.modalNameBox and ui.modalNameBox:GetText() or ""
    if creating then
      local area, err = A.Create(name, d.areaType)
      if not area then d.name, d.error = name, err; BuildModal(); return end
      MarkConfigChanged()
      CloseDialog()
      C.view, C.selectedAreaId = "area", area.id
      Refresh()
    else
      local oldName = A.Find(d.areaId) and A.Find(d.areaId).name
      local ok, err = A.Rename(d.areaId, name)
      if not ok then d.name, d.error = name, err; BuildModal(); return end
      local renamed = A.Find(d.areaId)
      if renamed and renamed.name ~= oldName then MarkConfigChanged() end
      CloseDialog()
      Refresh()
    end
  end)
  if box.SetFocus then box:SetFocus() end
end

local function BuildDeleteDialog()
  local d = C.dialog
  local area = A.Find(d.areaId)
  if not area then CloseDialog(); return end
  local host = ui.modalPanel
  local desc = SetModalLayerTitle("删除区域", "删除后无法撤销；所有布局中的位置和显示配置也会一并删除。", 180)
  local text = Track(host, NewLabel(host, "GameFontHighlight",
    "确定删除「" .. tostring(area.name or area.id) .. "」？", COLOR.text, MODAL_WIDTH - 40))
  text:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -14)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(true)
  if d.error then ModalError(d.error) end
  FinishModalButtons("删除", function()
    local removedRefs = {}
    for _, assoc in ipairs(area.skills or {}) do
      removedRefs[#removedRefs + 1] = { skill = assoc.skill, mode = assoc.mode }
    end
    local before = A.List()
    local index
    for i, item in ipairs(before) do if item.id == d.areaId then index = i; break end end
    local previousArea = index and before[index - 1] or nil
    local followingArea = index and before[index + 1] or nil
    local ok, err = A.Delete(d.areaId)
    if not ok then d.error = err; BuildModal(); return end
    MarkConfigChanged()
    local nextArea = followingArea or previousArea
    if nextArea and A.Find(nextArea.id) then
      C.view, C.selectedAreaId = "area", nextArea.id
    else
      C.view, C.selectedAreaId = "pool", nil
    end
    CloseDialog()
    Refresh()
    HandleRemovedSoundRefs(removedRefs)
  end)
end

local function BuildSoundCleanupDialog()
  local d = C.dialog
  local entries = d and d.entries or {}
  if #entries == 0 then CloseDialog(); return end
  local host = ui.modalPanel
  local desc = SetModalLayerTitle("检测到相同技能配置",
    "当前方案的其他位置仍有相同技能和模式的提醒，这些配置共用音效。是否清掉这些提醒的音效？", 200)
  local count = Track(host, NewLabel(host, "GameFontHighlight",
    "受影响的配置：" .. tostring(#entries) .. " 项", COLOR.text, MODAL_WIDTH - 40))
  count:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  count:SetJustifyH("LEFT")
  FinishModalButtons("清掉全部音效", function()
    local changed = false
    for _, entry in ipairs(entries) do
      if SND.Get(entry.skill, entry.mode) then
        SND.Clear(entry.skill, entry.mode)
        changed = true
      end
    end
    if changed then MarkConfigChanged() end
    CloseDialog()
    ScheduleAreaRefresh()
  end, "保留音效")
end

local function ClearModalWidgets()
  ui.modalTitle = nil
  ui.modalNameBox = nil
  ui.modalConfirm = nil
  ui.modalCancel = nil
  ui.areaTypeDropdown = nil
  ui.modalImportBox = nil
  ui.modalExportBox = nil
end

BuildModal = function()
  if not C.dialog or not ui.modal or not ui.modalPanel then return end
  ClearModalWidgets()
  ClearDynamic(ui.modalPanel)
  if C.dialog.kind == "create" or C.dialog.kind == "rename" then
    BuildCreateOrRenameDialog()
  elseif C.dialog.kind == "delete" then
    BuildDeleteDialog()
  elseif C.dialog.kind == "sound_cleanup" then
    BuildSoundCleanupDialog()
  elseif type(C.dialog.kind) == "string" and C.dialog.kind:match("^scheme_") then
    BuildSchemeDialog()
  end
  ui.modal:Show()
  if ui.modal.Raise then pcall(ui.modal.Raise, ui.modal) end
  if ui.modalPanel then ui.modalPanel:Show() end
  if C.dialog and C.dialog.kind == "scheme_export" and ui.modalExportBox then
    local function focusExportBox()
      local box = ui.modalExportBox
      if not box or not C.dialog or C.dialog.kind ~= "scheme_export" then return end
      if ui.modalPanel and ui.modalPanel.IsShown and not ui.modalPanel:IsShown() then return end
      if box.SetFocus then pcall(box.SetFocus, box) end
      if box.HighlightText then pcall(box.HighlightText, box) end
    end
    if ui.modalExportBox.SetAutoFocus then
      pcall(ui.modalExportBox.SetAutoFocus, ui.modalExportBox, true)
    end
    focusExportBox()
    if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(0, focusExportBox) end
  end
end

CloseDialog = function()
  C.dialog = nil
  ClearModalWidgets()
  if ui.modalPanel then ClearDynamic(ui.modalPanel) end
  if ui.modal then ui.modal:Hide() end
end

OpenCreateDialog = function()
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  C.dialog = { kind = "create", areaType = ns.AreaType.SKILL, name = "" }
  BuildModal()
end

OpenRenameDialog = function(areaId)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  local area = A.Find(areaId)
  if not area then return end
  C.dialog = { kind = "rename", areaId = areaId, name = area.name or "" }
  BuildModal()
end

OpenDeleteDialog = function(areaId)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if not A.Find(areaId) then return end
  C.dialog = { kind = "delete", areaId = areaId }
  BuildModal()
end

OpenSoundCleanupDialog = function(entries)
  if type(entries) ~= "table" or #entries == 0 then return end
  C.dialog = { kind = "sound_cleanup", entries = entries }
  BuildModal()
end

C.ShowTransientError = function(message)
  if message and message ~= "" then print("|cff33ff99Ding|r " .. tostring(message)) end
end

local function SchemeHeaderText()
  local name = ""
  if type(UnitNameUnmodified) == "function" then
    local ok, value = pcall(UnitNameUnmodified, "player")
    if ok and type(value) == "string" then name = value end
  elseif type(UnitName) == "function" then
    name = UnitName("player") or ""
  end
  local format = rawget(_G, "COOLDOWN_VIEWER_SETTINGS_CHARACTER_LAYOUTS_HEADER")
  local text
  if type(format) == "string" then
    local ok, value = pcall(string.format, format, name)
    if ok and type(value) == "string" and value ~= "" then text = value end
  end
  if not text then text = name .. "专用" end
  if type(GetClassColoredTextForUnit) == "function" then
    local ok, value = pcall(GetClassColoredTextForUnit, "player", text)
    if ok and value then return value end
  end
  return text
end

local function SetSchemeMenuElementEnabled(button, enabled, reason)
  if not button or type(button.SetEnabled) ~= "function" then return end
  pcall(button.SetEnabled, button, enabled)
  if not enabled and reason and type(button.SetTooltip) == "function" then
    pcall(button.SetTooltip, button, function(tooltip)
      if type(GameTooltip_SetTitle) == "function" then pcall(GameTooltip_SetTitle, tooltip, reason) end
      if type(GameTooltip_AddErrorLine) == "function" then pcall(GameTooltip_AddErrorLine, tooltip, reason) end
    end)
  end
end

local function BuildSchemeMenu(dropdown, rootDescription)
  local names = S.GetNames()
  local count = #names
  local maxed = count >= S.MAX_SCHEMES
  local active = S.GetActiveName()
  if type(rootDescription.SetTag) == "function" then rootDescription:SetTag("MENU_DING_SCHEMES") end
  if type(rootDescription.CreateTitle) == "function" then
    rootDescription:CreateTitle(SchemeHeaderText())
  end
  for _, schemeName in ipairs(names) do
    local name = schemeName
    local layoutButton = rootDescription:CreateRadio(name,
      function() return S.GetActiveName() == name end,
      function() C.ApplySchemeSwitch(name) end, name)
    if layoutButton then
      if type(layoutButton.CreateButton) == "function" then
        local copyButton = layoutButton:CreateButton("复制方案", function() C.OpenSchemeCopyDialog(name) end)
        SetSchemeMenuElementEnabled(copyButton, not maxed, "最多 5 个方案。")
        layoutButton:CreateButton("重命名方案", function() C.OpenSchemeRenameDialog(name) end)
      end
      if type(layoutButton.DeactivateSubmenu) == "function" then layoutButton:DeactivateSubmenu() end
      if type(layoutButton.AddInitializer) == "function" and type(MenuTemplates) == "table" then
        layoutButton:AddInitializer(function(button, description, menu)
          local gear = MenuTemplates.AttachAutoHideGearButton and MenuTemplates.AttachAutoHideGearButton(button)
          if gear then
            if MenuTemplates.SetUtilityButtonLockedEnabledState then
              pcall(MenuTemplates.SetUtilityButtonLockedEnabledState, gear, true)
            end
            if MenuTemplates.SetUtilityButtonTooltipText then
              pcall(MenuTemplates.SetUtilityButtonTooltipText, gear, "重命名/复制方案")
            end
            if MenuTemplates.SetUtilityButtonAnchor and MenuVariants then
              pcall(MenuTemplates.SetUtilityButtonAnchor, gear, MenuVariants.GearButtonAnchor, button)
            end
            if MenuTemplates.SetUtilityButtonClickHandler then
              pcall(MenuTemplates.SetUtilityButtonClickHandler, gear, function()
                if description and description.ForceOpenSubmenu then description:ForceOpenSubmenu() end
              end)
            end
          end
          local deleteButton = MenuTemplates.AttachAutoHideCancelButton and MenuTemplates.AttachAutoHideCancelButton(button)
          if deleteButton then
            local canDelete = count > 1
            if MenuTemplates.SetUtilityButtonLockedEnabledState then
              pcall(MenuTemplates.SetUtilityButtonLockedEnabledState, deleteButton, canDelete)
            end
            if MenuTemplates.SetUtilityButtonTooltipText then
              pcall(MenuTemplates.SetUtilityButtonTooltipText, deleteButton,
                canDelete and "删除方案" or "至少保留一个方案")
            end
            if MenuTemplates.SetUtilityButtonAnchor and MenuVariants and gear then
              pcall(MenuTemplates.SetUtilityButtonAnchor, deleteButton, MenuVariants.CancelButtonAnchor, gear)
            end
            if MenuTemplates.SetUtilityButtonClickHandler then
              pcall(MenuTemplates.SetUtilityButtonClickHandler, deleteButton, function()
                if canDelete then C.OpenSchemeDeleteDialog(name) end
                if menu and menu.Close then menu:Close() end
              end)
            end
          end
        end)
      end
    end
  end
  if type(rootDescription.CreateDivider) == "function" then rootDescription:CreateDivider() end
  local plus = "+"
  if type(CreateAtlasMarkup) == "function" then
    local ok, mark = pcall(CreateAtlasMarkup, maxed and "editmode-new-layout-plus-disabled" or "editmode-new-layout-plus")
    if ok and type(mark) == "string" and mark ~= "" then plus = mark end
  end
  local newButton
  if type(rootDescription.CreateButton) == "function" then
    newButton = rootDescription:CreateButton(plus .. "新建方案", function()
      if not maxed then C.OpenSchemeCreateDialog() end
    end)
  end
  SetSchemeMenuElementEnabled(newButton, not maxed, "最多 5 个方案。")
  local importButton
  if type(rootDescription.CreateButton) == "function" then
    importButton = rootDescription:CreateButton("导入", function()
      if not maxed then C.OpenSchemeImportDialog() end
    end)
  end
  SetSchemeMenuElementEnabled(importButton, not maxed, "最多 5 个方案。")
  if type(rootDescription.CreateButton) == "function" then
    rootDescription:CreateButton("导出", function()
      C.OpenSchemeExportDialog()
    end)
  end
end

C.ApplySchemeSwitch = function(name)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if name == S.GetActiveName() then return end
  local ok, err = S.Switch(name)
  if not ok then C.ShowTransientError(err or "切换方案失败。"); return end
  CloseDialog()
  ClearDrag()
  HideTooltip()
  Refresh()
end

local function AcceptModal()
  if ui.modalConfirm and type(ui.modalConfirm.GetScript) == "function" then
    local handler = ui.modalConfirm:GetScript("OnClick")
    if type(handler) == "function" then handler(ui.modalConfirm) end
  end
end

local function BuildSchemeNameDialog()
  local d = C.dialog
  local creating = d.kind == "scheme_new"
  local copying = d.kind == "scheme_copy"
  local title = creating and "新建方案" or copying and "复制方案" or "重命名方案"
  local descText
  if creating then
    descText = "填写方案名称。新方案为空白方案。"
  elseif copying then
    descText = "复制「" .. tostring(d.sourceName) .. "」的全部区域和布局设置。"
  else
    descText = "只修改方案名称，不影响区域和布局设置。"
  end
  local desc = SetModalLayerTitle(title, descText, 210)
  local host = ui.modalPanel
  local nameLabel = Track(host, NewLabel(host, "GameFontHighlightSmall", "方案名称", COLOR.muted))
  nameLabel:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -12)
  local box = Track(host, CreateFrame("EditBox", nil, host, "InputBoxTemplate"))
  box:SetSize(MODAL_WIDTH - 40, 28)
  box:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -6)
  box:SetAutoFocus(true)
  box:SetFontObject(GameFontHighlight or ChatFontNormal)
  box:SetTextInsets(8, 8, 4, 4)
  box:SetText(d.name or "")
  BindNameInput(box, N.SanitizeSchemeInput, N.SCHEME_MAX_CHARS)
  box:SetScript("OnEnterPressed", function(self)
    d.name = self:GetText()
    AcceptModal()
  end)
  box:SetScript("OnEscapePressed", function() CloseDialog() end)
  box:HighlightText()
  ui.modalNameBox = box
  d.name = d.name or ""
  if d.error then ModalError(d.error) end
  FinishModalButtons("保存", function()
    local name = ui.modalNameBox and ui.modalNameBox:GetText() or ""
    local ok, err
    local changed
    if creating then
      ok, err = S.Create(name)
      changed = ok
    elseif copying then
      ok, err = S.Copy(d.sourceName, name)
      changed = ok
    else
      ok, err = S.Rename(d.sourceName, name)
      changed = ok and not S.Exists(d.sourceName)
    end
    if not ok then
      d.name = name
      d.error = err or "保存失败。"
      BuildModal()
      return
    end
    if changed then MarkConfigChanged() end
    CloseDialog()
    if creating then C.view, C.selectedAreaId = "pool", nil end
    Refresh()
  end)
end

local function BuildSchemeDeleteDialog()
  local d = C.dialog
  local desc = SetModalLayerTitle("删除方案",
    "删除后无法撤销；该方案里的区域、技能关联和各布局下的位置/显示设置都会删除。", 180)
  local host = ui.modalPanel
  local text = Track(host, NewLabel(host, "GameFontHighlight",
    "确定删除「" .. tostring(d.name) .. "」？", COLOR.text, MODAL_WIDTH - 40))
  text:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -14)
  text:SetJustifyH("LEFT")
  text:SetWordWrap(true)
  if d.error then ModalError(d.error) end
  FinishModalButtons("删除", function()
    local ok, err = S.Delete(d.name)
    if not ok then
      d.error = err or "删除失败。"
      BuildModal()
      return
    end
    MarkConfigChanged()
    CloseDialog()
    C.view, C.selectedAreaId = "pool", nil
    Refresh()
  end)
end

local function NewSchemeCodeBox(parent, width, height, text)
  local scroll = CreateFrame("ScrollFrame", nil, parent, "InputScrollFrameTemplate")
  scroll:SetSize(width, height)
  local editBox = scroll.EditBox
  if editBox then
    -- 原生 OnLoad 按创建时的初始宽度算 EditBox 宽度，这里 SetSize 后要补算。
    if editBox.SetWidth then editBox:SetWidth(width - 18) end
    if editBox.SetMaxLetters then editBox:SetMaxLetters(T.MAX_TEXT_LENGTH) end
    if editBox.SetFontObject then editBox:SetFontObject(ChatFontNormal or GameFontHighlight) end
    if editBox.SetTextInsets then editBox:SetTextInsets(8, 8, 4, 4) end
    editBox:SetText(text or "")
    if type(InputScrollFrame_OnTextChanged) == "function" then
      pcall(InputScrollFrame_OnTextChanged, editBox, false)
    elseif type(ScrollingEdit_OnTextChanged) == "function" then
      pcall(ScrollingEdit_OnTextChanged, editBox, scroll)
    end
  end
  if scroll.CharCount and scroll.CharCount.Hide then scroll.CharCount:Hide() end
  return scroll, editBox
end

local function BuildSchemeImportDialog()
  local d = C.dialog
  local parsed = d.phase == "parsed"
  local width = 460
  local desc = SetModalLayerTitle("导入方案",
    parsed and "核对方案名称后点击保存。" or "粘贴方案编码后点击导入。",
    parsed and 380 or 320, width)
  local host = ui.modalPanel
  local importLabel = Track(host, NewLabel(host, "GameFontHighlightSmall", "方案编码", COLOR.muted))
  importLabel:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -10)
  local scroll, box = NewSchemeCodeBox(host, width - 40, 150, d.text)
  Track(host, scroll)
  scroll:SetPoint("TOPLEFT", importLabel, "BOTTOMLEFT", 0, -6)
  if box then
    if parsed then
      if box.ClearFocus then box:ClearFocus() end
      if box.SetEnabled then box:SetEnabled(false) end
    else
      if box.SetAutoFocus then box:SetAutoFocus(true) end
      if box.SetFocus then box:SetFocus() end
    end
  end
  ui.modalImportBox = box
  if parsed then
    local nameLabel = Track(host, NewLabel(host, "GameFontHighlightSmall", "方案名称", COLOR.muted))
    nameLabel:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -10)
    local nameBox = Track(host, CreateFrame("EditBox", nil, host, "InputBoxTemplate"))
    nameBox:SetSize(width - 40, 28)
    nameBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -6)
    nameBox:SetAutoFocus(false)
    nameBox:SetFontObject(GameFontHighlight or ChatFontNormal)
    nameBox:SetTextInsets(8, 8, 4, 4)
    nameBox:SetText(d.name or "")
    BindNameInput(nameBox, N.SanitizeSchemeInput, N.SCHEME_MAX_CHARS)
    nameBox:SetScript("OnEnterPressed", function(self)
      d.name = self:GetText()
      AcceptModal()
    end)
    nameBox:SetScript("OnEscapePressed", function() CloseDialog() end)
    ui.modalNameBox = nameBox
    if nameBox.SetFocus then nameBox:SetFocus() end
  end
  d.text, d.name = d.text or "", d.name or ""
  if d.error then ModalError(d.error) end
  if parsed then
    FinishModalButtons("保存", function()
      local name = ui.modalNameBox and ui.modalNameBox:GetText() or d.name or ""
      d.name = name
      d.text = ui.modalImportBox and ui.modalImportBox:GetText() or d.text or ""
      d.error = nil
      local validName, nameErr = S.ValidateName(name)
      if not validName then
        d.error = nameErr or "方案名称无效。"
        BuildModal()
        return
      end
      if S.Count() >= S.MAX_SCHEMES then
        d.error = "最多 5 个方案。"
        BuildModal()
        return
      end
      local plan = d.plan
      if type(plan) ~= "table" or type(plan.payload) ~= "table" then
        d.error = "没有可导入的数据。"
        BuildModal()
        return
      end
      if plan.missing and #plan.missing > 0 then
        C.dialog = { kind = "scheme_missing", plan = plan, name = validName, text = d.text }
        BuildModal()
        return
      end
      local ok, applyErr = T.ApplyImport(plan, validName, false)
      if not ok then
        d.error = applyErr or "导入失败。"
        BuildModal()
        return
      end
      MarkConfigChanged()
      CloseDialog()
      Refresh()
    end)
  else
    FinishModalButtons("导入", function()
      local text = ui.modalImportBox and ui.modalImportBox:GetText() or d.text or ""
      d.text = text
      d.error = nil
      local plan, err = T.PlanImport(text)
      if not plan then
        d.error = err or "导入数据无效。"
        BuildModal()
        return
      end
      d.phase, d.plan, d.name = "parsed", plan, plan.payload.name
      BuildModal()
    end)
  end
end

local function BuildSchemeMissingDialog()
  local d = C.dialog
  local missing = d.plan and d.plan.missing or {}
  local shown = missing
  local extra = 0
  if #missing > 12 then
    shown = {}
    for i = 1, 12 do shown[i] = missing[i] end
    extra = #missing - 12
  end
  local list = table.concat(shown, "、")
  if extra > 0 then list = list .. " 等 " .. tostring(#missing) .. " 个" end
  local descText = "备份中包含以下当前角色没有的原生布局：\n" .. list
    .. "\n\n选择「忽略并导入」会丢弃这些布局下的 Ding 位置和显示设置，其余内容导入为新方案「"
    .. tostring(d.name) .. "」。"
  local desc = SetModalLayerTitle("缺少原生布局", descText, 300, 420)
  if d.error then ModalError(d.error) end
  FinishModalButtons("忽略并导入", function()
    local ok, err = T.ApplyImport(d.plan, d.name, true)
    if not ok then
      d.error = err or "导入失败。"
      BuildModal()
      return
    end
    MarkConfigChanged()
    CloseDialog()
    Refresh()
  end, "不导入", function()
    C.dialog = {
      kind = "scheme_import", phase = "parsed",
      text = d.text or "", name = d.name or "", plan = d.plan, error = nil,
    }
    BuildModal()
  end)
end

local function BuildSchemeExportDialog()
  local width = 460
  local desc = SetModalLayerTitle("导出方案", "已全选，按 Ctrl+C 复制到剪贴板。", 340, width)
  local host = ui.modalPanel
  local label = Track(host, NewLabel(host, "GameFontHighlightSmall", "方案编码", COLOR.muted))
  label:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -10)
  local text, err = T.ExportScheme(S.GetActiveName())
  local scroll, box = NewSchemeCodeBox(host, width - 40, 180, text or "")
  Track(host, scroll)
  scroll:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
  if box then
    if box.SetFocus then box:SetFocus() end
    if box.HighlightText then box:HighlightText() end
  end
  ui.modalExportBox = box
  if err then
    local errorLabel = Track(host, NewLabel(host, "GameFontNormalSmall", err or "导出失败。", COLOR.error, width - 40))
    errorLabel:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 20, 50)
  end
  local close = Track(host, NewButton(host, "关闭", MODAL_BUTTON_WIDTH, MODAL_BUTTON_HEIGHT, function() CloseDialog() end))
  close:SetPoint("BOTTOM", host, "BOTTOM", 0, 18)
  ui.modalConfirm = close
end

BuildSchemeDialog = function()
  if not C.dialog then return end
  if C.dialog.kind == "scheme_delete" then
    BuildSchemeDeleteDialog()
  elseif C.dialog.kind == "scheme_import" then
    BuildSchemeImportDialog()
  elseif C.dialog.kind == "scheme_missing" then
    BuildSchemeMissingDialog()
  elseif C.dialog.kind == "scheme_export" then
    BuildSchemeExportDialog()
  else
    BuildSchemeNameDialog()
  end
end

OpenSchemeCreateDialog = function()
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if S.Count() >= S.MAX_SCHEMES then C.ShowTransientError("最多 5 个方案。"); return end
  C.dialog = { kind = "scheme_new", name = "" }
  BuildModal()
end

OpenSchemeCopyDialog = function(sourceName)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if not S.Exists(sourceName) then return end
  if S.Count() >= S.MAX_SCHEMES then C.ShowTransientError("最多 5 个方案。"); return end
  C.dialog = { kind = "scheme_copy", sourceName = sourceName, name = "" }
  BuildModal()
end

OpenSchemeRenameDialog = function(sourceName)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if not S.Exists(sourceName) then return end
  C.dialog = { kind = "scheme_rename", sourceName = sourceName, name = sourceName }
  BuildModal()
end

OpenSchemeDeleteDialog = function(name)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if not S.Exists(name) then return end
  if S.Count() <= 1 then C.ShowTransientError("至少保留一个方案。"); return end
  C.dialog = { kind = "scheme_delete", name = name }
  BuildModal()
end

OpenSchemeImportDialog = function()
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if S.Count() >= S.MAX_SCHEMES then C.ShowTransientError("最多 5 个方案。"); return end
  C.dialog = { kind = "scheme_import", phase = "input", text = "", name = "" }
  BuildModal()
end

OpenSchemeExportDialog = function()
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  C.dialog = { kind = "scheme_export" }
  BuildModal()
end

C.OpenSchemeCreateDialog = OpenSchemeCreateDialog
C.OpenSchemeCopyDialog = OpenSchemeCopyDialog
C.OpenSchemeRenameDialog = OpenSchemeRenameDialog
C.OpenSchemeDeleteDialog = OpenSchemeDeleteDialog
C.OpenSchemeImportDialog = OpenSchemeImportDialog
C.OpenSchemeExportDialog = OpenSchemeExportDialog

C.EnterEditMode = function()
  if ns.Areas.IsEditing() then
    C.Close()
    return
  end
  local frame = EditModeManagerFrame
  if not frame or type(ShowUIPanel) ~= "function" then
    C.ShowTransientError("当前客户端没有可用的编辑模式入口。")
    if ns.RecordErrorLog then ns.RecordErrorLog("init", "editmode", "ShowUIPanel(EditModeManagerFrame) 不可用") end
    return
  end
  if type(frame.CanEnterEditMode) == "function" then
    local canOk, canEnter = pcall(frame.CanEnterEditMode, frame)
    if not canOk or not canEnter then
      C.ShowTransientError("当前无法进入编辑模式。")
      return
    end
  end
  local ok, err = pcall(ShowUIPanel, frame)
  if not ok then
    C.ShowTransientError("进入编辑模式失败。")
    if ns.RecordErrorLog then ns.RecordErrorLog("init", "editmode", tostring(err)) end
    return
  end
  C.Close()
end

-- 配置窗口打开期间：隐藏真实运行时区域，只显示编辑模式那套只读预览。
local function StartConfigPreview()
  local E = ns.EditMode
  if E and type(E.SetConfigPreviewOpen) == "function" then
    E.SetConfigPreviewOpen(true)
  end
  if type(ns.HideAllDisplay) == "function" then
    pcall(ns.HideAllDisplay)
  end
end

-- 配置窗口关闭/自动隐藏后：撤掉只读预览，并让运行时区域按当前状态重新画出来。
local function StopConfigPreview()
  local E = ns.EditMode
  if E and type(E.SetConfigPreviewOpen) == "function" then
    E.SetConfigPreviewOpen(false)
  end
  SyncConfigHighlight(nil)
end

local function GetCdmSettingsFrame()
  return rawget(_G, "CooldownViewerSettings")
end

local function GetFrameBounds(frame)
  if not frame or type(frame.GetRect) ~= "function" then return nil end
  local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
  if not ok or type(left) ~= "number" or type(bottom) ~= "number"
      or type(width) ~= "number" or type(height) ~= "number" then return nil end
  return { left = left, bottom = bottom, right = left + width, top = bottom + height }
end

local function BoundsOverlap(a, b)
  if not a or not b then return false end
  return a.left < b.right and a.right > b.left and a.bottom < b.top and a.top > b.bottom
end

local function CaptureWindowPoint(frame)
  if not frame or type(frame.GetPoint) ~= "function" then return nil end
  local ok, point, relativeTo, relativePoint, x, y = pcall(frame.GetPoint, frame, 1)
  if not ok or type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then return nil end
  return { point = point, relativeTo = relativeTo or UIParent, relativePoint = relativePoint or point, x = x, y = y }
end

local function SameWindowPoint(a, b)
  if not a or not b then return false end
  return a.point == b.point and a.relativeTo == b.relativeTo and a.relativePoint == b.relativePoint
    and math.abs(a.x - b.x) <= 0.01 and math.abs(a.y - b.y) <= 0.01
end

local function ApplyWindowPoint(frame, saved)
  frame:ClearAllPoints()
  frame:SetPoint(saved.point, saved.relativeTo or UIParent, saved.relativePoint or saved.point, saved.x, saved.y)
end

local function RestoreDingWindowAvoidance()
  local avoid = C.windowAvoidance
  if not avoid then return end
  local f = C.frame
  if f and avoid.shifted and SameWindowPoint(CaptureWindowPoint(f), avoid.shifted) then
    ApplyWindowPoint(f, avoid.original)
  end
  C.windowAvoidance = nil
end

-- 避让只在两个窗口当前实际矩形重叠时发生；原生设置窗大小固定，右移量取 55 标签 + 8 间隔。
local function UpdateDingWindowAvoidance()
  local f = C.frame
  if not f or not f:IsShown() then return end
  local settings = GetCdmSettingsFrame()
  if not settings or type(settings.IsShown) ~= "function" or not settings:IsShown() then
    RestoreDingWindowAvoidance()
    return
  end
  local current = CaptureWindowPoint(f)
  local fBounds = GetFrameBounds(f)
  local sBounds = GetFrameBounds(settings)
  if not current or not fBounds or not sBounds then return end
  if not BoundsOverlap(fBounds, sBounds) then
    local avoid = C.windowAvoidance
    if avoid and not SameWindowPoint(current, avoid.shifted) then
      C.windowAvoidance = nil
    end
    return
  end
  local avoid = C.windowAvoidance
  local original = current
  if avoid and SameWindowPoint(current, avoid.shifted) then
    original = avoid.original
  end
  local topOffset = fBounds.top - sBounds.top
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", settings, "TOPRIGHT", CDM_AVOID_OFFSET, topOffset)
  local shifted = CaptureWindowPoint(f)
  if shifted then
    C.windowAvoidance = { original = original, shifted = shifted }
  end
end

local function EnsureCdmWindowHooks()
  if C._cdmWindowHooks then return end
  local settings = GetCdmSettingsFrame()
  if not settings or type(settings.HookScript) ~= "function" then return end
  C._cdmWindowHooks = true
  settings:HookScript("OnShow", function()
    if C.frame and C.frame:IsShown() then UpdateDingWindowAvoidance() end
  end)
  settings:HookScript("OnHide", function()
    RestoreDingWindowAvoidance()
  end)
end

local function EnsureFrame()
  if C.frame then return C.frame end
  -- 与原生 CooldownViewerSettings 使用同一套 ButtonFrameTemplate 外框与背景图集。
  local f = CreateFrame("Frame", "DingConfigFrame", UIParent, "ButtonFrameTemplate")
  f:SetPortraitToAsset("Interface\\AddOns\\Ding\\Media\\DingPortrait.tga")
  f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", WINDOW_LEFT, WINDOW_TOP)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  SetNativeTitle(f, "Ding")
  AddNativeBackground(f)
  f:Hide()
  C.frame = f
  if type(UISpecialFrames) == "table" then
    local found = false
    for _, name in ipairs(UISpecialFrames) do if name == "DingConfigFrame" then found = true; break end end
    if not found then UISpecialFrames[#UISpecialFrames + 1] = "DingConfigFrame" end
  end

  local close = f.CloseButton
  if not close then
    close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(32, 32)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
  end
  close:SetScript("OnClick", function() C.Close() end)
  ui.closeButton = close

  f:SetScript("OnHide", function()
    ClearDrag()
    CloseDialog()
    HideTooltip()
    StopConfigPreview()
    ShowConfigSavedNotice()
  end)

  -- 只留透明拖动区；标题和关闭按钮由 ButtonFrameTemplate 提供。
  local drag = CreateFrame("Frame", nil, f)
  drag:SetSize(WINDOW_WIDTH - 110, 30)
  drag:SetPoint("TOP", f, "TOP", -20, 0)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() f:StartMoving() end)
  drag:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

  local sidebar = CreateFrame("Frame", nil, f)
  local bodyHeight = BODY_HEIGHT
  sidebar:SetSize(SIDEBAR_WIDTH, bodyHeight)
  sidebar:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -BODY_TOP)
  ui.sidebar = sidebar

  -- 与 Settings 分类列表一致：普通可点击行 + Options_List_Hover / Options_List_Active 原生图集。
  local home = CreateFrame("Button", nil, sidebar)
  home:SetSize(180, LIST_ROW_HEIGHT)
  home:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 12, -12)
  home:EnableMouse(true)
  AddListRowVisuals(home)
  local homeText = home:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  homeText:SetPoint("LEFT", home, "LEFT", 12, 0)
  homeText:SetText("技能池")
  home:SetScript("OnClick", function() SelectView("pool") end)
  BindListRowHover(home, homeText)
  ui.homeButton, ui.homeText = home, homeText

  local section = NewLabel(sidebar, "GameFontNormalSmall", "区域", COLOR.gold)
  section:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 14, -48)
  local create = CreateFrame("Button", nil, sidebar)
  create:SetSize(16, 16)
  create:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -10, -48)
  create:EnableMouse(true)
  local plusTexture = create:CreateTexture(nil, "ARTWORK")
  plusTexture:SetAllPoints(create)
  plusTexture:SetAtlas("editmode-new-layout-plus", true)
  create:SetScript("OnClick", function()
    HideTooltip()
    OpenCreateDialog()
  end)
  create:SetScript("OnEnter", function(self) ShowHoverHint(self, "新建区域") end)
  create:SetScript("OnLeave", HideTooltip)
  ui.createButton = create

  ui.areaScroll, ui.areaListContent = NewScroll(sidebar, 180, bodyHeight - 84)
  ui.areaScroll:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, -74)

  local right = CreateFrame("Frame", nil, f)
  right:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + SIDEBAR_WIDTH + 16, -BODY_TOP)
  right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, BODY_BOTTOM)
  ui.rightHost = right
  ui.contentWidth = CONTENT_WIDTH

  -- 原生内嵌边框：作为右栏的轻量底板，置于滚动内容之下，不自绘色块。
  local inset = CreateFrame("Frame", nil, right, "InsetFrameTemplate")
  inset:SetAllPoints(right)
  local hostLevel = right:GetFrameLevel() or 1
  inset:SetFrameLevel(hostLevel)
  if inset.NineSlice and inset.NineSlice.SetFrameLevel then inset.NineSlice:SetFrameLevel(hostLevel) end
  ui.rightInset = inset

  ui.rightScroll, ui.rightContent = NewScroll(right, CONTENT_WIDTH + 20, RIGHT_SCROLL_HEIGHT)
  ui.rightScroll:SetPoint("TOPLEFT", right, "TOPLEFT", 10, -8)
  ui.rightScroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -8, 8)
  ui.rightScrollBar = AttachThinScrollBar(ui.rightScroll)

  -- 透明 footer 区域：视觉底部使用原生 NineSlice，不自绘底板或分隔线。
  local footer = CreateFrame("Frame", nil, f)
  footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, FOOTER_BOTTOM)
  footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, FOOTER_BOTTOM)
  footer:SetHeight(FOOTER_HEIGHT)
  footer:EnableMouse(true)
  ui.footer = footer

  local enter = NewButton(footer, "编辑模式", 112, FOOTER_HEIGHT, function() C.EnterEditMode() end)
  -- 与原生 CooldownViewerSettings.UndoButton 同位置：BOTTOMRIGHT 主窗，x=-3、y=4。
  enter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, FOOTER_BOTTOM)
  enter:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    pcall(function()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(NOTE_HINT_TEXT, 1, 1, 1, true)
      GameTooltip:Show()
    end)
  end)
  enter:SetScript("OnLeave", HideTooltip)
  ui.enterEditModeButton = enter

  local schemeDropdown = CreateFrame("DropdownButton", nil, footer, "WowStyle1DropdownTemplate")
  schemeDropdown:SetWidth(220)
  -- 与原生 CDM 的 LayoutDropdown 同样锚在主窗 BOTTOMLEFT (5, 3)。
  schemeDropdown:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 5, 3)
  if type(AnchorUtil) == "table" and type(AnchorUtil.CreateAnchor) == "function" then
    schemeDropdown:SetMenuAnchor(AnchorUtil.CreateAnchor("BOTTOMLEFT", schemeDropdown, "TOPLEFT", 0, 0))
  end
  schemeDropdown:SetupMenu(BuildSchemeMenu)
  ui.schemeDropdown = schemeDropdown

  -- footer 正上方的固定说明区：跨左右两栏，不属于右侧滚动内容，没有自己的底色。
  local notes = CreateFrame("Frame", nil, f)
  notes:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, NOTE_GAP)
  notes:SetSize(WINDOW_WIDTH - 32, NOTE_HEIGHT)
  ui.notes = notes
  local noteText = notes:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  noteText:SetPoint("TOPLEFT", notes, "TOPLEFT", 0, 0)
  noteText:SetWidth(WINDOW_WIDTH - 32)
  noteText:SetJustifyH("LEFT")
  noteText:SetWordWrap(true)
  noteText:SetTextColor(COLOR.muted[1], COLOR.muted[2], COLOR.muted[3])
  noteText:SetText(FOOTER_CONCEPT_TEXT)
  ui.noteText = noteText
  local noteHint = notes:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  noteHint:SetPoint("TOPLEFT", noteText, "BOTTOMLEFT", 0, 0)
  noteHint:SetWidth(WINDOW_WIDTH - 32)
  noteHint:SetJustifyH("RIGHT")
  noteHint:SetWordWrap(true)
  noteHint:SetTextColor(COLOR.gold[1], COLOR.gold[2], COLOR.gold[3])
  noteHint:SetText(NOTE_HINT_TEXT)
  ui.noteHintText = noteHint
  local noteDivider = notes:CreateTexture(nil, "ARTWORK")
  noteDivider:SetTexture(DIVIDER_TEXTURE)
  noteDivider:SetSize(WINDOW_WIDTH - 32, 8)
  noteDivider:SetPoint("TOPLEFT", notes, "TOPLEFT", 0, 6)
  noteDivider:SetAlpha(0.6)
  ui.notesDivider = noteDivider

  -- 仅拖动期间显示并接收 OnUpdate / GLOBAL_MOUSE_UP；结束时由 ClearDrag 立即卸载。
  local dragMonitor = CreateFrame("Frame", nil, f)
  dragMonitor:Hide()
  dragMonitor:SetScript("OnUpdate", function()
    if C.drag then UpdateDrag() end
  end)
  dragMonitor:SetScript("OnEvent", function(_, event, button)
    if event == "GLOBAL_MOUSE_UP" then HandleGlobalMouseUp(button) end
  end)
  ui.dragMonitor = dragMonitor

  local modal = CreateFrame("Frame", nil, f)
  modal:SetAllPoints(f)
  modal:EnableMouse(true)
  modal:SetFrameStrata("DIALOG")
  if modal.SetToplevel then modal:SetToplevel(true) end
  modal:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
  modal:Hide()
  local panel = CreateFrame("Frame", nil, modal)
  panel:SetSize(MODAL_WIDTH, 260)
  panel:SetPoint("CENTER")
  panel:EnableMouse(true)
  local border = CreateFrame("Frame", nil, panel, "DialogBorderTemplate")
  border:SetAllPoints(panel)
  local background = panel:CreateTexture(nil, "BACKGROUND")
  background:SetPoint("TOPLEFT", panel, "TOPLEFT", 7, -7)
  background:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -7, 7)
  background:SetColorTexture(0.045, 0.04, 0.035, 1)
  ui.modalBackground = background
  ui.modalBorder = border
  ui.modal, ui.modalPanel = modal, panel

  return f
end

local function EnsureEditModeHook()
  if C._enterHooked then return end
  local lib = ns.EditMode and ns.EditMode.library
  if lib and type(lib.RegisterCallback) == "function" then
    C._enterHooked = true
    lib:RegisterCallback("enter", function()
      if C.frame and C.frame:IsShown() then C.Close() end
    end)
  end
end

function C.Open()
  if A.IsEditing() then
    C.ShowTransientError("请先退出编辑模式，再打开 Ding 配置。")
    return false
  end
  local f = EnsureFrame()
  EnsureEditModeHook()
  if f:IsShown() then
    if f.Raise then pcall(f.Raise, f) end
    return true
  end
  C.view, C.selectedAreaId, C.dialog = "pool", nil, nil
  C.changed = false
  EnsureCdmWindowHooks()
  StartConfigPreview()
  f:Show()
  UpdateDingWindowAvoidance()
  Refresh()
  return true
end

function C.Close()
  ClearDrag()
  CloseDialog()
  StopConfigPreview()
  if C.frame then C.frame:Hide() end
  ShowConfigSavedNotice()
  HideTooltip()
end

local function DismissSettingsPanel()
  local panel = rawget(_G, "SettingsPanel")
  if panel and type(panel.IsShown) == "function" and panel:IsShown()
      and type(HideUIPanel) == "function" then
    pcall(HideUIPanel, panel)
  end
end

local function BuildSettingsPage()
  local page = CreateFrame("Frame", "DingSettingsPage")
  page:SetSize(580, 600)

  local intro = NewLabel(page, "GameFontHighlight",
    "Ding 是一款战斗提醒插件：它会根据战斗状态、目标、资源和技能状态，在屏幕指定位置提示你此刻需要关注的技能。\n"
    .. "Ding 的界面沿用暴雪原生风格，交互参考暴雪 CDM，简单易用。", nil, 560)
  intro:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
  intro:SetJustifyH("LEFT")
  intro:SetWordWrap(true)

  local areaTitle = NewLabel(page, "GameFontNormalLarge", "区域管理", COLOR.gold)
  areaTitle:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -20)
  local areaText = NewLabel(page, "GameFontHighlight",
    "要显示提醒，需要先在左侧新增区域并选择区域类型，再到右侧把需要监控的技能和监控类型从「不显示」拖入「显示」。完成配置后，满足条件的提醒才会显示。\n\n"
    .. "区域支持新增、重命名和删除，可以按自己的习惯创建多个区域，分别管理不同提醒；\n\n"
    .. "每个区域的提醒内容、图标样式、位置和显隐均可独立设置，并可在编辑模式中与暴雪原生框体一起布局。每个角色还可保存多套方案，支持复制、重命名和导入导出。\n\n"
    .. "区域分为技能区域、追踪区域和目标区域。受暴雪原生接口限制，不同监控类型的实现方式不同，无法放在同一个区域内监控，因此需要根据要监控的内容选择对应的区域类型。", nil, 560)
  areaText:SetPoint("TOPLEFT", areaTitle, "BOTTOMLEFT", 0, -8)
  areaText:SetJustifyH("LEFT")
  areaText:SetWordWrap(true)

  local skillTitle = NewLabel(page, "GameFontNormalLarge", "区域与技能", COLOR.gold)
  skillTitle:SetPoint("TOPLEFT", areaText, "BOTTOMLEFT", 0, -20)
  local skillText = NewLabel(page, "GameFontHighlight",
    "在这里新增、重命名和删除区域，也可以直接在聊天框输入 /ding 打开配置窗口", nil, 560)
  skillText:SetPoint("TOPLEFT", skillTitle, "BOTTOMLEFT", 0, -8)
  skillText:SetJustifyH("LEFT")
  skillText:SetWordWrap(true)
  local open = NewButton(page, "配置界面", 160, 28, function()
    DismissSettingsPanel()
    C.Open()
  end)
  open:SetPoint("TOPLEFT", skillText, "BOTTOMLEFT", 0, -12)

  local editTitle = NewLabel(page, "GameFontNormalLarge", "位置与图标", COLOR.gold)
  editTitle:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -24)
  local editText = NewLabel(page, "GameFontHighlight",
    "在这里配置区域的位置和显隐、图标的对齐方式、尺寸、间距。", nil, 560)
  editText:SetPoint("TOPLEFT", editTitle, "BOTTOMLEFT", 0, -8)
  editText:SetJustifyH("LEFT")
  editText:SetWordWrap(true)
  local edit = NewButton(page, "编辑模式", 140, 28, function()
    DismissSettingsPanel()
    C.EnterEditMode()
  end)
  edit:SetPoint("TOPLEFT", editText, "BOTTOMLEFT", 0, -12)

  local hint = NewLabel(page, "GameFontDisableSmall",
    "快捷键：在「设置选项 → 快捷键设置 → 插件 → Ding」里为「显示/隐藏配置窗口」绑定按键。", COLOR.muted, 560)
  hint:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -20)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)

  C.settingsIntro = intro
  C.settingsAreaTitle = areaTitle
  C.settingsAreaText = areaText
  C.settingsSkillTitle = skillTitle
  C.settingsSkillText = skillText
  C.settingsEditTitle = editTitle
  C.settingsEditText = editText
  C.settingsOpenButton = open
  C.settingsEditButton = edit
  C.settingsHint = hint
  return page
end

function C.InitConfigSettings()
  if C._settingsRegistered then return true end
  if C._settingsFailed then return false end
  if type(Settings) ~= "table" or type(Settings.RegisterCanvasLayoutCategory) ~= "function"
      or type(Settings.RegisterAddOnCategory) ~= "function" then
    return false
  end

  local page = BuildSettingsPage()
  local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, page, "Ding")
  if not ok or not category then
    C._settingsFailed = true
    if ns.RecordErrorLog then ns.RecordErrorLog("init", "settings", tostring(category)) end
    return false
  end
  local addOk, addErr = pcall(Settings.RegisterAddOnCategory, category)
  if not addOk then
    C._settingsFailed = true
    if ns.RecordErrorLog then ns.RecordErrorLog("init", "settings", tostring(addErr)) end
    return false
  end
  C.settingsPage, C.settingsCategory = page, category
  C._settingsRegistered = true
  return true
end

ns.InitConfigSettings = C.InitConfigSettings

BINDING_HEADER_DING = "Ding"
BINDING_NAME_DING_OPEN_CONFIG = "显示/隐藏配置窗口"
function Ding_OpenConfigFromBinding()
  local config = ns.Config
  if not config then return false end
  if config.frame and config.frame:IsShown() then
    config.Close()
    return true
  end
  if config.Open then return config.Open() end
  return false
end

C.Refresh = Refresh

function C.OnLearnedChanged()
  if C.frame and C.frame:IsShown() then
    ClearDrag()
    Refresh()
  end
end

return C
