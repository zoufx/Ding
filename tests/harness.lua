-- tests/harness.lua
-- 离线测试桩：只模拟插件用到的一小部分魔兽 API。
LOG = {}
NOW = 1000
PASS, FAIL = 0, 0
NS = {}

local function log(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
  LOG[#LOG + 1] = table.concat(parts, " ")
end
print = log

UIParent = {}
function UIParent:GetScale() return 1 end
CURSOR_X, CURSOR_Y = 0, 0
function GetCursorPosition() return CURSOR_X, CURSOR_Y end
function CreateColor(r, g, b, a)
  local color = { r = r, g = g, b = b, a = a }
  function color:GetRGB() return self.r, self.g, self.b end
  return color
end
SOUNDKIT = {
  UI_CURSOR_PICKUP_OBJECT = 101,
  UI_CURSOR_DROP_OBJECT = 102,
  COOLDOWN_LAYOUT_MANAGER_PLACEMENT_ERROR = 103,
}
SOUNDS_PLAYED = {}
function PlaySound(id)
  SOUNDS_PLAYED[#SOUNDS_PLAYED + 1] = id
end
SOUND_FILES_PLAYED = {}
function PlaySoundFile(path, channel)
  SOUND_FILES_PLAYED[#SOUND_FILES_PLAYED + 1] = { path = path, channel = channel }
  return true
end
UI_ERROR_MESSAGES = {}
UIErrorsFrame = {}
function UIErrorsFrame:AddExternalWarningMessage(message)
  UI_ERROR_MESSAGES[#UI_ERROR_MESSAGES + 1] = message
end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
CustomAuraContainerAuraProcessingPolicy = { None = 0, ProcessAura = 1 }
Enum = {
  AddOnRestrictionType = { Combat = 1 },
  CustomAuraButtonUpdateMode = { Update = 0, Assignment = 1 },
  SecondsFormatterRounding = { RoundUp = 0, Truncate = 1 },
  ItemEnchantType = { None = 0, Permanent = 1, Temporary = 2, Imbue = 3 },
  WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 },
  EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 },
  PowerType = { ComboPoints = 4 },
  UnitAuraSoundTrigger = { Added = 0, ApplicationsIncreased = 1, Removed = 2 },
}
SlashCmdList = {}
UISpecialFrames = {}
REGISTERED_UI_PANELS = {}
SHOW_UI_PANEL_CALLS = {}
SHOW_UI_PANEL_BLOCKED = false
function RegisterUIPanel(frame, attributes)
  local name = type(frame) == "table" and frame.GetName and frame:GetName()
  if name then REGISTERED_UI_PANELS[name] = attributes end
end
function ShowUIPanel(frame)
  SHOW_UI_PANEL_CALLS[#SHOW_UI_PANEL_CALLS + 1] = frame
  if SHOW_UI_PANEL_BLOCKED or type(frame) ~= "table" or not frame.GetName then return end
  if REGISTERED_UI_PANELS[frame:GetName()] and frame.Show then frame:Show() end
end
SETTINGS_CATEGORIES = {}
SETTINGS_ADDON_CATEGORIES = {}
OPEN_TO_CATEGORY_CALLS = {}
OPEN_TO_CATEGORY_ERROR = nil
HIDE_UI_PANEL_CALLS = {}
MENU_OPENED = {}
AnchorUtil = {}
function AnchorUtil.CreateAnchor(point, relativeTo, relativePoint, x, y)
  return { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x or 0, y = y or 0 }
end
NineSliceUtil = {}
function NineSliceUtil.ApplyLayout(container, userLayout, textureKit)
  container._nineSliceLayout = userLayout
  container._nineSliceKit = textureKit
end
MenuUtil = {}
local function AddMenuElementMethods(item)
  item.buttons = item.buttons or {}
  item.radios = item.radios or {}
  item.dividers = item.dividers or 0
  function item:CreateButton(text, callback)
    local child = { text = text, callback = callback }
    AddMenuElementMethods(child)
    self.buttons[#self.buttons + 1] = child
    return child
  end
  function item:CreateRadio(text, isSelected, setSelected, value)
    local child = {
      text = text, isSelected = isSelected, setSelected = setSelected, value = value,
    }
    AddMenuElementMethods(child)
    self.radios[#self.radios + 1] = child
    return child
  end
  function item:CreateDivider()
    self.dividers = self.dividers + 1
  end
  function item:AddInitializer(fn)
    if type(fn) == "function" then
      fn(CreateFrame("Button"), self, nil)
    end
  end
  return item
end
function MenuUtil.CreateContextMenu(owner, builder)
  local root = AddMenuElementMethods({ buttons = {}, radios = {} })
  builder(owner, root)
  MENU_OPENED[#MENU_OPENED + 1] = { owner = owner, root = root }
end
SOUND_PREVIEW_BUTTONS = {}
MenuTemplates = {}
function MenuTemplates.AttachUtilityButton(parent, textureName, width, height)
  local button = CreateFrame("Button", nil, parent)
  button.textureName = textureName
  button:SetSize(width or 16, height or 16)
  SOUND_PREVIEW_BUTTONS[#SOUND_PREVIEW_BUTTONS + 1] = button
  return button
end
function MenuTemplates.SetUtilityButtonTooltipText(button, text)
  button.tooltipText = text
end
function MenuTemplates.SetUtilityButtonClickHandler(button, handler)
  button:SetScript("OnClick", handler)
end
DRAGGED_ITEM = { pickups = {}, clears = 0 }
function CooldownViewerDraggedItem_Pickup(id)
  DRAGGED_ITEM.pickups[#DRAGGED_ITEM.pickups + 1] = id
end
function CooldownViewerDraggedItem_Clear()
  DRAGGED_ITEM.clears = DRAGGED_ITEM.clears + 1
end
Settings = {}
function Settings.RegisterCanvasLayoutCategory(frame, name)
  local category = {
    ID = #SETTINGS_CATEGORIES + 1,
    name = name,
    frame = frame,
    categorySet = 2,
  }
  function category:GetID() return self.ID end
  function category:GetName() return self.name end
  SETTINGS_CATEGORIES[#SETTINGS_CATEGORIES + 1] = category
  return category, { frame = frame }
end
function Settings.RegisterAddOnCategory(category)
  category.categorySet = 2
  SETTINGS_ADDON_CATEGORIES[#SETTINGS_ADDON_CATEGORIES + 1] = category
end
function Settings.OpenToCategory(categoryID)
  OPEN_TO_CATEGORY_CALLS[#OPEN_TO_CATEGORY_CALLS + 1] = categoryID
  if OPEN_TO_CATEGORY_ERROR then error(OPEN_TO_CATEGORY_ERROR) end
end
SettingsPanel = { shown = true }
function SettingsPanel:IsShown() return self.shown end
function HideUIPanel(panel)
  HIDE_UI_PANEL_CALLS[#HIDE_UI_PANEL_CALLS + 1] = panel
  if panel == SettingsPanel then panel.shown = false end
  if type(panel) == "table" and panel.GetName then
    local name = panel:GetName()
    if REGISTERED_UI_PANELS[name] and panel:IsShown() then
      panel:Hide()
      local onHide = panel.GetScript and panel:GetScript("OnHide")
      if onHide then onHide(panel) end
    end
  end
end
TOOLTIP = { shown = false, owner = nil, lines = {} }
GameTooltip = {}
function GameTooltip:SetOwner(owner)
  TOOLTIP.owner = owner
  TOOLTIP.lines = {}
  TOOLTIP.colors = {}
  TOOLTIP.lineObjects = {}
end
function GameTooltip:AddLine(text, r, g, b, wrap)
  TOOLTIP.lines[#TOOLTIP.lines + 1] = tostring(text)
  TOOLTIP.colors = TOOLTIP.colors or {}
  TOOLTIP.colors[#TOOLTIP.lines] = { r or 1, g or 1, b or 1 }
  TOOLTIP.lineObjects = TOOLTIP.lineObjects or {}
  local line = { text = tostring(text) }
  function line:SetFontObject(fontObject) self.fontObject = fontObject end
  function line:SetTextColor(r1, g1, b1) self.textColor = { r1, g1, b1 } end
  TOOLTIP.lineObjects[#TOOLTIP.lines] = line
end
function GameTooltip:GetLeftLine(index)
  return TOOLTIP.lineObjects and TOOLTIP.lineObjects[index]
end
function GameTooltip:Show() TOOLTIP.shown = true end
function GameTooltip:Hide() TOOLTIP.shown = false end

HELPTIPS = { active = {}, shownCount = 0, hiddenCount = 0 }
HelpTip = {
  Point = {
    TopEdgeLeft = 1, TopEdgeCenter = 2, TopEdgeRight = 3,
    BottomEdgeLeft = 4, BottomEdgeCenter = 5, BottomEdgeRight = 6,
    RightEdgeTop = 7, RightEdgeCenter = 8, RightEdgeBottom = 9,
    LeftEdgeTop = 10, LeftEdgeCenter = 11, LeftEdgeBottom = 12,
  },
  Alignment = { Left = 1, Center = 2, Right = 3 },
  ButtonStyle = { None = 1, Close = 2, Okay = 3, GotIt = 4, Next = 5, Exit = 6 },
}
function HelpTip:Show(parent, info, relativeRegion)
  HELPTIPS.shownCount = HELPTIPS.shownCount + 1
  HELPTIPS.active[parent] = { info = info, relativeRegion = relativeRegion }
  HELPTIPS.lastParent = parent
  HELPTIPS.lastRelative = relativeRegion
  HELPTIPS.last = info
  return true
end
function HelpTip:HideAll(parent)
  if HELPTIPS.active[parent] then
    HELPTIPS.active[parent] = nil
    HELPTIPS.hiddenCount = HELPTIPS.hiddenCount + 1
  end
end
function HelpTip:Hide(parent, text)
  local tip = HELPTIPS.active[parent]
  if tip and (not text or tip.info.text == text) then
    HELPTIPS.active[parent] = nil
    HELPTIPS.hiddenCount = HELPTIPS.hiddenCount + 1
  end
end
function HelpTip:IsShowing(parent, text)
  local tip = HELPTIPS.active[parent]
  return tip ~= nil and (not text or tip.info.text == text)
end

PROFILE_NOW = 0
function debugprofilestop() return PROFILE_NOW end
function GetFramerate() return 60 end
function GetAddOnMemoryUsage() return 100 end
function time() return math.floor(NOW) end
function date(fmt, t) return tostring(t) end

FRAMES = {}
CONTAINERS = {}
UNITS = {}
AURAS = {}
TIMERS = {}
TICKERS = {}
FADE_IN, FADE_OUT = 0, 0
HOOKS = {}

LEARNED = {
  [1329283] = false, [1329549] = false, [14278] = false, [14251] = false,
  [14183] = false, [14177] = false, [408] = false, [8643] = false,
  [11297] = false, [2070] = false, [6770] = false, [1776] = false, [11285] = false, [1833] = false,
}
COOLDOWN_ACTIVE = {}
GCD_ON = {}
SPELL_USABLE = {}
SPELL_NO_POWER = {}
COMBO_POINTS = 0
CAN_ATTACK = true
TARGET_DEAD = false
IS_FRIEND = false
CD_READY = false
TARGET_CLASSIFICATION = "normal"
TARGET_IS_BOSS = false
TARGET_LEVEL = 60
IN_GROUP = false
IN_RAID = false

INVSLOT_MAINHAND = 16
INVSLOT_OFFHAND = 17
POISON_MAIN = { hasEnchant = true, enchantType = 3, timeLeft = 10 * 60 * 1000, charges = 100, enchantID = 623, enchantIconID = 136242 }
POISON_OFF = { hasEnchant = true, enchantType = 3, timeLeft = 10 * 60 * 1000, charges = 100, enchantID = 623, enchantIconID = 136242 }
POISON_MAIN_WEAPON = true
POISON_OFF_WEAPON = true

C_Item = {
  GetWeaponEnchantInfo = function(slot)
    if slot == 0 then return POISON_MAIN and { POISON_MAIN } or {} end
    return POISON_OFF and { POISON_OFF } or {}
  end,
}
function GetInventoryItemID(unit, slot)
  if slot == INVSLOT_MAINHAND then return POISON_MAIN_WEAPON and 1 or nil end
  if slot == INVSLOT_OFFHAND then return POISON_OFF_WEAPON and 2 or nil end
  return nil
end

-- CDM 绞喉 mock：200242 / spell 11289 / linked 全部等级
local GARROTE_FRAME = {
  cooldownID = 200242,
  cooldownInfo = { spellID = 11289, linkedSpellIDs = { 703, 8631, 8632, 8633, 11289, 11290 } },
  isActive = false,
  auraDataUnit = nil,
}
local RUPTURE_FRAME = {
  cooldownID = 200247,
  cooldownInfo = { spellID = 11275, linkedSpellIDs = { 1943, 8639, 8640, 11273, 11274, 11275 } },
  isActive = false,
  auraDataUnit = nil,
}
local SLICE_AND_DICE_FRAME = {
  cooldownID = 200249,
  cooldownInfo = { spellID = 6774, linkedSpellIDs = { 5171, 6774 } },
  isActive = false,
  auraDataUnit = nil,
}
local GARROTE_PRESENT, RUPTURE_PRESENT, SLICE_AND_DICE_PRESENT = true, true, true
local CDM_POOL = {
  items = {},
  EnumerateActive = function(self)
    local i = 0
    return function()
      i = i + 1
      return self.items[i]
    end
  end,
}
local function RebuildCDMPool()
  local items = {}
  if GARROTE_PRESENT then items[#items + 1] = GARROTE_FRAME end
  if RUPTURE_PRESENT then items[#items + 1] = RUPTURE_FRAME end
  if SLICE_AND_DICE_PRESENT then items[#items + 1] = SLICE_AND_DICE_FRAME end
  CDM_POOL.items = items
end
RebuildCDMPool()
BuffBarCooldownViewer = { itemFramePool = CDM_POOL }
EssentialCooldownViewer = { itemFramePool = { items = {}, EnumerateActive = CDM_POOL.EnumerateActive } }
UtilityCooldownViewer = { itemFramePool = { items = {}, EnumerateActive = CDM_POOL.EnumerateActive } }
BuffIconCooldownViewer = { itemFramePool = { items = {}, EnumerateActive = CDM_POOL.EnumerateActive } }

C_CooldownViewer = {
  SetLayoutData = function() end,
}
NATIVE_LAYOUTS = {
  { layoutName = "test" },
}
C_EditMode = {
  SaveLayouts = function() end,
  GetLayouts = function()
    return { layouts = NATIVE_LAYOUTS }
  end,
}

-- 原生编辑模式管理器桩：让 MarkNativeDirty / ReleaseNativeDirty 可测（真实客户端 55 项，结构只读）
EditModeManagerFrame = {
  registeredSystemFrames = {},
  activeChanges = false,
  editModeActive = false,
  setCalls = {},
}
function EditModeManagerFrame:SetHasActiveChanges(v)
  self.activeChanges = v and true or false
  self.setCalls[#self.setCalls + 1] = self.activeChanges
end
function EditModeManagerFrame:HasActiveChanges() return self.activeChanges end
function EditModeManagerFrame:TryShowUnsavedChangesGlow() end
function EditModeManagerFrame:ShowNewLayoutDialog() end
function EditModeManagerFrame:MakeNewLayout() end
function EditModeManagerFrame:CanEnterEditMode() return true end

function hooksecurefunc(tbl, name, fn)
  local key = type(tbl) == "table" and name or tbl
  HOOKS[key] = HOOKS[key] or {}
  HOOKS[key][#HOOKS[key] + 1] = fn
end

function fireHook(name, ...)
  for _, fn in ipairs(HOOKS[name] or {}) do fn(...) end
end

function UIFrameFadeIn(frame, duration, from, to)
  FADE_IN = FADE_IN + 1
  frame.alpha = to
end

function UIFrameFadeOut(frame, duration, from, to)
  FADE_OUT = FADE_OUT + 1
  frame.alpha = to
end

function CreateFrame(ftype, name, parent, template)
  local f = {
    ftype = ftype, name = name, parent = parent, template = template,
    shown = true, enabled = true, unit = nil, alpha = 1, scale = 1,
    scripts = {}, events = {}, unitEvents = {}, size = { 16, 16 },
  }
  function f:SetSize(w, h) self.size = { w, h } end
  function f:GetSize() return self.size[1], self.size[2] end
  function f:SetWidth(w) self.size[1] = w end
  function f:SetHeight(h) self.size[2] = h end
  function f:GetWidth() return self.size[1] end
  function f:GetHeight() return self.size[2] end
  function f:GetName() return self.name end
  function f:GetParent() return self.parent end
  function f:GetLeft()
    if self._rect then return self._rect.left end
    return self._left or 0
  end
  function f:GetRight()
    if self._rect then return self._rect.left + self._rect.width end
    return self._right or ((self._left or 0) + (self.size and self.size[1] or 0))
  end
  function f:GetRect()
    if self._rect then
      local rect = self._rect
      return rect.left, rect.bottom, rect.width, rect.height
    end
    return self:GetLeft(), self._bottom or 0, self.size[1], self.size[2]
  end
  function f:GetTop()
    if self._rect then return self._rect.bottom + self._rect.height end
    local _, bottom, _, height = self:GetRect()
    return bottom + height
  end
  function f:GetBottom()
    if self._rect then return self._rect.bottom end
    local _, bottom = self:GetRect()
    return bottom
  end
  function f:GetCenter()
    if self._centerX ~= nil then return self._centerX, self._centerY end
    local left, bottom, width, height = self:GetRect()
    return left + width / 2, bottom + height / 2
  end
  function f:GetFontString()
    if not self._fontString then
      self._fontString = self:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    end
    return self._fontString
  end
  function f:SetTitle(text) self.title = text end
  function f:SetHeaderText(text) self.headerText = text end
  -- 记录最后一次定位，供测试断言“代理被摆到哪里”（离线环境没有真实布局）
  function f:SetPoint(point, relativeTo, relativePoint, x, y)
    if type(relativePoint) == "number" then x, y = relativeTo, relativePoint end
    self.lastPoint = { point = point, x = x or 0, y = y or 0, relativeTo = relativeTo, relativePoint = relativePoint }
  end
  function f:SetAllPoints() end
  function f:ClearAllPoints()
    self.lastPoint = nil
    self.clearAllPointsCalls = (self.clearAllPointsCalls or 0) + 1
  end
  function f:SetClampedToScreen() end
  function f:SetMovable(v) self.movable = v and true or false end
  function f:SetFrameStrata(v) self.strata = v end
  function f:GetFrameStrata() return "MEDIUM" end
  function f:SetFrameLevel(v) self.frameLevel = v end
  function f:GetFrameLevel() return self.frameLevel or 1 end
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  function f:IsShown() return self.shown end
  function f:SetShown(v) self.shown = v and true or false end
  function f:SetChecked(v) self.checked = v and true or false end
  function f:GetChecked() return self.checked == true end
  function f:SetMouseClickEnabled(v) self.mouseClickEnabled = v and true or false end
  function f:SetCustomOnMouseUpHandler(handler) self._customOnMouseUp = handler end
  function f:SetHideIfUnscrollable(v) self.hideIfUnscrollable = v end
  function f:SetHideTrackIfThumbExceedsTrack(v) self.hideTrackIfThumbExceedsTrack = v end
  function f:Update() self.updateCount = (self.updateCount or 0) + 1 end
  function f:SetAlpha(v) self.alpha = v end
  function f:GetAlpha() return self.alpha end
  function f:SetScale(v) self.scale = v end
  function f:GetScale() return self.scale or 1 end
  function f:SetScript(kind, fn) self.scripts[kind] = fn end
  function f:GetScript(kind) return self.scripts[kind] end
  function f:RegisterForDrag() end
  function f:StartMoving() self.moving = true end
  function f:StopMovingOrSizing() self.moving = false end
  function f:Raise() self.raised = true end
  function f:SetDesaturated(v) self.desaturated = v end
  function f:EnableMouseWheel(v) self.mouseWheel = v end
  function f:SetOrientation(v) self.orientation = v end
  function f:SetMinMaxValues(minValue, maxValue)
    self.minValue, self.maxValue = minValue, maxValue
  end
  function f:GetMinMaxValues() return self.minValue or 0, self.maxValue or 1 end
  function f:SetValueStep(v) self.valueStep = v end
  function f:SetObeyStepOnDrag(v) self.obeyStepOnDrag = v ~= false end
  function f:SetThumbTexture(texture) self.thumbTexture = texture end
  function f:SetValue(value)
    if self.minValue and value < self.minValue then value = self.minValue end
    if self.maxValue and value > self.maxValue then value = self.maxValue end
    local changed = self.value ~= value
    self.value = value
    if changed then
      local fn = self.scripts.OnValueChanged
      if fn then fn(self, value) end
    end
  end
  function f:GetValue() return self.value or 0 end
  function f:SetScrollChild(child)
    self.scrollChild = child
    child.parent = self
  end
  function f:GetScrollChild() return self.scrollChild end
  function f:GetVerticalScrollRange()
    if not self.scrollChild then return 0 end
    return math.max(0, (self.scrollChild.size and self.scrollChild.size[2] or 0) - (self.size and self.size[2] or 0))
  end
  function f:GetVerticalScroll() return self.verticalScroll or 0 end
  function f:SetVerticalScroll(v)
    self.verticalScroll = v
    local fn = self.scripts.OnVerticalScroll
    if fn then fn(self, v) end
  end
  function f:SetText(v) self.text = v end
  function f:GetText() return self.text or "" end
  function f:SetAutoFocus(v) self.autoFocus = v end
  function f:SetMaxLetters(v) self.maxLetters = v end
  function f:SetFontObject(v) self.fontObject = v end
  function f:SetTextInsets() end
  function f:HighlightText() self.highlighted = true end
  function f:RegisterEvent(e) self.events[e] = true end
  function f:UnregisterEvent(e) self.events[e] = nil end
  function f:UnregisterAllEvents() self.events = {}; self.unitEvents = {} end
  function f:RegisterUnitEvent(e, u)
    self.events[e] = true
    self.unitEvents[e] = self.unitEvents[e] or {}
    self.unitEvents[e][u] = true
  end
  function f:CreateTexture(_, layer)
    local t = { layer = layer }
    function t:SetAllPoints() self.allPoints = true end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    function t:SetShown(v) self.shown = v and true or false end
    function t:SetTexCoord() end
    function t:SetTexture(v) self.texture = v end
    function t:GetTextureFileID() return self.texture end
    function t:SetAtlas(v) self.atlas = v end
    function t:SetDesaturated(v) self.desaturated = v end
    function t:SetBlendMode(v) self.blendMode = v end
    function t:SetAlpha(v) self.alpha = v end
    function t:SetSize(w, h) self.size = { w, h } end
    function t:SetWidth(w) self.size = self.size or {0, 0}; self.size[1] = w end
    function t:SetHeight(h) self.size = self.size or {0, 0}; self.size[2] = h end
    function t:SetPoint(point, relativeTo, relativePoint, x, y)
      if type(relativePoint) == "number" then x, y = relativeTo, relativePoint; relativeTo, relativePoint = nil, nil end
      self.point = { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x or 0, y = y or 0 }
      self.points = self.points or {}
      self.points[#self.points + 1] = self.point
    end
    function t:SetParent(p) self.parent = p end
    function t:AddMaskTexture(mask)
      self.masks = self.masks or {}
      self.masks[#self.masks + 1] = mask
    end
    function t:SetColorTexture(r, g, b, a)
      self.colorTexture = { r or 1, g or 1, b or 1, a or 1 }
    end
    self.textures = self.textures or {}
    self.textures[#self.textures + 1] = t
    return t
  end
  function f:CreateMaskTexture()
    local mask = {}
    function mask:SetAllPoints(anchor) self.allPoints = anchor or true end
    function mask:SetAtlas(atlas) self.atlas = atlas end
    function mask:AddTexture(texture) self.texture = texture end
    function mask:SetSize(w, h) self.size = { w, h } end
    function mask:SetPoint(point, relativeTo, relativePoint, x, y)
      self.lastPoint = { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x or 0, y = y or 0 }
    end
    self.masks = self.masks or {}
    self.masks[#self.masks + 1] = mask
    return mask
  end
  function f:CreateFontString()
    local t = { parent = f }
    function t:SetPoint(point, relativeTo, relativePoint, x, y)
      if type(relativePoint) == "number" then x, y = relativeTo, relativePoint; relativeTo, relativePoint = nil, nil end
      self.lastPoint = { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x or 0, y = y or 0 }
    end
    function t:SetAllPoints() end
    function t:SetWidth(w) t.width = w end
    function t:SetHeight(h) t.height = h end
    function t:Show() t.shown = true end
    function t:Hide() t.shown = false end
    function t:SetShown(v) t.shown = v and true or false end
    function t:SetParent(p) t.parent = p end
    function t:SetJustifyH(v) t.justifyH = v end
    function t:SetJustifyV(v) t.justifyV = v end
    function t:SetWordWrap(v) t.wordWrap = v end
    function t:SetFont(path, size, flags) t.font = path; t.fontSize = size; t.fontFlags = flags end
    function t:SetShadowOffset() end
    function t:SetShadowColor() end
    function t:SetTextColor(r, g, b) self.color = { r, g, b } end
    function t:SetText(v) self.text = v end
    function t:GetText() return self.text end
    function t:GetStringWidth()
      local text = t.text or ""
      local longest = 0
      for line in (text .. "\n"):gmatch("(.-)\n") do
        local chars = 0
        for i = 1, #line do
          local b = line:byte(i)
          if b < 128 or b >= 192 then chars = chars + 1 end
        end
        if chars > longest then longest = chars end
      end
      return longest * 15
    end
    function t:GetStringHeight()
      local text = t.text or ""
      local _, breaks = text:gsub("\n", "")
      return 18 * (breaks + 1)
    end
    self.fontString = t
    return t
  end
  function f:EnableMouse(v) self.mouseEnabled = v ~= false end
  function f:EnableKeyboard(v) self.keyboard = v end
  function f:SetFocus() self.focused = true end
  function f:ClearFocus() self.focused = false end
  function f:SetPropagateKeyboardInput() end
  function f:SetEnabled(v) self.enabled = v end
  function f:IsEnabled() return self.enabled end
  function f:SetUnit(u) self.unit = u end
  function f:SetAuraProcessingPolicy() end
  function f:AddAuraGroup(slot, filter, opts)
    self.group = { slot = slot, filter = filter, opts = opts }
    if opts and opts.initializeFrame then
      local b = CreateFrame("Button", nil, self)
      self.buttons = self.buttons or {}
      self.buttons[#self.buttons + 1] = b
      opts.initializeFrame(b)
    end
    return true
  end
  function f:SetAuraGroupLayout(slot, layout) self.layout = layout end
  function f:SetAuraGroupMaxFrameCount(slot, maxFrameCount) self.maxFrameCount = maxFrameCount end
  function f:SetAuraGroupCandidateFilters(slot, filters)
    if self.group and self.group.opts then self.group.opts.candidateFilters = filters end
    self.candidateFilters = filters
  end
  function f:GetAuraGroupFrameCount(slot) return self.buttons and #self.buttons or 0 end
  function f:GetAuraGroupFrame(slot, index) return self.buttons and self.buttons[index] end
  function f:SetIcon(icon) self.icon = icon end
  function f:SetDurationCooldown(cd) self.durationCooldown = cd end
  function f:SetCooldown(start, duration)
    self.cooldownSet = true
    self.cooldownStart = start
    self.cooldownDuration = duration
  end
  function f:SetCooldownFromDurationObject(dur) self.durationObject = dur; self.cooldownSet = true end
  function f:Clear() self.cleared = true end
  function f:SetSwipeTexture(tex) self.swipeTexture = tex end
  function f:SetEdgeTexture() end
  function f:SetSwipeColor(...) self.swipeColor = { ... } end
  function f:SetReverse(v) self.reverse = v end
  function f:SetUseAuraDisplayTime(v) self.auraDisplayTime = v end
  function f:GetUseAuraDisplayTime() return self.auraDisplayTime == true end
  function f:SetDrawSwipe() end
  function f:SetDrawEdge() end
  function f:SetDrawBling() end
  function f:SetHideCountdownNumbers(v) self.hideCountdownNumbers = v end
  function f:HookScript(event, fn)
    self.hookScripts = self.hookScripts or {}
    self.hookScripts[event] = self.hookScripts[event] or {}
    self.hookScripts[event][#self.hookScripts[event] + 1] = fn
  end
  function f:SetParent(p) self.parent = p end
  function f:GetChildren() return self.children or {} end
  function f:GetPoint()
    local p = self.lastPoint
    if not p then return "CENTER", UIParent, "CENTER", 0, 0 end
    return p.point, p.relativeTo or UIParent, p.relativePoint or p.point, p.x or 0, p.y or 0
  end

  if template == "EditModeManagerSettingCheckButtonTemplate" then
    f.Label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.Button = CreateFrame("Button", nil, f)
  end
  if template == "ListHeaderThreeSliceTemplate" then
    f.Name = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLeft")
    f.Right = f:CreateTexture(nil, "BACKGROUND")
    f.Right:SetSize(16, 16)
    f.Right:SetAtlas("Options_ListExpand_Right", true)
    f.HighlightRight = f:CreateTexture(nil, "HIGHLIGHT")
    function f:SetClickHandler(handler) self._clickHandler = handler end
    function f:SetHeaderText(text) self.headerText = text; self.Name:SetText(text) end
    function f:SetTitleColor(useHighlight, color)
      self.titleColors = self.titleColors or {}
      self.titleColors[useHighlight] = color
    end
    function f:UpdateCollapsedState(collapsed)
      self.collapsed = collapsed and true or false
      local atlas = self.collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded"
      self.Right:SetAtlas(atlas, true)
      self.HighlightRight:SetAtlas(atlas, true)
    end
    f:SetScript("OnClick", function(self, button)
      if self._clickHandler then self._clickHandler(self, button) end
    end)
  end
  if template == "InputScrollFrameTemplate" then
    f.EditBox = CreateFrame("EditBox", nil, f)
  end
  if template == "WowStyle1DropdownTemplate" then
    function f:SetupMenu(generator) self._menuGenerator = generator end
    function f:SetDefaultText(text) self.defaultText = text end
    function f:SetMenuAnchor(anchor) self.menuAnchor = anchor end
    function f:GenerateMenu()
      local options = {}
      local root = {}
      function root:CreateRadio(text, isSelected, setSelected, value)
        options[#options + 1] = { text = text, isSelected = isSelected, setSelected = setSelected, value = value }
        return {}
      end
      if self._menuGenerator then self._menuGenerator(self, root) end
      self._menuOptions = options
      local selectedText
      for _, option in ipairs(options) do
        if option.isSelected and option.isSelected(option.value) then selectedText = option.text end
      end
      self.text = selectedText or self.defaultText
    end
  end
  if template == "ButtonFrameTemplate" then
    f.PortraitContainer = { portrait = f:CreateTexture(nil, "OVERLAY") }
    function f:GetPortrait() return self.PortraitContainer.portrait end
    function f:SetPortraitToAsset(texture) self.PortraitContainer.portrait:SetTexture(texture) end
  end
  if template == "UICheckButtonTemplate" then
    f.Text = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  end
  if template == "LargeSideTabButtonTemplate" then
    f.Icon = f:CreateTexture(nil, "ARTWORK")
    f.SelectedTexture = f:CreateTexture(nil, "BACKGROUND")
  end
  if template == "ScrollFrameTemplate" then
    f.ScrollBar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
  end
  if name then _G[name] = f end
  FRAMES[#FRAMES + 1] = f
  if ftype == "AuraContainer" then CONTAINERS[#CONTAINERS + 1] = f end
  return f
end

C_Spell = {
  GetSpellTexture = function(id) return 100000 + (tonumber(id) or 0) end,
  GetSpellName = function(id) return "spell" .. tostring(id) end,
  GetSpellCooldown = function(id)
    if GCD_ON and GCD_ON[id] then
      return { isActive = true, isOnGCD = true, isEnabled = true, startTime = 0, duration = 1.5, modRate = 1 }
    end
    if COOLDOWN_ACTIVE and COOLDOWN_ACTIVE[id] ~= nil then
      return { isActive = COOLDOWN_ACTIVE[id], isOnGCD = false, isEnabled = true, startTime = 0, duration = 0, modRate = 1 }
    end
    if CD_READY == true then
      return { isActive = false, isOnGCD = nil, isEnabled = true, startTime = 0, duration = 0, modRate = 1 }
    end
    return { isActive = true, isOnGCD = false, isEnabled = true, startTime = 0, duration = 300, modRate = 1 }
  end,
  GetSpellCooldownDuration = function() return {} end,
  IsSpellUsable = function(id)
    local usable = SPELL_USABLE and SPELL_USABLE[id]
    local noPower = SPELL_NO_POWER and SPELL_NO_POWER[id] == true
    if usable ~= nil then return usable, noPower end
    return true, noPower
  end,
}

AURA_SOUND_ADDS, AURA_SOUND_REMOVES, AURA_SOUND_NEXT_ID = {}, {}, 1
function ResetAuraSoundStub()
  AURA_SOUND_ADDS, AURA_SOUND_REMOVES, AURA_SOUND_NEXT_ID = {}, {}, 1
end
C_UnitAuras = {
  AddAuraSound = function(trigger, info)
    local id = AURA_SOUND_NEXT_ID
    AURA_SOUND_NEXT_ID = AURA_SOUND_NEXT_ID + 1
    AURA_SOUND_ADDS[#AURA_SOUND_ADDS + 1] = { id = id, trigger = trigger, info = info }
    return id
  end,
  RemoveAuraSound = function(id)
    AURA_SOUND_REMOVES[#AURA_SOUND_REMOVES + 1] = id
  end,
}
UNIT_AURAS = {}
AURAS_ARE_SECRET = false
C_UnitAuras.GetUnitAuraBySpellID = function(unit, spellId)
  local list = UNIT_AURAS[unit]
  if list then return list[spellId] end
end
C_Secrets = {
  ShouldAurasBeSecret = function() return AURAS_ARE_SECRET end,
}

C_ClassTalents = {
  GetActiveConfigID = function() return 1 end,
}
TRAIT_RANKS = { [105750] = 0, [105712] = 0 }
TEST_GROUP_IDS = { general = "general", assassination = 11580, combat = 11573, subtlety = 11572 }
TRAIT_TREE_ID = 1111
TRAIT_GROUP_DEFS = {
  { groupID = TEST_GROUP_IDS.assassination, displayName = "奇袭", orderIndex = 0, nodes = { 9001, 9002, 9003 } },
  { groupID = TEST_GROUP_IDS.combat, displayName = "战斗", orderIndex = 1, nodes = { 9004, 9005 } },
  { groupID = TEST_GROUP_IDS.subtlety, displayName = "敏锐", orderIndex = 2, nodes = { 9006, 9007, 9008 } },
}
TRAIT_NODE_IDS = {}
TRAIT_NODE_GROUPS = {}
for _, def in ipairs(TRAIT_GROUP_DEFS) do
  for _, nodeID in ipairs(def.nodes) do
    TRAIT_NODE_IDS[#TRAIT_NODE_IDS + 1] = nodeID
    -- 节点还带一个内部小 group，验证统计只按展示组 groupID 归类。
    TRAIT_NODE_GROUPS[nodeID] = { def.groupID, 12700 + def.groupID }
  end
end
table.sort(TRAIT_NODE_IDS)
function ResetTalentGroupPoints()
  for _, nodeID in ipairs(TRAIT_NODE_IDS) do TRAIT_RANKS[nodeID] = 0 end
end
function SetTalentGroupPoints(groupID, points)
  for _, def in ipairs(TRAIT_GROUP_DEFS) do
    if def.groupID == groupID then
      for _, nodeID in ipairs(def.nodes) do TRAIT_RANKS[nodeID] = 0 end
      TRAIT_RANKS[def.nodes[1]] = points
      return
    end
  end
end
C_Traits = {
  GetConfigIDByTreeID = function() return nil end,
  GetConfigInfo = function(configID)
    if configID == 1 then
      return { ID = configID, name = "潜行者", treeIDs = { TRAIT_TREE_ID } }
    end
  end,
  GetGroupDisplayInfoByTreeID = function(treeID)
    if treeID ~= TRAIT_TREE_ID then return nil end
    local infos = {}
    for i, def in ipairs(TRAIT_GROUP_DEFS) do
      infos[i] = {
        groupID = def.groupID,
        treeID = TRAIT_TREE_ID,
        skillLineID = 0,
        orderIndex = def.orderIndex,
        displayName = def.displayName,
        icon = 0,
      }
    end
    return infos
  end,
  GetTreeNodes = function(treeID)
    if treeID ~= TRAIT_TREE_ID then return nil end
    return TRAIT_NODE_IDS
  end,
  GetNodeInfo = function(configID, nodeID)
    if configID == 1 then
      return { ranksPurchased = TRAIT_RANKS[nodeID] or 0, groupIDs = TRAIT_NODE_GROUPS[nodeID] }
    end
  end,
}

MACRO_ICONS = {
  "MacroIcon_A", "MacroIcon_B", "MacroIcon_C", "MacroIcon_D", "MacroIcon_E",
  "MacroIcon_F", "MacroIcon_G", "MacroIcon_H", "MacroIcon_I", "MacroIcon_J",
}
function GetMacroIcons(target)
  for _, icon in ipairs(MACRO_ICONS) do target[#target + 1] = icon end
end

C_AddOns = {
  IsAddOnLoaded = function() return true end,
  LoadAddOn = function() return true end,
}

C_Timer = {
  After = function(delay, fn) TIMERS[#TIMERS + 1] = { at = NOW + delay, fn = fn } end,
  NewTicker = function(interval, fn)
    local t = { interval = interval, fn = fn, nextAt = NOW + interval }
    function t:Cancel() self.cancelled = true end
    TICKERS[#TICKERS + 1] = t
    return t
  end,
}

function issecretvalue() return false end
IN_COMBAT = false
function UnitAffectingCombat() return IN_COMBAT end
function UnitPower(unit, powerType)
  if unit == "player" and powerType == Enum.PowerType.ComboPoints then return COMBO_POINTS end
  return 100
end
function UnitClass() return "Rogue", "ROGUE", 4 end
function IsSpellKnown(id) return LEARNED[id] ~= false end
function UnitExists(unit) return UNITS[unit] ~= nil end
function UnitCanAttack() return CAN_ATTACK end
function UnitIsFriend() return IS_FRIEND end
function UnitIsDeadOrGhost() return TARGET_DEAD end
function UnitClassification() return TARGET_CLASSIFICATION end
function UnitIsBossMob() return TARGET_IS_BOSS end
function UnitLevel() return TARGET_LEVEL end
function IsInGroup() return IN_GROUP end
function IsInRaid() return IN_RAID end
function UnitGUID(unit) return UNITS[unit] and UNITS[unit].guid or nil end
function UnitName(unit) return UNITS[unit] and UNITS[unit].name or nil end
function GetTime() return NOW end

function fire(event, ...)
  local first = ...
  for _, f in ipairs(FRAMES) do
    if f.events[event] then
      local units = f.unitEvents[event]
      local ok = true
      if units then ok = first ~= nil and units[first] == true end
      if ok then
        local fn = f.scripts.OnEvent
        if fn then fn(f, event, ...) end
      end
    end
  end
end

function advance(dt)
  local target = NOW + dt
  while true do
    local bestAt, best = nil, nil
    for _, t in ipairs(TIMERS) do
      if not t.done and t.at <= target and (not bestAt or t.at < bestAt) then bestAt, best = t.at, t end
    end
    for _, t in ipairs(TICKERS) do
      if not t.cancelled and t.nextAt <= target and (not bestAt or t.nextAt < bestAt) then bestAt, best = t.nextAt, t end
    end
    if not best then break end
    NOW = bestAt
    if best.interval then
      best.nextAt = best.nextAt + best.interval
      best.fn()
    else
      best.done = true
      best.fn()
    end
  end
  NOW = target
end

function resetWorld()
  FRAMES = {}
  CONTAINERS = {}
  UNITS = {}
  AURAS = {}
  TIMERS = {}
  TICKERS = {}
  LOG = {}
  FADE_IN, FADE_OUT = 0, 0
  HOOKS = {}
  POISON_MAIN = { hasEnchant = true, enchantType = 3, timeLeft = 10 * 60 * 1000, charges = 100, enchantID = 623 }
  POISON_OFF = { hasEnchant = true, enchantType = 3, timeLeft = 10 * 60 * 1000, charges = 100, enchantID = 623 }
  POISON_MAIN_WEAPON, POISON_OFF_WEAPON = true, true
  IS_FRIEND = false
  GARROTE_FRAME.isActive = false
  GARROTE_FRAME.auraDataUnit = nil
  RUPTURE_FRAME.isActive = false
  RUPTURE_FRAME.auraDataUnit = nil
  SLICE_AND_DICE_FRAME.isActive = false
  SLICE_AND_DICE_FRAME.auraDataUnit = nil
  GARROTE_PRESENT, RUPTURE_PRESENT, SLICE_AND_DICE_PRESENT = true, true, true
  RebuildCDMPool()
end

function setUnit(unit, guid, name)
  UNITS[unit] = { guid = guid, name = name or unit }
end

function setAuras(unit, list) AURAS[unit] = list end

function setGarroteActive(active, present)
  GARROTE_FRAME.isActive = active and true or false
  GARROTE_FRAME.auraDataUnit = active and "target" or nil
  GARROTE_PRESENT = present ~= false
  RebuildCDMPool()
end

function setGarroteUnit(unit)
  GARROTE_FRAME.auraDataUnit = unit
end

function setRuptureActive(active, present)
  RUPTURE_FRAME.isActive = active and true or false
  RUPTURE_FRAME.auraDataUnit = active and "target" or nil
  RUPTURE_PRESENT = present ~= false
  RebuildCDMPool()
end

function setRuptureUnit(unit)
  RUPTURE_FRAME.auraDataUnit = unit
end

function setSliceAndDiceActive(active, present)
  SLICE_AND_DICE_FRAME.isActive = active and true or false
  SLICE_AND_DICE_FRAME.auraDataUnit = active and "player" or nil
  SLICE_AND_DICE_PRESENT = present ~= false
  RebuildCDMPool()
end

function setSliceAndDiceUnit(unit)
  SLICE_AND_DICE_FRAME.auraDataUnit = unit
end

-- LibStub / LibEditMode 桩：让 EditMode.InitEditMode 走正常路径（代理、预览、锚点）
-- 没有这个桩，InitEditMode 会按“插件加载失败”处理并停止渲染。
local LIB = {
  frameSelections = {},
  frameDefaults = {},
  frameButtons = {},
  frameSettings = {},
  internal = {},
  callbacks = {},
  SettingType = Enum.EditModeSettingDisplayType,
  AddFrame = function(self, frame, save, defaultPos, label)
    local selection = CreateFrame("Frame", nil, frame)
    selection:Hide()
    self.frameSelections[frame] = selection
    self.frameDefaults[frame] = { save = save, defaultPos = defaultPos, label = label }
  end,
  AddFrameSettingsButtons = function(self, frame, buttons) self.frameButtons[frame] = buttons end,
  AddFrameSettings = function(self, frame, settings) self.frameSettings[frame] = settings end,
  RegisterCallback = function(self, event, callback)
    self.callbacks[event] = self.callbacks[event] or {}
    self.callbacks[event][#self.callbacks[event] + 1] = callback
  end,
  GetActiveLayoutName = function() return "test" end,
  IsInEditMode = function() return false end,
  RefreshFrameSettings = function() end,
}
local GLOW = { started = {}, stopped = {} }
function GLOW.ProcGlow_Start(frame, options)
  frame._procGlow = options or true
  GLOW.started[#GLOW.started + 1] = frame
end
function GLOW.ProcGlow_Stop(frame)
  frame._procGlow = nil
  GLOW.stopped[#GLOW.stopped + 1] = frame
end
GLOW_STUB = GLOW
DBICON_STUB = { objects = {}, buttons = {}, databases = {}, iconOverrides = {}, registerCount = 0 }
function DBICON_STUB:Register(name, object, db)
  if not object or not object.icon then error("Can't register LDB objects without icons set!") end
  if self.failNextRegister then
    local err = self.failNextRegister
    self.failNextRegister = nil
    error(err)
  end
  self.registerCount = self.registerCount + 1
  self.objects[name] = object
  self.databases[name] = db
  local button = CreateFrame("Button", "LibDBIcon10_" .. name, nil)
  button:SetShown(not (db and db.hide))
  self.buttons[name] = button
end
function DBICON_STUB:IsRegistered(name) return self.objects[name] ~= nil end
function DBICON_STUB:Refresh(name, db)
  local button = self.buttons[name]
  if not button then return end
  if db then self.databases[name] = db end
  local saved = self.databases[name]
  button:SetShown(not (saved and saved.hide))
end
function DBICON_STUB:Hide(name)
  local button = self.buttons[name]
  if button then button:Hide() end
end
function DBICON_STUB:Show(name)
  local button = self.buttons[name]
  if button then button:Show() end
end
function DBICON_STUB:SetButtonIcon(name, texture, size, framePoint, offsetX, offsetY)
  self.iconOverrides[name] = {
    texture = texture, size = size, framePoint = framePoint, offsetX = offsetX, offsetY = offsetY,
  }
end
LDB_STUB = { objects = {} }
function LDB_STUB:NewDataObject(name, object)
  if self.objects[name] then return nil end
  self.objects[name] = object
  return object
end
LibStub = function(name)
  if name == "LibEditMode" then return LIB end
  if name == "LibCustomGlow-1.0" then return GLOW end
  if name == "LibDataBroker-1.1" then return LDB_STUB end
  if name == "LibDBIcon-1.0" then return DBICON_STUB end
end

-- 对话框桩：模拟库的 dialog:Update（每次从池里取按钮、强制点亮，和 widgets/dialog.lua 一致）
local unpackArgs = table.unpack or unpack
local DIALOG_BUTTONS = {}
local DIALOG = { Buttons = {} }
function DIALOG.Buttons:GetChildren() return unpackArgs(DIALOG_BUTTONS) end
function DIALOG:Update(selection)
  self.selection = selection
  for i = 1, #DIALOG_BUTTONS do
    DIALOG_BUTTONS[i].layoutIndex = nil
    DIALOG_BUTTONS[i]:Hide()
  end
  local list = selection and LIB.frameButtons[selection.parent]
  if not list then return end
  for i, data in ipairs(list) do
    local button = DIALOG_BUTTONS[i]
    if not button then
      button = CreateFrame("Button", nil, self.Buttons)
      button.Text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      DIALOG_BUTTONS[i] = button
    end
    button.layoutIndex = i
    button.text = data.text
    button.Text:SetText(data.text)
    button:SetEnabled(true) -- 库的 "reset from pool"
    button:Show()
  end
end
LIB.internal.dialog = DIALOG
function LIB.internal:GetFrameButtons(frame)
  local list = LIB.frameButtons[frame]
  return list, list and #list or 0
end

function fireLibCallback(event, ...)
  for _, callback in ipairs(LIB.callbacks[event] or {}) do callback(...) end
end

function fireFrameHook(frame, event, ...)
  for _, callback in ipairs((frame.hookScripts and frame.hookScripts[event]) or {}) do
    callback(frame, ...)
  end
end

function check(name, cond, detail)
  if cond then
    PASS = PASS + 1
    print("[PASS] " .. name)
  else
    FAIL = FAIL + 1
    print("[FAIL] " .. name .. (detail and (" :: " .. tostring(detail)) or ""))
  end
end
