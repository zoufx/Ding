-- Ding/Native.lua
-- 职责：所有框体。
--   skill：插件自绘冷却图标（按角色区域配置动态生成）
--   track/target：客户端绘制图标（AuraContainer，每区域一个容器、一个组）
local addonName, ns = ...

ns.nativeReady = false
ns.nativeError = nil
ns.displayedCount = 0
ns.areaCount = 0

local STYLE = {
  swipeTex     = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe",
  overlayAtlas = "UI-HUD-CoolDownManager-IconOverlay",
  maskAtlas    = "UI-HUD-CoolDownManager-Mask",
  overlayInset = 9,
}

local LCG = LibStub and LibStub("LibCustomGlow-1.0", true)

local function StopOtherGlowTypes(customIcon)
  if not LCG then return end
  pcall(LCG.ButtonGlow_Stop, customIcon)
  pcall(LCG.PixelGlow_Stop, customIcon)
  pcall(LCG.AutoCastGlow_Stop, customIcon)
end

local function StopCustomIconGlow(customIcon)
  if not LCG then return end
  pcall(LCG.ProcGlow_Stop, customIcon)
  StopOtherGlowTypes(customIcon)
end

local function StartCustomIconGlow(customIcon)
  if not LCG then return end
  if rawget(customIcon, "_ProcGlow") then return end
  StopOtherGlowTypes(customIcon)
  pcall(LCG.ProcGlow_Start, customIcon, { startAnim = false, duration = 1 })
end

local function ResizeIconHost(host, iconSize)
  if not host or not iconSize then return end
  host:SetSize(iconSize, iconSize)
  if host._overlayFrame then host._overlayFrame:SetSize(iconSize + 32, iconSize + 32) end
end

--------------------------------------------------------------------------------
-- 共用样式
--------------------------------------------------------------------------------

local function BuildIconLayers(host, opts)
  opts = opts or {}
  local iconSize = opts.iconSize or ns.defaults.areaDisplay.iconSize
  if host.icon then
    ResizeIconHost(host, iconSize)
    return host.icon, host.cooldown
  end

  local icon = host:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints(host)
  if opts.texture then icon:SetTexture(opts.texture) end

  local mask = host:CreateMaskTexture()
  mask:SetAtlas(STYLE.maskAtlas)
  mask:SetAllPoints(icon)
  icon:AddMaskTexture(mask)

  local ovFrame = CreateFrame("Frame", nil, host)
  ovFrame:SetPoint("CENTER", host, "CENTER")
  ovFrame:SetSize(iconSize + 32, iconSize + 32)
  ovFrame:SetFrameLevel(host:GetFrameLevel() + 2)
  host._overlayFrame = ovFrame
  local overlay = ovFrame:CreateTexture(nil, "OVERLAY")
  overlay:SetAtlas(STYLE.overlayAtlas)
  overlay:SetPoint("TOPLEFT", host, "TOPLEFT", -STYLE.overlayInset, STYLE.overlayInset - 1)
  overlay:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", STYLE.overlayInset, -(STYLE.overlayInset - 1))

  local cd = CreateFrame("Cooldown", nil, host, "CooldownFrameTemplate")
  cd:SetAllPoints(host)
  cd:SetSwipeTexture(STYLE.swipeTex)
  cd:SetReverse(opts.reverse)
  cd:SetHideCountdownNumbers(false)
  if opts.auraSwipe then
    local c = CooldownViewerConstants and CooldownViewerConstants.ITEM_AURA_COLOR
    if c then cd:SetSwipeColor(c:GetRGBA()) else cd:SetSwipeColor(1, 0.95, 0.57, 0.7) end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetDrawBling then cd:SetDrawBling(false) end
    if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
    if cd.SetUseAuraDisplayTime then cd:SetUseAuraDisplayTime(true) end
  else
    local c = CooldownViewerConstants and CooldownViewerConstants.ITEM_COOLDOWN_COLOR
    if c then cd:SetSwipeColor(c:GetRGBA()) else cd:SetSwipeColor(0, 0, 0, 0.7) end
  end
  if opts.auraDisplayTime and cd.SetUseAuraDisplayTime then cd:SetUseAuraDisplayTime(true) end

  host.icon, host.cooldown = icon, cd
  return icon, cd
end

local function ApplyClientIconStyle(clientIcon, iconSize, auraSwipe)
  ResizeIconHost(clientIcon, iconSize)
  local icon, cd = BuildIconLayers(clientIcon, {
    iconSize = iconSize,
    reverse = true,
    auraDisplayTime = true,
    auraSwipe = auraSwipe,
  })
  clientIcon:SetIcon(icon)
  clientIcon:SetDurationCooldown(cd)
end

local function ApplyAreaAnchor(frame, areaId, align)
  local proxy = ns.EditMode and ns.EditMode.GetProxy and ns.EditMode.GetProxy(areaId)
  if not proxy then return end
  frame:ClearAllPoints()
  if align == "right" then
    frame:SetPoint("TOPRIGHT", proxy, "TOPRIGHT")
  elseif align == "center" then
    frame:SetPoint("CENTER", proxy, "CENTER")
  else
    frame:SetPoint("TOPLEFT", proxy, "TOPLEFT")
  end
end

--------------------------------------------------------------------------------
-- AuraContainer：track / target
--------------------------------------------------------------------------------

local containers = {}

-- unit/filter 与区域类型硬绑定，不作为区域类型配置字段，也不进任何存档
local function GetAuraTypeBinding(areaType)
  if areaType == ns.AreaType.TRACK then
    return "player", "HELPFUL|INCLUDE_NAME_PLATE_ONLY"
  elseif areaType == ns.AreaType.TARGET then
    return "target", "HARMFUL|PLAYER"
  end
end

local function BuildAuraCandidateMap(area)
  local include = {}
  for _, assoc in ipairs(area.skills or {}) do
    local skill = ns.GetSkill(assoc.skill)
    local learned = type(skill) == "table" and type(ns.skillLearned) == "table"
      and ns.skillLearned[skill.id] == true
    if learned then
      local data = skill.modes and skill.modes[assoc.mode]
      if type(data) ~= "table" then data = nil end
      for _, auraId in ipairs(data and data.auraIDs or {}) do
        include[auraId] = true
      end
    end
  end
  return include
end

local function CandidateSignature(map)
  local ids = {}
  for id in pairs(map) do ids[#ids + 1] = id end
  table.sort(ids)
  return table.concat(ids, ",")
end

local function ResizeContainerFrames(c, groupKey, iconSize)
  local count = 0
  if type(c.GetAuraGroupFrameCount) == "function" then
    local ok, n = pcall(c.GetAuraGroupFrameCount, c, groupKey)
    if ok and type(n) == "number" then count = n end
  end
  for i = 1, count do
    local ok, clientIcon = pcall(c.GetAuraGroupFrame, c, groupKey, i)
    if ok and clientIcon then ResizeIconHost(clientIcon, iconSize) end
  end
end

local function SyncContainerFrame(area, display, hidden)
  local rec = containers[area.id]
  if not rec then
    local unit, filter = GetAuraTypeBinding(area.type)
    if not unit then return end

    local c = CreateFrame("AuraContainer", "DingArea_" .. area.id, UIParent, "CustomAuraContainerTemplate")
    c:SetEnabled(false)
    c:Hide()

    local map = BuildAuraCandidateMap(area)
    local ok = pcall(c.AddAuraGroup, c, "G", filter, {
      candidateFilters = { includeSpellIDs = map },
      maxFrameCount = display.maxCount,
      initializeFrame = function(clientIcon)
        local d = ns.GetAreaDisplay(ns.GetActiveLayoutName(), area.id)
        ApplyClientIconStyle(clientIcon, d.iconSize, true)
      end,
    })
    if not ok then
      ns.nativeError = "区域容器创建失败：" .. tostring(area.id)
      ns.RecordErrorLog("container", area.id, ns.nativeError)
      return
    end
    c:SetUnit(unit)
    rec = {
      frame = c,
      areaType = area.type,
      candidateSig = CandidateSignature(map),
      displaySig = nil,
    }
    containers[area.id] = rec
  end

  local c = rec.frame
  if rec.areaType ~= area.type then return end

  local map = BuildAuraCandidateMap(area)
  local sig = CandidateSignature(map)
  if sig ~= rec.candidateSig then
    local ok = pcall(c.SetAuraGroupCandidateFilters, c, "G", { includeSpellIDs = map })
    if ok then rec.candidateSig = sig end
  end

  local displaySig = tostring(display.iconSize) .. "|" .. tostring(display.spacing) .. "|" .. tostring(display.maxCount)
  if rec.displaySig ~= displaySig then
    pcall(c.SetAuraGroupLayout, c, "G", {
      elementSpacing = display.spacing,
      lineSpacing = display.spacing,
      elementWidth = display.iconSize,
      elementHeight = display.iconSize,
    })
    pcall(c.SetAuraGroupMaxFrameCount, c, "G", display.maxCount)
    ResizeContainerFrames(c, "G", display.iconSize)
    rec.displaySig = displaySig
  end

  local unit = GetAuraTypeBinding(area.type)
  c:SetUnit(unit)
  ApplyAreaAnchor(c, area.id, display.align)
  c:SetEnabled(true)
  if hidden then c:Hide() else c:Show() end
end

local function SyncContainers(entries, dirty)
  local used = {}
  for _, entry in ipairs(entries or {}) do
    local area = entry.area
    if area and (area.type == ns.AreaType.TRACK or area.type == ns.AreaType.TARGET) then
      used[area.id] = true
      if dirty[area.id] then SyncContainerFrame(area, entry.display, entry.hidden) end
    end
  end
  for id, rec in pairs(containers) do
    if dirty[id] and not used[id] then rec.frame:Hide() end
  end
end

--------------------------------------------------------------------------------
-- 自绘冷却图标
--------------------------------------------------------------------------------

local customIconPools = {}

local function ApplyCustomIconCooldown(customIcon, skill, dur)
  local old = customIcon._customIconSuppressDone
  customIcon._customIconSuppressDone = true
  local ok, err = pcall(function() customIcon.cooldown:SetCooldownFromDurationObject(dur) end)
  customIcon._customIconSuppressDone = old
  if not ok then ns.RecordErrorLog("cooldown", skill.id, "SetCooldownFromDurationObject 失败：" .. tostring(err)) end
end

local function ClearCustomIconCooldown(customIcon, skill)
  local old = customIcon._customIconSuppressDone
  customIcon._customIconSuppressDone = true
  local ok, err = pcall(function() customIcon.cooldown:Clear() end)
  customIcon._customIconSuppressDone = old
  if not ok then ns.RecordErrorLog("cooldown", skill.id, "Cooldown:Clear 失败：" .. tostring(err)) end
end

local function CreateCustomIcon(skill, mode, iconSize, poolKey)
  local f = CreateFrame("Frame", nil, UIParent)
  local texture = skill.texture
    or (skill.spells and skill.spells[1] and C_Spell.GetSpellTexture(skill.spells[1]))
  local icon, cd = BuildIconLayers(f, {
    iconSize = iconSize,
    reverse = false,
    texture = texture,
    auraSwipe = mode ~= ns.Mode.MISSING,
  })
  f.skill, f.mode, f._customIconPoolKey = skill, mode, poolKey
  f.icon, f.cooldown = icon, cd

  if mode == ns.Mode.COOLDOWN then
    pcall(function()
      f.cooldown:SetScript("OnCooldownDone", function()
        if f._customIconSuppressDone then return end
        if ns.Runtime and ns.Runtime.OnCooldownDone then
          local ok, err = pcall(ns.Runtime.OnCooldownDone, ns.Runtime, f.skill)
          if not ok then ns.RecordErrorLog("render", "OnCooldownDone", tostring(err)) end
        end
      end)
    end)
  end
  f:Hide()
  return f
end

local function TakeCustomIcon(skill, mode, iconSize)
  local key = skill.id .. ":" .. mode
  local pool = customIconPools[key]
  if not pool then pool = {}; customIconPools[key] = pool end
  local customIcon = table.remove(pool) or CreateCustomIcon(skill, mode, iconSize, key)
  ResizeIconHost(customIcon, iconSize)
  return customIcon, key
end

local function ReturnCustomIcon(customIcon)
  StopCustomIconGlow(customIcon)
  customIcon._customIconSuppressDone = true
  pcall(function() customIcon.cooldown:Clear() end)
  customIcon:Hide()
  customIcon:SetAlpha(1)
  customIcon._customIconSuppressDone = false
  local pool = customIconPools[customIcon._customIconPoolKey]
  if pool then pool[#pool + 1] = customIcon end
end

local areaFrames = {}
local areaCustomIcons = {}
local areaCustomIconOwners = {}

function ns.InitNativeFrames()
  if ns.nativeReady then return true end
  if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
    if not C_AddOns.LoadAddOn("Blizzard_AuraContainer") then
      ns.nativeError = "Blizzard_AuraContainer 加载失败"
      return false
    end
  end
  ns.nativeReady = true
  return true
end

--------------------------------------------------------------------------------
-- 配置窗口只读预览
--------------------------------------------------------------------------------

local function RuntimeHidden()
  local E = ns.EditMode
  return (E and E.configPreviewOpen == true) or (ns.Runtime and ns.Runtime.suppressed == true)
end

--------------------------------------------------------------------------------
-- 配置窗口选中区域：只读高亮描边（不画图标、不拦截鼠标）
--------------------------------------------------------------------------------

-- 与原生 EditModeSystemTemplates.lua 的 EditModeSystemSelectionLayout 相同；
-- 图集沿用编辑模式的高亮套件，只做视觉描边。
local CONFIG_HIGHLIGHT_TEXTURE_KIT = "editmode-actionbar-highlight"
local CONFIG_HIGHLIGHT_LAYOUT = {
  TopRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
  TopLeftCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
  BottomLeftCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
  BottomRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
  TopEdge = { atlas = "_%s-NineSlice-EdgeTop" },
  BottomEdge = { atlas = "_%s-NineSlice-EdgeBottom" },
  LeftEdge = { atlas = "!%s-NineSlice-EdgeLeft" },
  RightEdge = { atlas = "!%s-NineSlice-EdgeRight" },
  Center = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 },
}

local function IsSecretConfigValue(v)
  if type(issecretvalue) ~= "function" then return false end
  local ok, secret = pcall(issecretvalue, v)
  return ok and secret == true
end

local function EnsureConfigHighlightFrame()
  if ns.configHighlightFrame then return ns.configHighlightFrame end
  if ns.configHighlightStyleFailed then return nil end
  if type(NineSliceUtil) ~= "table" or type(NineSliceUtil.ApplyLayout) ~= "function" then
    ns.configHighlightStyleFailed = true
    ns.RecordErrorLog("configHighlight", "style", "NineSliceUtil.ApplyLayout 不可用")
    return nil
  end
  local f = CreateFrame("Frame", nil, UIParent, "DisableUntrustedLayoutScriptsTemplate")
  if not f then return nil end
  f:SetFrameStrata("MEDIUM")
  local ok, err = pcall(NineSliceUtil.ApplyLayout, f, CONFIG_HIGHLIGHT_LAYOUT, CONFIG_HIGHLIGHT_TEXTURE_KIT)
  if not ok then
    ns.configHighlightStyleFailed = true
    f:Hide()
    f:SetParent(nil)
    ns.RecordErrorLog("configHighlight", "style", tostring(err))
    return nil
  end
  f:Hide()
  ns.configHighlightFrame = f
  return f
end

local function GetConfigHighlightTarget(areaId)
  local E = ns.EditMode
  if not (E and E.configPreviewOpen and E.GetProxy) then return nil end
  local target = E.GetProxy(areaId)
  if not target or not target:IsShown() then return nil end
  local ok, width, height = pcall(target.GetSize, target)
  if not ok or type(width) ~= "number" or type(height) ~= "number" then return nil end
  if IsSecretConfigValue(width) or IsSecretConfigValue(height) then return nil end
  if width <= 0 or height <= 0 then return nil end
  return target
end

local configHighlightErrorArea = nil

local function SyncConfigHighlight()
  local areaId = ns.configHighlightAreaId
  local target = areaId and GetConfigHighlightTarget(areaId) or nil
  local f = ns.configHighlightFrame
  if not target then
    if f then
      pcall(f.Hide, f)
      pcall(f.ClearAllPoints, f)
    end
    return
  end
  if not f then
    f = EnsureConfigHighlightFrame()
    if not f then return end
  end
  local ok, err = pcall(function()
    f:ClearAllPoints()
    f:SetFrameStrata(target:GetFrameStrata())
    f:SetFrameLevel(target:GetFrameLevel() + 10)
    f:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
    f:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
  end)
  if ok then
    f:Show()
    configHighlightErrorArea = nil
  else
    pcall(f.Hide, f)
    pcall(f.ClearAllPoints, f)
    if configHighlightErrorArea ~= areaId then
      configHighlightErrorArea = areaId
      ns.RecordErrorLog("configHighlight", areaId, tostring(err))
    end
  end
end

ns.configHighlightAreaId = nil
ns.configHighlightFrame = nil

-- 唯一入口：配置窗口把当前选中的区域 id 交给这里；nil 表示不高亮。
function ns.SetConfigHighlightArea(areaId)
  ns.configHighlightAreaId = areaId
  SyncConfigHighlight()
end

--------------------------------------------------------------------------------
-- 渲染
--------------------------------------------------------------------------------

local function GetOrCreateAreaFrame(areaId)
  local frame = areaFrames[areaId]
  if frame then return frame end
  frame = CreateFrame("Frame", nil, UIParent)
  frame:SetSize(1, 1)
  frame:SetFrameStrata("MEDIUM")
  areaFrames[areaId] = frame
  return frame
end

local function ApplyCustomIconMode(customIcon, skill, mode)
  if mode == ns.Mode.COOLDOWN then
    StopCustomIconGlow(customIcon)
    local spellId = ns.FirstKnownSpell(skill)
    local ok, dur = pcall(C_Spell.GetSpellCooldownDuration, spellId, true)
    if not ok then
      ns.RecordErrorLog("cooldown", skill.id, "GetSpellCooldownDuration 调用失败：" .. tostring(dur))
    elseif dur then
      ApplyCustomIconCooldown(customIcon, skill, dur)
    else
      ClearCustomIconCooldown(customIcon, skill)
    end
  else
    StartCustomIconGlow(customIcon)
    ClearCustomIconCooldown(customIcon, skill)
  end
end

local function DrawSkillArea(entry, usedAreas, usedCustomIcons)
  local area = entry.area
  local count = 0
  if area.type ~= ns.AreaType.SKILL then return 0 end
  local frame = GetOrCreateAreaFrame(area.id)
  usedAreas[area.id] = true
  local display = entry.display
  local visible = entry.skills or {}
  local n = #visible

  if n == 0 then
    frame:Hide()
  else
    local icon, gap = display.iconSize, display.spacing
    local step = icon + gap
    frame:SetSize(n * icon + (n - 1) * gap, icon)
    ApplyAreaAnchor(frame, area.id, display.align)
    frame:Show()

    for i, item in ipairs(visible) do
      local key = area.id .. ":" .. item.assocIndex
      local customIcon = areaCustomIcons[key]
      if customIcon and (customIcon.skill ~= item.skill or customIcon.mode ~= item.mode) then
        StopCustomIconGlow(customIcon)
        ReturnCustomIcon(customIcon)
        areaCustomIcons[key] = nil
        customIcon = nil
      end
      if not customIcon then
        customIcon = TakeCustomIcon(item.skill, item.mode, icon)
        areaCustomIcons[key] = customIcon
      else
        ResizeIconHost(customIcon, icon)
      end
      areaCustomIconOwners[key] = area.id
      usedCustomIcons[key] = true
      customIcon:ClearAllPoints()
      if display.align == "right" then
        customIcon:SetPoint("RIGHT", frame, "RIGHT", -(i - 1) * step, 0)
      else
        customIcon:SetPoint("LEFT", frame, "LEFT", (i - 1) * step, 0)
      end
      customIcon:Show()
      ApplyCustomIconMode(customIcon, item.skill, item.mode)
    end
    count = n
  end
  return count
end

local function CleanupSkillAreas(dirty, usedAreas, usedCustomIcons)
  for key, customIcon in pairs(areaCustomIcons) do
    local owner = areaCustomIconOwners[key]
    if owner and dirty[owner] and not usedCustomIcons[key] then
      StopCustomIconGlow(customIcon)
      customIcon:Hide()
    end
  end
  for areaId, frame in pairs(areaFrames) do
    if dirty[areaId] and not usedAreas[areaId] then frame:Hide() end
  end
end

-- 仅差异更新指定区域；其余区域的图标、发光、冷却刷和容器不触碰。
function ns.ApplyRuntimeDisplay(entries, dirty)
  if not ns.InitNativeFrames() then return end
  if not ns.InitEditMode or not ns.InitEditMode() then return end
  local usedAreas, usedCustomIcons = {}, {}
  local count = 0
  for _, entry in ipairs(entries or {}) do
    local id = entry.area.id
    if dirty[id] then
      count = count + DrawSkillArea(entry, usedAreas, usedCustomIcons)
    end
  end
  CleanupSkillAreas(dirty, usedAreas, usedCustomIcons)
  local total = 0
  for _, entry in ipairs(entries or {}) do
    if entry.area.type == ns.AreaType.SKILL then total = total + #(entry.skills or {}) end
  end
  ns.areaCount, ns.displayedCount = total, total
  SyncContainers(entries, dirty)
  if RuntimeHidden() then
    for _, frame in pairs(areaFrames) do frame:Hide() end
    for _, customIcon in pairs(areaCustomIcons) do customIcon:Hide() end
    for _, rec in pairs(containers) do rec.frame:Hide() end
  end
  SyncConfigHighlight()
end

function ns.HideAllDisplay()
  for key, customIcon in pairs(areaCustomIcons) do
    ReturnCustomIcon(customIcon)
    areaCustomIcons[key] = nil
  end
  for id, frame in pairs(areaFrames) do
    pcall(function() frame:Hide(); frame:SetParent(nil) end)
    areaFrames[id] = nil
  end
  for _, rec in pairs(containers) do
    rec.frame:Hide()
  end
  ns.areaCount = 0
  ns.displayedCount = 0
  SyncConfigHighlight()
end

-- 区域被配置窗口删除后，清掉它独占的显示对象；正常刷新仍负责隐藏/复用。
function ns.RemoveAreaDisplay(areaId)
  local prefix = tostring(areaId) .. ":"
  for key, customIcon in pairs(areaCustomIcons) do
    if string.sub(tostring(key), 1, #prefix) == prefix then
      StopCustomIconGlow(customIcon)
      ReturnCustomIcon(customIcon)
      areaCustomIcons[key] = nil
    end
  end

  local frame = areaFrames[areaId]
  if frame then
    frame:Hide()
    frame:SetParent(nil)
    areaFrames[areaId] = nil
  end

  local rec = containers[areaId]
  if rec then
    local c = rec.frame
    c:Hide()
    local name = "DingArea_" .. tostring(areaId)
    if _G[name] == c then _G[name] = nil end
    c:SetParent(nil)
    containers[areaId] = nil
  end
  SyncConfigHighlight()
end

function ns.PrintDebugInfo()
  local parts = {}
  for id in pairs(ns.GetSkillPool()) do
    for _, mode in ipairs({ ns.Mode.READY, ns.Mode.COOLDOWN, ns.Mode.MISSING }) do
      local pool = customIconPools[id .. ":" .. mode]
      if pool then parts[#parts + 1] = id .. ":" .. mode .. " 空闲图标=" .. tostring(#pool) end
    end
  end
  local containerCount = 0
  for _ in pairs(containers) do containerCount = containerCount + 1 end
  print("|cff33ff99Ding|r " .. table.concat(parts, "，") ..
    "；容器=" .. tostring(containerCount) ..
    "；显示中=" .. tostring(ns.displayedCount) ..
    (ns.nativeError and ("；错误=" .. ns.nativeError) or ""))
end
