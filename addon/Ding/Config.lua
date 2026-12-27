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
local SHOW_SORT_HINT = {
  [ns.AreaType.SKILL] = "左右拖动图标可调整顺序：最左侧优先级最高，越往右优先级越低；超出显示数量上限时，只显示靠前的图标",
}
local MODE_LABEL = {}
for _, def in ipairs(ns.ModeDefs) do MODE_LABEL[def.value] = def.label end
local function SkillModeData(skill, mode)
  local data = type(skill) == "table" and type(skill.modes) == "table" and skill.modes[mode]
  if type(data) == "table" then return data end
end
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

local ICON_SIZE = 42
local ICON_GAP = 4
local GRID_COLS = 8
local GRID_COL_STEP = ICON_SIZE + ICON_GAP
local GRID_W = GRID_COLS * ICON_SIZE + (GRID_COLS - 1) * ICON_GAP
local ROW_PADDING = 8
local GROUP_GAP = 18
local HEADER_TO_GRID = 15
local WINDOW_WIDTH, WINDOW_HEIGHT = 430, 609
local WINDOW_LEFT, WINDOW_TOP = 16, -116
local CDM_AVOID_OFFSET = 63 -- 原生设置窗右伸标签页 55 + 8 间隔
local CONTENT_WIDTH = 402
local PAGE_LEFT = 12
local PAGE_TOP = 24
local PAGE_HEIGHT = 556
local INSET_TOP = 60
local HEADER_TOP_PADDING = 12
local SCROLL_TOP_IN_PAGE = INSET_TOP + HEADER_TOP_PADDING - PAGE_TOP -- 48
local SCROLL_H = PAGE_HEIGHT - SCROLL_TOP_IN_PAGE -- 508
local HOME_SECTION_TOP = 0
local HOME_HEADER_H = 21
local HEADER_SHORT_W = 368
local SCROLLBAR_WIDTH = 8
-- 标题条在窗口去掉右侧红框整列（滚动条 8 + 其右侧留白 16 = 24）后的 406 宽内居中：
-- (430 - 24 - 368) / 2 = 19（窗口坐标），换算成内容 page 坐标再减 PAGE_LEFT(12) → 7。
local HEADER_RIGHT_GUTTER_W = 24
local HEADER_LEFT = (WINDOW_WIDTH - HEADER_RIGHT_GUTTER_W - HEADER_SHORT_W) / 2 - PAGE_LEFT
-- 技能网格与标题条共用同一居中基准：窗口去掉右侧红框整列后的 406 宽，再减 PAGE_LEFT。
local GRID_LEFT = (WINDOW_WIDTH - HEADER_RIGHT_GUTTER_W - GRID_W) / 2 - PAGE_LEFT
local SKILL_LABEL_FONT = 14
local HOME_LABEL_GAP = 4
local AREA_LABEL_W = 46
local COMPACT_ICON_SIZE = 28
local COMPACT_ICON_GAP = 2
local COMPACT_ROW_H = 28
local COMPACT_ROW_CENTER_Y = 20.5
local TAB_GLYPH_FONT_SIZE = 15
local TAB_GLYPH_OFFSETS = {
  ["次"] = { -2, 0 },
  ["追"] = { -2, 0 },
  ["目"] = { -3.5, 1.0 },
  ["重"] = { -2, 0 },
}
local TAB_GLYPH_OFFSET_DEFAULT = { -2, 0 }
-- 右侧竖排标签的几何与拖动参数：建标签、拖动落点、列范围和缓动共用这一份。
local TAB = {
  SIZE = 55, GAP = 3, TOP = -28,
  PLUS_SCALE = 40 / 55, SLIDE_TIME = 0.15,
  COLUMN_PAD_X = 12, COLUMN_PAD_Y = 8, RAISED_LEVEL = 10,
}
local DELETE_ICON_SIZE = 20
local RENAME_ICON_SIZE = 24
local ACTION_ICON_GAP = 4
local ACTION_ICON_RIGHT = 2
local FONT = "Fonts\\ARKai_T.ttf"
local DELETE_TEXTURE = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local MODAL_WIDTH = 360
local MODAL_BUTTON_WIDTH = 130
local MODAL_BUTTON_HEIGHT = 22

local COLOR = {
  gold = { 1.00, 0.82, 0.00 },
  text = { 0.96, 0.94, 0.88 },
  white = { 1.00, 1.00, 1.00 },
  muted = { 0.70, 0.68, 0.63 },
  error = { 1.00, 0.35, 0.30 },
}
local MODE_COLOR = {
  ready = { 0x94 / 255, 0xdb / 255, 0x9e / 255 },
  cooldown = { 0x8f / 255, 0xc7 / 255, 0xf5 / 255 },
  missing = { 0xf2 / 255, 0xc2 / 255, 0x73 / 255 },
  selfbuff = { 0xc7 / 255, 0xa8 / 255, 0xf5 / 255 },
  targetdebuff = { 0xf5 / 255, 0x94 / 255, 0x85 / 255 },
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

local function NewLabel(parent, font, text, color, width)
  local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  if width then label:SetWidth(width) end
  if text then label:SetText(text) end
  if color then label:SetTextColor(color[1], color[2], color[3]) end
  return label
end

local function PlayUISound(key)
  if type(PlaySound) == "function" and type(SOUNDKIT) == "table" then
    local id = SOUNDKIT[key]
    if id then pcall(PlaySound, id) end
  end
end

local function NewButton(parent, text, width, height, onClick)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, height)
  button:SetText(text)
  if onClick then
    button:SetScript("OnClick", function(self, ...)
      PlayUISound("IG_MAINMENU_OPTION_CHECKBOX_ON")
      return onClick(self, ...)
    end)
  end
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

local function Utf8CharCount(s)
  local i, count = 1, 0
  while i <= #s do
    local b = s:byte(i)
    if b >= 0xF0 then i = i + 4
    elseif b >= 0xE0 then i = i + 3
    elseif b >= 0xC0 then i = i + 2
    else i = i + 1 end
    count = count + 1
  end
  return count
end

local function Utf8Prefix(s, n)
  local i, count = 1, 0
  while count < n and i <= #s do
    local b = s:byte(i)
    if b >= 0xF0 then i = i + 4
    elseif b >= 0xE0 then i = i + 3
    elseif b >= 0xC0 then i = i + 2
    else i = i + 1 end
    count = count + 1
  end
  return s:sub(1, i - 1)
end

-- 右侧标签取名称第一个字符（汉字/字母/数字/-/_ 一律按名称原样），跳过旧存档可能带有的前导空白。
local function FirstChar(s)
  if type(s) ~= "string" then return nil end
  local first = Utf8Prefix(s:match("^%s*(.-)$") or "", 1)
  if first == "" then return nil end
  return first
end

local function SplitLabelText(name)
  if type(name) ~= "string" then return name end
  if name:find("\n", 1, true) then return name end
  local n = Utf8CharCount(name)
  if n < 4 or n > 6 then return name end
  local headLen = n == 6 and 3 or 2
  local head = Utf8Prefix(name, headLen)
  return head .. "\n" .. name:sub(#head + 1)
end
C.SplitLabelText = SplitLabelText

local function NewConfigScrollPage(parent)
  local page = CreateFrame("Frame", nil, parent)
  page:SetSize(CONTENT_WIDTH, PAGE_HEIGHT)
  page:SetPoint("TOPLEFT", parent, "TOPLEFT", PAGE_LEFT, -PAGE_TOP)
  page:SetFrameLevel(parent:GetFrameLevel() + 3)

  local fixedHead = CreateFrame("Frame", nil, page)
  fixedHead:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
  fixedHead:SetSize(CONTENT_WIDTH, SCROLL_TOP_IN_PAGE)
  fixedHead:SetFrameLevel(page:GetFrameLevel() + 3)

  local scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -SCROLL_TOP_IN_PAGE)
  scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  scroll:SetSize(CONTENT_WIDTH, SCROLL_H)
  scroll:EnableMouseWheel(true)
  local bar = scroll.ScrollBar
  if bar then
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", -SCROLLBAR_WIDTH, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", -SCROLLBAR_WIDTH, 0)
    bar:SetSize(SCROLLBAR_WIDTH, SCROLL_H)
    bar:SetHideIfUnscrollable(false)
    bar:SetHideTrackIfThumbExceedsTrack(true)
  end

  local content = CreateFrame("Frame", nil, scroll)
  content:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
  content:SetSize(CONTENT_WIDTH, SCROLL_H)
  scroll:SetScrollChild(content)
  return page, fixedHead, scroll, content
end

local function GridHeight(rows, cellH)
  return rows * cellH + math.max(rows - 1, 0) * ROW_PADDING
end

local function PlaceGridCells(grid, cells, cellH)
  local rowStep = cellH + ROW_PADDING
  for i, cell in ipairs(cells) do
    local col = (i - 1) % GRID_COLS
    local row = math.floor((i - 1) / GRID_COLS)
    cell:SetSize(ICON_SIZE, cellH)
    cell:SetPoint("TOPLEFT", grid, "TOPLEFT", col * GRID_COL_STEP, -row * rowStep)
  end
end

local function ReflowRowCaptions(cells, row)
  local items = {}
  for col = 0, GRID_COLS - 1 do
    local cell = cells[row * GRID_COLS + col + 1]
    if cell then
      local base = col * GRID_COL_STEP + ICON_SIZE / 2
      items[#items + 1] = { cell = cell, w = cell._captionW, base = base, cx = base }
    end
  end
  for _ = 1, 32 do
    local moved = false
    for i = 1, #items - 1 do
      local a, b = items[i], items[i + 1]
      local need = (a.w + b.w) / 2 + HOME_LABEL_GAP
      local d = need - (b.cx - a.cx)
      if d > 0.01 then
        a.cx = a.cx - d / 2
        b.cx = b.cx + d / 2
        moved = true
      end
    end
    if not moved then break end
  end
  local first, last = items[1], items[#items]
  local clamp
  if first and first.cx - first.w / 2 < 0 then
    clamp = -(first.cx - first.w / 2)
  elseif last and last.cx + last.w / 2 > CONTENT_WIDTH then
    clamp = CONTENT_WIDTH - (last.cx + last.w / 2)
  end
  if clamp then
    for i = 1, #items do items[i].cx = items[i].cx + clamp end
  end
  return items
end

local function NewCompactLabel(parent, text)
  local label = parent:CreateFontString(nil, "OVERLAY")
  label:SetFont(FONT, 17, "")
  label:SetTextColor(COLOR.gold[1], COLOR.gold[2], COLOR.gold[3], 1)
  label:SetShadowOffset(1, -1)
  label:SetShadowColor(0, 0, 0, 1)
  label:SetText(text)
  return label
end

local CLASS_ICON_ATLAS_SUFFIX = {
  WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
  PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock",
  MONK = "Monk", DRUID = "Druid", DEMONHUNTER = "DemonHunter",
  DEATHKNIGHT = "DeathKnight", EVOKER = "Evoker",
}

local function SetClassIcon(texture, classToken, size, usePortraitIcon)
  texture:SetSize(size, size)
  local token = string.lower(tostring(classToken or ""))
  if token ~= "" then
    local suffix = CLASS_ICON_ATLAS_SUFFIX[string.upper(token)] or token
    -- 紧凑行 28×28 使用原生玩家框体职业头像：30×30 素材自带细圆框、无角饰，
    -- 小尺寸下轮廓比 128×128 的 classicon-atlas 清晰；首页标签仍用原 classicon。
    local atlas = usePortraitIcon
      and ("UI-HUD-UnitFrame-Player-Portrait-ClassIcon-" .. suffix)
      or ("classicon-" .. token)
    if texture.SetAtlas then
      local ok = pcall(texture.SetAtlas, texture, atlas, false)
      if ok then return end
    end
    texture:SetTexture("Interface\\Icons\\ClassIcon_" .. suffix)
    return
  end
  texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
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
C.tabDrag = nil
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

local function SetupHomeHeader()
  local head = ui.fixedHead
  local className, classToken = UnitClass("player")
  local compactName = Track(head, NewCompactLabel(head, className or ""))
  local compactTextW = compactName:GetStringWidth() or 0
  local compactRow = Track(head, CreateFrame("Frame", nil, head))
  compactRow:SetSize(COMPACT_ICON_SIZE + COMPACT_ICON_GAP + compactTextW, COMPACT_ROW_H)
  compactRow:SetPoint("CENTER", head, "TOP", 0, -COMPACT_ROW_CENTER_Y)
  local compactIcon = compactRow:CreateTexture(nil, "ARTWORK")
  compactIcon:SetPoint("LEFT", compactRow, "LEFT", 0, 0)
  SetClassIcon(compactIcon, classToken, COMPACT_ICON_SIZE, true)
  compactName:SetPoint("LEFT", compactIcon, "RIGHT", COMPACT_ICON_GAP, -2)
  ui.compactRow, ui.compactIcon, ui.compactName = compactRow, compactIcon, compactName
  ui.compactTextW, ui.compactW = compactTextW, COMPACT_ICON_SIZE + COMPACT_ICON_GAP + compactTextW
end

local function BuildSkillPool()
  SetupHomeHeader()
  local body = ui.rightContent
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

  ui.poolHeaders, ui.poolGrids, ui.poolEmptySlots, ui.poolCells = {}, {}, {}, {}
  ui.poolGroupOrder = {}
  local nextTop = HOME_SECTION_TOP
  local lastBottom = nextTop
  for _, group in ipairs(groups) do
    local groupId = group.id
    ui.poolGroupOrder[#ui.poolGroupOrder + 1] = groupId
    local skills = skillsByGroup[groupId] or {}
    local collapsed = PoolGroupCollapsed(groupId)
    local sectionHeader = Track(body, NewSectionHeader(body, group.label, collapsed,
      function() TogglePoolGroup(groupId) end))
    sectionHeader:SetPoint("TOPLEFT", body, "TOPLEFT", HEADER_LEFT, -nextTop)
    ui.poolHeaders[groupId] = sectionHeader
    local rows = math.ceil(#skills / GRID_COLS)
    local grid = Track(body, CreateFrame("Frame", nil, body))
    local gridTop = nextTop + HOME_HEADER_H + HEADER_TO_GRID
    grid:SetPoint("TOPLEFT", body, "TOPLEFT", GRID_LEFT, -gridTop)
    grid:SetSize(GRID_W, ICON_SIZE)
    grid:SetShown(not collapsed)
    ui.poolGrids[groupId] = grid
    local gridH = ICON_SIZE
    if not collapsed then
      if #skills == 0 then
        ui.poolEmptySlots[groupId] = Track(grid, NewEmptyModeSlot(grid))
      else
        local captionMax = 0
        local groupCells = {}
        for i, skill in ipairs(skills) do
          local cell = Track(grid, CreateFrame("Button", nil, grid))
          cell._dingTooltipSkill = skill
          local icon = cell:CreateTexture(nil, "ARTWORK")
          icon:SetSize(ICON_SIZE, ICON_SIZE)
          icon:SetPoint("TOP", cell, "TOP", 0, 0)
          icon:SetTexture(SkillIcon(skill))
          icon:SetDesaturated(not IsSkillLearned(skill))
          local caption = cell:CreateFontString(nil, "OVERLAY")
          caption:SetFont(FONT, SKILL_LABEL_FONT, "")
          caption:SetPoint("TOP", icon, "BOTTOM", 0, 0)
          caption:SetWidth(60)
          caption:SetJustifyH("CENTER")
          -- 实测本客户端 WordWrap=false 会忽略显式 \n；这里用显式换行 + true，
          -- 宽度保底为实测最宽行 + 2，保证唯一断点就是 SplitLabelText 插入的换行。
          caption:SetWordWrap(true)
          caption:SetText(SplitLabelText(skill.name or skill.id or ""))
          caption:SetTextColor(COLOR.white[1], COLOR.white[2], COLOR.white[3])
          local captionW = caption:GetStringWidth() or 0
          if captionW + 2 > 60 then caption:SetWidth(math.ceil(captionW) + 2) end
          local captionH = caption:GetStringHeight() or 0
          if captionH > captionMax then captionMax = captionH end
          cell._caption, cell._icon = caption, icon
          cell._captionW, cell._skillId = captionW, skill.id
          cell._index = i
          AddNativeHighlight(cell, icon)
          BindNativeHover(cell, nil, COLOR.white)
          groupCells[#groupCells + 1] = cell
          ui.poolCells[#ui.poolCells + 1] = cell
        end
        local cellH = ICON_SIZE + captionMax
        for row = 0, rows - 1 do
          local items = ReflowRowCaptions(groupCells, row)
          for _, item in ipairs(items) do
            item.cell._caption:SetPoint("TOP", item.cell._icon, "BOTTOM", item.cx - item.base, 0)
          end
        end
        PlaceGridCells(grid, groupCells, cellH)
        gridH = GridHeight(rows, cellH)
      end
    end
    grid:SetSize(GRID_W, gridH)
    if collapsed then
      lastBottom = nextTop + HOME_HEADER_H
      nextTop = lastBottom + 16
    else
      lastBottom = gridTop + gridH
      nextTop = lastBottom + GROUP_GAP
    end
  end
  ui.poolContentBottom = lastBottom + 16
  body:SetSize(CONTENT_WIDTH, math.max(SCROLL_H, ui.poolContentBottom))
end

local function SkillKey(skillId, mode)
  return tostring(skillId) .. "\0" .. tostring(mode)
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

NewSectionHeader = function(parent, text, collapsed, onToggle, tooltipText)
  local header = CreateFrame("Button", nil, parent, "ListHeaderThreeSliceTemplate")
  header:SetSize(HEADER_SHORT_W, HOME_HEADER_H)
  header:SetHeaderText(text)
  if GOLD_COLOR_OBJECT then
    header:SetTitleColor(false, GOLD_COLOR_OBJECT)
    header:SetTitleColor(true, GOLD_COLOR_OBJECT)
  end
  if header.UpdateCollapsedState then header:UpdateCollapsedState(collapsed) end
  header:SetClickHandler(function(_, button)
    if button == "LeftButton" then onToggle() end
  end)
  if tooltipText then
    header:SetScript("OnEnter", function(self) ShowHoverHint(self, tooltipText) end)
    header:SetScript("OnLeave", HideTooltip)
  end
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
  tile:RegisterForDrag("LeftButton")
  local skill = ns.GetSkill(skillId)
  local usable = skill and A.CanMonitor(area.type, skill, mode) or false
  local learned = skill ~= nil and IsSkillLearned(skill)
  local icon = tile:CreateTexture(nil, "ARTWORK")
  icon:SetSize(ICON_SIZE, ICON_SIZE)
  icon:SetPoint("TOP", tile, "TOP", 0, 0)
  icon:SetTexture(SkillIcon(skill))
  icon:SetDesaturated(not usable or not learned)
  local soundId = source == "shown" and usable and SND.Get(skillId, mode) or nil
  if soundId then
    local badge = tile:CreateTexture(nil, "OVERLAY")
    badge:SetTexture(SND.BADGE_TEXTURE)
    badge:SetSize(18, 18)
    badge:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, -1)
    tile._soundBadge = badge
  end
  tile._soundId = soundId
  local caption = tile:CreateFontString(nil, "OVERLAY")
  caption:SetFont(FONT, SKILL_LABEL_FONT, "")
  caption:SetPoint("TOP", icon, "BOTTOM", 0, 0)
  caption:SetWidth(AREA_LABEL_W)
  caption:SetJustifyH("CENTER")
  caption:SetWordWrap(true)
  if skill then caption:SetText(SplitLabelText(MODE_LABEL[mode] or tostring(mode)))
  else caption:SetText(SplitLabelText("失效")) end
  local textW = caption:GetStringWidth() or 0
  if textW + 2 > AREA_LABEL_W then caption:SetWidth(math.ceil(textW) + 2) end
  tile._captionW = textW
  if usable then
    local color = MODE_COLOR[mode] or COLOR.muted
    caption:SetTextColor(color[1], color[2], color[3])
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
  slot:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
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

local function BuildAreaHeader(area)
  local head = ui.fixedHead
  local title = Track(head, NewCompactLabel(head, area.name or area.id or ""))
  title:SetPoint("CENTER", head, "TOP", 0, -COMPACT_ROW_CENTER_Y)
  ui.areaTitle = title

  local typeLabel = Track(head, head:CreateFontString(nil, "OVERLAY"))
  typeLabel:SetFont(FONT, 13, "")
  typeLabel:SetTextColor(COLOR.white[1], COLOR.white[2], COLOR.white[3], 1)
  typeLabel:SetShadowOffset(1, -1)
  typeLabel:SetShadowColor(0, 0, 0, 1)
  typeLabel:SetText((TYPE_LABEL[area.type] or "") .. "区域")
  typeLabel:SetPoint("LEFT", title, "RIGHT", 2, -2)
  ui.areaTypeLabel = typeLabel

  local renameButton = Track(head, CreateFrame("Button", nil, head))
  renameButton:SetSize(RENAME_ICON_SIZE, RENAME_ICON_SIZE)
  renameButton:SetPoint("CENTER", head, "TOPRIGHT",
    -(RENAME_ICON_SIZE / 2 + ACTION_ICON_RIGHT), -COMPACT_ROW_CENTER_Y)
  local renameTexture = renameButton:CreateTexture(nil, "ARTWORK")
  renameTexture:SetAllPoints(renameButton)
  renameTexture:SetAtlas("Pencil-Icon", false)
  renameButton._icon = renameTexture
  renameButton:SetScript("OnEnter", function(self) ShowHoverHint(self, "重命名区域") end)
  renameButton:SetScript("OnLeave", HideTooltip)
  renameButton:SetScript("OnClick", function()
    HideTooltip()
    PlayUISound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    OpenRenameDialog(area.id)
  end)
  ui.renameButton = renameButton

  local deleteButton = Track(head, CreateFrame("Button", nil, head))
  deleteButton:SetSize(DELETE_ICON_SIZE, DELETE_ICON_SIZE)
  deleteButton:SetPoint("RIGHT", renameButton, "LEFT", -ACTION_ICON_GAP, 0)
  local deleteTexture = deleteButton:CreateTexture(nil, "ARTWORK")
  deleteTexture:SetAllPoints(deleteButton)
  deleteTexture:SetTexture(DELETE_TEXTURE)
  deleteButton._icon = deleteTexture
  deleteButton:SetScript("OnEnter", function(self) ShowHoverHint(self, "删除区域") end)
  deleteButton:SetScript("OnLeave", HideTooltip)
  deleteButton:SetScript("OnClick", function()
    HideTooltip()
    PlayUISound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    OpenDeleteDialog(area.id)
  end)
  ui.deleteButton = deleteButton
end

local function OrderedSkillsForHidden()
  local groups = skillGroupOrder
  local fallback = groups == nil
  if fallback then groups = { { id = GENERAL_GROUP_ID, label = GENERAL_GROUP_LABEL } } end
  local rank = {}
  for i, group in ipairs(groups) do rank[group.id] = i end
  local list = A.Skills()
  table.sort(list, function(a, b)
    local ra = rank[fallback and GENERAL_GROUP_ID or a.group] or 99
    local rb = rank[fallback and GENERAL_GROUP_ID or b.group] or 99
    if ra ~= rb then return ra < rb end
    if a.order ~= b.order then return (a.order or math.huge) < (b.order or math.huge) end
    return tostring(a.id) < tostring(b.id)
  end)
  return list
end

local function HideAreaSortHint()
  if C.frame and type(HelpTip) == "table" and type(HelpTip.Hide) == "function" then
    HelpTip:Hide(C.frame, SHOW_SORT_HINT[ns.AreaType.SKILL])
  end
end

local function ShowAreaSortHint(header)
  if not C.frame or type(HelpTip) ~= "table" or type(HelpTip.Show) ~= "function" then return end
  local text = SHOW_SORT_HINT[ns.AreaType.SKILL]
  if not text then return end
  HelpTip:Show(C.frame, {
    text = text,
    buttonStyle = HelpTip.ButtonStyle.GotIt,
    targetPoint = HelpTip.Point.BottomEdgeCenter,
    alignment = HelpTip.Alignment.Center,
    autoHideWhenTargetHides = true,
  }, header)
end

local function BuildArea()
  local area = CurrentArea()
  if not area then
    C.view = "pool"
    C.selectedAreaId = nil
    ClearDynamic(ui.fixedHead)
    BuildSkillPool()
    return
  end
  BuildAreaHeader(area)
  local body = ui.rightContent

  local list = area.skills or {}
  local present = {}
  for _, assoc in ipairs(list) do present[SkillKey(assoc.skill, assoc.mode)] = true end
  local allowed = {}
  for _, option in ipairs(A.EligibleOptions(area.type)) do
    allowed[SkillKey(option.skill.id, option.mode)] = option
  end
  local hiddenOptions = {}
  for _, skill in ipairs(OrderedSkillsForHidden()) do
    for _, modeDef in ipairs(ns.ModeDefs) do
      local key = SkillKey(skill.id, modeDef.value)
      if allowed[key] and not present[key] then
        hiddenOptions[#hiddenOptions + 1] = { skill = allowed[key].skill.id, mode = allowed[key].mode }
      end
    end
  end
  -- 已配置的条目全部显示（包括未学会的，灰显保留，学会后恢复显示）。
  local shownEntries = {}
  for i, assoc in ipairs(list) do
    shownEntries[#shownEntries + 1] = { skill = assoc.skill, mode = assoc.mode, index = i }
  end

  ui.shownTiles, ui.hiddenTiles = {}, {}
  ui.dragMarker = nil
  local nextTop = HOME_SECTION_TOP
  local lastBottom = nextTop
  local function FillSection(key, label, entries, source)
    local collapsed = AreaSectionCollapsed(area.id, key)
    local tip = key == "show" and SHOW_SORT_HINT[area.type] or nil
    local header = Track(body, NewSectionHeader(body, label, collapsed,
      function() ToggleAreaSection(area.id, key) end, tip))
    header:SetPoint("TOPLEFT", body, "TOPLEFT", HEADER_LEFT, -nextTop)
    local gridTop = nextTop + HOME_HEADER_H + HEADER_TO_GRID
    local grid = Track(body, CreateFrame("Frame", nil, body))
    grid:SetPoint("TOPLEFT", body, "TOPLEFT", GRID_LEFT, -gridTop)
    grid:SetShown(not collapsed)
    local tiles = {}
    local emptySlot
    local gridH = ICON_SIZE
    if #entries > 0 then
      local rows = math.ceil(#entries / GRID_COLS)
      if collapsed then
        gridH = GridHeight(rows, ICON_SIZE + 15)
      else
        local captionMax = 0
        for i, entry in ipairs(entries) do
          local tile = NewModeTile(grid, area, entry.skill, entry.mode, source, entry.index)
          tiles[i] = tile
          local h = tile._caption:GetStringHeight() or 0
          if h > captionMax then captionMax = h end
        end
        local cellH = ICON_SIZE + captionMax
        for row = 0, rows - 1 do
          local items = ReflowRowCaptions(tiles, row)
          for _, item in ipairs(items) do
            item.cell._caption:SetPoint("TOP", item.cell, "TOP", item.cx - item.base, -ICON_SIZE)
          end
        end
        PlaceGridCells(grid, tiles, cellH)
        gridH = GridHeight(rows, cellH)
      end
    elseif not collapsed then
      emptySlot = Track(grid, NewEmptyModeSlot(grid))
    end
    grid:SetSize(GRID_W, gridH)
    if collapsed then
      lastBottom = nextTop + HOME_HEADER_H
      nextTop = lastBottom + 16
    else
      lastBottom = gridTop + gridH
      nextTop = lastBottom + GROUP_GAP
    end
    return header, grid, tiles, emptySlot
  end

  local showHeader, showGrid, shownTiles, displayEmpty = FillSection("show", "显示", shownEntries, "shown")
  ui.displayHeader, ui.displayGrid, ui.shownTiles, ui.displayEmptySlot = showHeader, showGrid, shownTiles, displayEmpty
  local hiddenHeader, hiddenGrid, hiddenTiles, hiddenEmpty = FillSection("hidden", "不显示", hiddenOptions, "hidden")
  ui.hiddenHeader, ui.hiddenGrid, ui.hiddenTiles, ui.hiddenEmptySlot = hiddenHeader, hiddenGrid, hiddenTiles, hiddenEmpty

  local marker = Track(body, NewDragMarker(body))
  if marker.SetFrameLevel then marker:SetFrameLevel((body:GetFrameLevel() or 1) + 5) end
  ui.dragMarker = marker

  ui.areaContentBottom = lastBottom + 16
  body:SetSize(CONTENT_WIDTH, math.max(SCROLL_H, ui.areaContentBottom))
  if ui.sortHintAreaId == area.id and area.type == ns.AreaType.SKILL and C.frame:IsShown() then
    ui.sortHintAreaId = nil
    ShowAreaSortHint(showHeader)
  end
end

-- 选中区域联动运行时只读高亮；选技能池/无选中/窗口关闭/进入编辑模式时清掉。
local function SyncConfigHighlight(areaId)
  if type(ns.SetConfigHighlightArea) == "function" then
    ns.SetConfigHighlightArea(areaId)
  end
end

local PLUS_HINT_TEXT = "新建区域后配置区域内监控，点击这里新建第一个区域"

local function HidePlusHint()
  if C.frame and type(HelpTip) == "table" and type(HelpTip.Hide) == "function" then
    HelpTip:Hide(C.frame, PLUS_HINT_TEXT)
  end
end

local function ShowPlusHint(plus)
  if not C.frame or type(HelpTip) ~= "table" or type(HelpTip.Show) ~= "function" then return end
  -- HelpTip 作为 parent 的子级会继承缩放：parent 用未缩放的配置主窗，relativeRegion 传已缩放的＋标签。
  HelpTip:Show(C.frame, {
    text = PLUS_HINT_TEXT,
    buttonStyle = HelpTip.ButtonStyle.GotIt,
    targetPoint = HelpTip.Point.RightEdgeCenter,
    alignment = HelpTip.Alignment.Center,
    autoHideWhenTargetHides = true,
    onAcknowledgeCallback = function()
      if ui.plusTab == plus then ui.plusHintAcknowledged = true end
    end,
  }, plus)
end

local TabDrag = {}

local function ClearTabs()
  TabDrag.Drop()
  HidePlusHint()
  for _, tab in ipairs(ui.tabs or {}) do
    tab:Hide()
    tab:SetParent(nil)
  end
  ui.tabs = {}
  C.tabGlyphTexts = {}
end

local function BindSideTab(tab, handler, rightHandler)
  local function HandleMouseUp(self, button, upInside)
    if button == "LeftButton" then
      if upInside == false or C.tabDrag then return end
      handler(self)
    elseif button == "RightButton" then
      if upInside == false then return end
      if C.tabDrag then
        TabDrag.Cancel()
        return
      end
      if rightHandler then rightHandler(self) end
    end
  end
  if type(tab.SetCustomOnMouseUpHandler) == "function" then
    tab:SetCustomOnMouseUpHandler(HandleMouseUp)
  else
    tab:SetScript("OnMouseUp", function(self, button)
      if button == "LeftButton" and tab._dingDisabled then return end
      HandleMouseUp(self, button, true)
    end)
  end
end

local function OpenAreaTabMenu(tab)
  if type(MenuUtil) ~= "table" or type(MenuUtil.CreateContextMenu) ~= "function" then return end
  local areaId = tab and tab._areaId
  if not areaId then return end
  HideTooltip()
  MenuUtil.CreateContextMenu(tab, function(_, rootDescription)
    rootDescription:CreateButton("重命名", function()
      if A.Find(areaId) then OpenRenameDialog(areaId) end
    end)
    rootDescription:CreateButton("删除", function()
      if A.Find(areaId) then OpenDeleteDialog(areaId) end
    end)
  end)
end

local function MaskTabTooltip(tab)
  if tab and tab.HookScript then
    tab:HookScript("OnEnter", function()
      if C.tabDrag then HideTooltip() end
    end)
  end
end

local function UpdateSideTabs()
  ClearTabs()
  local tabs = ui.tabs
  local previous
  local className, classToken = UnitClass("player")
  local frame = C.frame

  local function NewTab(index)
    local tab = CreateFrame("Frame", nil, frame, "LargeSideTabButtonTemplate")
    tab:SetSize(TAB.SIZE, TAB.SIZE)
    if previous then
      tab:SetPoint("TOP", previous, "BOTTOM", 0, -TAB.GAP)
    else
      tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, TAB.TOP)
    end
    previous = tab
    tabs[index] = tab
    return tab
  end

  local home = NewTab(1)
  SetClassIcon(home.Icon, classToken, 32)
  home.tooltipText = "首页"
  BindSideTab(home, function() SelectView("pool") end)
  MaskTabTooltip(home)
  home:SetChecked(C.view == "pool")
  ui.homeTab = home

  local areaTabs = {}
  local areaCount = #A.List()
  if areaCount > 0 then ui.plusHintAcknowledged = nil end
  for i, area in ipairs(A.List()) do
    local tab = NewTab(1 + i)
    tab._areaId = area.id
    tab.tooltipText = area.name or area.id or ""
    local glyph = FirstChar(area.name)
    if glyph then
      tab.Icon:Hide()
      local label = tab:CreateFontString(nil, "OVERLAY")
      label:SetFont(FONT, TAB_GLYPH_FONT_SIZE, "")
      label:SetTextColor(COLOR.gold[1], COLOR.gold[2], COLOR.gold[3], 1)
      label:SetShadowOffset(1, -1)
      label:SetShadowColor(0, 0, 0, 1)
      label:SetJustifyH("CENTER")
      label:SetJustifyV("MIDDLE")
      local offset = TAB_GLYPH_OFFSETS[glyph] or TAB_GLYPH_OFFSET_DEFAULT
      label:SetPoint("CENTER", tab, "CENTER", offset[1], offset[2])
      label:SetText(glyph)
      tab._glyph = label
      C.tabGlyphTexts[#C.tabGlyphTexts + 1] = glyph
    else
      local fallback = ({ skill = "icon_cooldownmanager", track = "icon_trackedbuffs", target = "icon_buffreorder" })[area.type]
      tab.Icon:SetAtlas(fallback or "icon_cooldownmanager")
      tab.Icon:SetSize(32, 32)
    end
    areaTabs[#areaTabs + 1] = tab
    BindSideTab(tab, function()
      if A.Find(area.id) then SelectView("area", area.id) end
    end, function()
      OpenAreaTabMenu(tab)
    end)
    MaskTabTooltip(tab)
    tab:RegisterForDrag("LeftButton")
    tab:SetScript("OnDragStart", function(self) TabDrag.Start(self) end)
    tab:SetScript("OnDragStop", function() TabDrag.Stop() end)
    tab:SetChecked(C.view == "area" and C.selectedAreaId == area.id)
  end

  local lastTab = previous
  local plus = NewTab(2 + areaCount)
  -- 同款模板的边框是固定 55×60 贴图，SetSize 只会改命中区；整体 SetScale 才会连同图标等比缩小。
  plus:SetScale(TAB.PLUS_SCALE)
  plus:ClearAllPoints()
  plus:SetPoint("TOPLEFT", lastTab, "BOTTOMLEFT", 0, -TAB.GAP)
  plus:SetChecked(false) -- 模板的 SelectedTexture 默认可见；＋不是标签页，始终取消选中。
  ui.plusTab = plus
  ui.areaTabs = areaTabs
  plus.Icon:SetAtlas("editmode-new-layout-plus")
  plus.Icon:SetSize(18, 18)
  local atLimit = areaCount >= A.MAX_AREAS
  plus.tooltipText = atLimit and "最多 8 个区域。" or "新建区域"
  if atLimit then
    plus._dingDisabled = true
    if plus.SetMouseClickEnabled then plus:SetMouseClickEnabled(false) end
    plus.Icon:SetAlpha(0.5)
    plus.Icon:SetDesaturated(true)
  else
    BindSideTab(plus, function()
      HideTooltip()
      OpenCreateDialog()
    end)
  end
  MaskTabTooltip(plus)
  if areaCount == 0 and C.frame:IsShown() and not ui.plusHintAcknowledged then
    ShowPlusHint(plus)
  end
end

-- 区域标签拖动排序与缓动：独立于技能图标的 C.drag / ui.dragMonitor。
do
  local function SlotTop(slot)
    return TAB.TOP - slot * (TAB.SIZE + TAB.GAP)
  end

  -- ＋标签被 SetScale 缩小后，SetPoint 偏移也会按自身 scale 缩小；
  -- 这里按它原来的「最后一个区域标签 BOTTOMLEFT 向下 GAP」折算真实视觉顶边。
  local function PlusTop(count)
    return SlotTop(count) - TAB.SIZE - TAB.GAP * TAB.PLUS_SCALE
  end

  local function PlaceAtTop(tab, top, ownScale)
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", C.frame, "TOPRIGHT", 0, top / (ownScale or 1))
  end

  local function OrderedIdsWithSource(drag, pos)
    local ids = {}
    for _, id in ipairs(drag.order) do
      if id ~= drag.sourceId then ids[#ids + 1] = id end
    end
    table.insert(ids, pos, drag.sourceId)
    return ids
  end

  local function SetTargets(drag, pos, now)
    local ids = OrderedIdsWithSource(drag, pos)
    for i, id in ipairs(ids) do
      local item = drag.byAreaId[id]
      item.fromY, item.toY = item.y, SlotTop(i)
      item.animStart, item.animDur = now, TAB.SLIDE_TIME
    end
    local plus = drag.plusItem
    plus.fromY, plus.toY = plus.y, PlusTop(#ids)
    plus.animStart, plus.animDur = now, TAB.SLIDE_TIME
  end

  local function Advance(drag, now)
    for _, item in ipairs(drag.items) do
      if item.toY and (drag.phase ~= "dragging" or item ~= drag.sourceItem) then
        local t = 1
        if item.animDur and item.animDur > 0 then t = (now - item.animStart) / item.animDur end
        local y
        if t <= 0 then
          y = item.fromY
        elseif t >= 1 then
          y = item.toY
        else
          y = item.fromY + (item.toY - item.fromY) * (1 - (1 - t) ^ 3)
        end
        if item.y ~= y then
          item.y = y
          PlaceAtTop(item.frame, y, item == drag.plusItem and TAB.PLUS_SCALE or nil)
        end
      end
    end
  end

  -- 被拖标签中心离哪个区域槽位中心最近，就落在那个位置。
  local function NearestSlot(drag, centerY)
    local pos, bestDistance = drag.pos, math.huge
    for i = 1, #drag.order do
      local distance = math.abs(centerY - (SlotTop(i) - TAB.SIZE / 2))
      if distance < bestDistance then pos, bestDistance = i, distance end
    end
    return pos
  end

  local function BeginSettle(drag, targetPos, now)
    drag.pos = targetPos
    drag.phase = "settle"
    drag.result = targetPos ~= drag.sourceIndex and "commit" or "cancel"
    drag.settleStart = now
    SetTargets(drag, targetPos, now)
  end

  TabDrag.Start = function(sourceTab)
    if C.tabDrag or C.drag or not C.frame then return end
    local sourceId = sourceTab and sourceTab._areaId
    if type(sourceId) ~= "string" then return end
    local plusTab = ui.plusTab
    if not plusTab then return end
    local order, items, byAreaId = {}, {}, {}
    local function AddItem(frame)
      local item = { frame = frame, y = 0 }
      items[#items + 1] = item
      return item
    end
    for _, tab in ipairs(ui.areaTabs or {}) do
      local id = tab._areaId
      if type(id) ~= "string" then return end
      order[#order + 1] = id
      byAreaId[id] = AddItem(tab)
    end
    local plusItem = AddItem(plusTab)
    local count = #order
    local sourceIndex
    for i, id in ipairs(order) do
      if id == sourceId then sourceIndex = i; break end
    end
    if count < 2 or not sourceIndex then return end
    local _, cursorY = GetDragCursor()
    local hostTop = C.frame.GetTop and C.frame:GetTop()
    if type(cursorY) ~= "number" or type(hostTop) ~= "number" then return end

    for i, id in ipairs(order) do
      local item = byAreaId[id]
      item.y = SlotTop(i)
      PlaceAtTop(item.frame, item.y)
    end
    plusItem.y = PlusTop(count)
    PlaceAtTop(plusItem.frame, plusItem.y, TAB.PLUS_SCALE)

    local sourceItem = byAreaId[sourceId]
    local drag = {
      phase = "dragging", order = order, items = items, byAreaId = byAreaId,
      plusItem = plusItem, sourceItem = sourceItem,
      sourceId = sourceId, sourceIndex = sourceIndex, pos = sourceIndex,
      grabOffset = cursorY - (hostTop + sourceItem.y),
    }
    C.tabDrag = drag
    local hostLevel = C.frame.GetFrameLevel and C.frame:GetFrameLevel() or 1
    sourceTab:SetFrameLevel(hostLevel + TAB.RAISED_LEVEL)
    HideTooltip()
    PlayUISound("UI_CURSOR_PICKUP_OBJECT")
    if ui.tabDragMonitor then ui.tabDragMonitor:Show() end
  end

  TabDrag.Update = function()
    local drag = C.tabDrag
    if not drag then return end
    local now = GetTime()
    if drag.phase == "dragging" then
      local _, cursorY = GetDragCursor()
      local hostTop = C.frame and C.frame:GetTop()
      if type(cursorY) == "number" and type(hostTop) == "number" then
        local source = drag.sourceItem
        source.y = cursorY - hostTop - drag.grabOffset
        PlaceAtTop(source.frame, source.y)
        local pos = NearestSlot(drag, source.y - TAB.SIZE / 2)
        if pos ~= drag.pos then
          drag.pos = pos
          SetTargets(drag, pos, now)
        end
      end
    end
    Advance(drag, now)
    if drag.phase == "settle" and now - drag.settleStart >= TAB.SLIDE_TIME then
      local result = drag.result
      local sourceId, targetPos = drag.sourceId, drag.pos
      TabDrag.Drop()
      if result == "commit" then
        local ok, err = A.MoveAreaTo(sourceId, targetPos)
        if not ok then
          if err then C.ShowTransientError(err) end
          PlayUISound("COOLDOWN_LAYOUT_MANAGER_PLACEMENT_ERROR")
        else
          MarkConfigChanged()
        end
      end
      if C.frame and C.frame:IsShown() then UpdateSideTabs() end
    end
  end

  TabDrag.Stop = function()
    local drag = C.tabDrag
    if not drag or drag.phase ~= "dragging" then return end
    PlayUISound("UI_CURSOR_DROP_OBJECT")
    local x, y = GetDragCursor()
    local host = C.frame
    local hostRight = host and host.GetRight and host:GetRight()
    local hostTop = host and host.GetTop and host:GetTop()
    local inside = false
    if type(x) == "number" and type(y) == "number"
        and type(hostRight) == "number" and type(hostTop) == "number" then
      local colLeft = hostRight - TAB.COLUMN_PAD_X
      local colRight = hostRight + TAB.SIZE + TAB.COLUMN_PAD_X
      local colTop = hostTop + TAB.TOP + TAB.COLUMN_PAD_Y
      local colBottom = hostTop + PlusTop(#drag.order) - TAB.SIZE * TAB.PLUS_SCALE - TAB.COLUMN_PAD_Y
      inside = x >= colLeft and x <= colRight and y <= colTop and y >= colBottom
    end
    local targetPos = drag.sourceIndex
    if inside then
      targetPos = NearestSlot(drag, y - hostTop - drag.grabOffset - TAB.SIZE / 2)
    end
    BeginSettle(drag, targetPos, GetTime())
  end

  TabDrag.Cancel = function()
    local drag = C.tabDrag
    if not drag or drag.phase ~= "dragging" then return end
    BeginSettle(drag, drag.sourceIndex, GetTime())
  end

  TabDrag.Drop = function()
    C.tabDrag = nil
    if ui.tabDragMonitor then ui.tabDragMonitor:Hide() end
  end
end

Refresh = function()
  if not C.frame then return end
  HideAreaSortHint()
  if ui.schemeDropdown and type(ui.schemeDropdown.GenerateMenu) == "function" then
    pcall(ui.schemeDropdown.GenerateMenu, ui.schemeDropdown)
  end
  if C.view == "area" and not CurrentArea() then
    C.view = "pool"
    C.selectedAreaId = nil
  end
  ui.poolCells = {}
  ui.displayHeader, ui.displayGrid, ui.shownTiles = nil, nil, {}
  ui.hiddenHeader, ui.hiddenGrid, ui.hiddenTiles = nil, nil, {}
  ui.displayEmptySlot, ui.hiddenEmptySlot = nil, nil
  ui.dragMarker = nil
  ui.compactRow, ui.compactIcon, ui.compactName = nil, nil, nil
  ui.areaTitle, ui.areaTypeLabel, ui.renameButton, ui.deleteButton = nil, nil, nil, nil
  ClearDynamic(ui.fixedHead)
  ClearDynamic(ui.rightContent)
  if C.view == "pool" then BuildSkillPool() else BuildArea() end
  UpdateSideTabs()
  if ui.rightScroll then
    if ui.rightScroll.SetVerticalScroll then ui.rightScroll:SetVerticalScroll(0) end
    if ui.rightScroll.UpdateScrollChildRect then pcall(ui.rightScroll.UpdateScrollChildRect, ui.rightScroll) end
    local bar = ui.rightScroll.ScrollBar
    if bar and bar.Update then bar:Update() end
  end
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
      if area.type == ns.AreaType.SKILL then ui.sortHintAreaId = area.id end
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
    local selectedBefore = C.view == "area" and C.selectedAreaId == d.areaId
    local ok, err = A.Delete(d.areaId)
    if not ok then d.error = err; BuildModal(); return end
    MarkConfigChanged()
    if selectedBefore then
      local nextArea = followingArea or previousArea
      if nextArea and A.Find(nextArea.id) then
        C.view, C.selectedAreaId = "area", nextArea.id
      else
        C.view, C.selectedAreaId = "pool", nil
      end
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
        SetSchemeMenuElementEnabled(copyButton, not maxed, S.LIMIT_MESSAGE)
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
  SetSchemeMenuElementEnabled(newButton, not maxed, S.LIMIT_MESSAGE)
  local importButton
  if type(rootDescription.CreateButton) == "function" then
    importButton = rootDescription:CreateButton("导入", function()
      if not maxed then C.OpenSchemeImportDialog() end
    end)
  end
  SetSchemeMenuElementEnabled(importButton, not maxed, S.LIMIT_MESSAGE)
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
        d.error = S.LIMIT_MESSAGE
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
  if S.Count() >= S.MAX_SCHEMES then C.ShowTransientError(S.LIMIT_MESSAGE); return end
  C.dialog = { kind = "scheme_new", name = "" }
  BuildModal()
end

OpenSchemeCopyDialog = function(sourceName)
  if A.IsEditing() then C.ShowTransientError("请先退出编辑模式。"); return end
  if not S.Exists(sourceName) then return end
  if S.Count() >= S.MAX_SCHEMES then C.ShowTransientError(S.LIMIT_MESSAGE); return end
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
  if S.Count() >= S.MAX_SCHEMES then C.ShowTransientError(S.LIMIT_MESSAGE); return end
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

  f:SetScript("OnShow", function()
    PlayUISound("UI_CLASS_TALENT_OPEN_WINDOW")
  end)
  f:SetScript("OnHide", function()
    PlayUISound("UI_CLASS_TALENT_CLOSE_WINDOW")
    ClearDrag()
    TabDrag.Drop()
    CloseDialog()
    HideTooltip()
    HidePlusHint()
    HideAreaSortHint()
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

  ui.contentWidth = CONTENT_WIDTH
  ui.page, ui.fixedHead, ui.rightScroll, ui.rightContent = NewConfigScrollPage(f)
  ui.rightScrollBar = ui.rightScroll and ui.rightScroll.ScrollBar or nil

  -- 透明 footer 区域：方案下拉与编辑模式按钮的位置与原生 CDM 保持一致。
  local footer = CreateFrame("Frame", nil, f)
  footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 4)
  footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 4)
  footer:SetHeight(22)
  footer:EnableMouse(true)
  ui.footer = footer

  local enter = NewButton(footer, "编辑模式", 112, 22, function() C.EnterEditMode() end)
  -- 与原生 CooldownViewerSettings.UndoButton 同位置：BOTTOMRIGHT 主窗，x=-3、y=4。
  enter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 4)
  enter:SetScript("OnEnter", function(self)
    ShowHoverHint(self, "在编辑模式中调整区域位置、图标样式和显隐")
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

  -- 只在区域标签拖动/缓动期间显示；不注册事件，结束立即卸载。
  local tabDragMonitor = CreateFrame("Frame", nil, f)
  tabDragMonitor:Hide()
  tabDragMonitor:SetScript("OnUpdate", function()
    if C.tabDrag then TabDrag.Update() end
  end)
  ui.tabDragMonitor = tabDragMonitor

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
  ui.plusHintAcknowledged = nil
  ui.sortHintAreaId = nil
  EnsureCdmWindowHooks()
  StartConfigPreview()
  f:Show()
  UpdateDingWindowAvoidance()
  Refresh()
  return true
end

function C.Close()
  ClearDrag()
  TabDrag.Drop()
  CloseDialog()
  StopConfigPreview()
  if C.frame then C.frame:Hide() end
  ShowConfigSavedNotice()
  HideTooltip()
end

function C.Toggle()
  if C.frame and C.frame:IsShown() then
    C.Close()
    return true
  end
  return C.Open()
end

local function DismissSettingsPanel()
  local panel = rawget(_G, "SettingsPanel")
  if panel and type(panel.IsShown) == "function" and panel:IsShown()
      and type(HideUIPanel) == "function" then
    pcall(HideUIPanel, panel)
  end
end

function C.OpenSettings()
  local category = C.settingsCategory
  if not category or type(Settings) ~= "table" or type(Settings.OpenToCategory) ~= "function" then
    return false
  end
  if C.frame and C.frame:IsShown() then C.Close() end
  local ok, err = pcall(Settings.OpenToCategory, category:GetID())
  if not ok and ns.RecordErrorLog then
    ns.RecordErrorLog("ui", "open_settings", tostring(err))
  end
  return ok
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

  local areaTitle = NewLabel(page, "GameFontNormalLarge", "使用说明", COLOR.gold)
  areaTitle:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -20)
  local areaText = NewLabel(page, "GameFontHighlight",
    "打开配置窗口，点击右侧标签末尾的「＋」新建区域。保存后，画面上会生成一块用于存放提醒图标的区域。\n\n"
    .. "右侧的竖排标签是区域标签。选中区域标签后，把「不显示」列表中需要监控的图标拖到「显示」列表；满足条件的提醒图标就会在该区域显示。\n"
    .. "技能图标支持右键菜单，可快速放入「显示」或「不显示」，也可以配置音效。\n\n"
    .. "区域标签支持拖动排序，也支持右键菜单，可快速删除或重命名。\n\n"
    .. "每个角色最多可保存 10 套方案。在配置窗口左下角的方案菜单中，可以新建、复制、切换、重命名、删除、导入和导出方案。\n\n"
    .. "区域分为技能区域、追踪区域和目标区域。受暴雪原生接口限制，不同监控类型不能放在同一个区域内，请根据要监控的内容选择区域类型；类型创建后不能更改。", nil, 560)
  areaText:SetPoint("TOPLEFT", areaTitle, "BOTTOMLEFT", 0, -8)
  areaText:SetJustifyH("LEFT")
  areaText:SetWordWrap(true)

  local open = NewButton(page, "配置界面", 160, 28, function()
    DismissSettingsPanel()
    C.Open()
  end)
  open:SetPoint("TOPLEFT", areaText, "BOTTOMLEFT", 0, -20)
  local skillText = NewLabel(page, "GameFontHighlight",
    "在配置界面中管理区域，也可以直接在聊天框输入 /ding 打开配置窗口。", nil, 388)
  skillText:SetPoint("LEFT", open, "RIGHT", 12, 0)
  skillText:SetJustifyH("LEFT")
  skillText:SetWordWrap(true)

  local editText = NewLabel(page, "GameFontHighlight",
    "在编辑模式中配置区域的位置和显隐、图标的对齐方式、尺寸、间距。", nil, 388)
  local edit = NewButton(page, "编辑模式", 160, 28, function()
    DismissSettingsPanel()
    C.EnterEditMode()
  end)
  edit:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -16)
  editText:SetPoint("LEFT", edit, "RIGHT", 12, 0)
  editText:SetJustifyH("LEFT")
  editText:SetWordWrap(true)

  local minimapTitle = NewLabel(page, "GameFontNormalLarge", "小地图按钮", COLOR.gold)
  minimapTitle:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -24)
  local minimapCheck = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  minimapCheck:SetPoint("TOPLEFT", minimapTitle, "BOTTOMLEFT", 0, -8)
  minimapCheck.Text:SetText("显示小地图图标")
  minimapCheck:SetChecked(not ns.db.minimap.hide)
  minimapCheck:SetScript("OnClick", function(self)
    ns.Minimap.SetVisible(self:GetChecked() and true or false)
  end)

  local hint = NewLabel(page, "GameFontDisableSmall",
    "快捷键：在「设置选项 → 快捷键设置 → 插件 → Ding」里为「显示/隐藏配置窗口」绑定按键。", COLOR.muted, 560)
  hint:SetPoint("TOPLEFT", minimapCheck, "BOTTOMLEFT", 0, -20)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)

  C.settingsIntro = intro
  C.settingsUsageTitle = areaTitle
  C.settingsUsageText = areaText
  C.settingsOpenHint = skillText
  C.settingsEditHint = editText
  C.settingsOpenButton = open
  C.settingsEditButton = edit
  C.settingsMinimapTitle = minimapTitle
  C.settingsMinimapCheck = minimapCheck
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
  if config.Toggle then return config.Toggle() end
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
