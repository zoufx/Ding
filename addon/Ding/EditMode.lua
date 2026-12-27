-- Ding/EditMode.lua
-- 职责：把角色区域实例的位置接进原生编辑模式（LibEditMode）。
-- 区域 / 显示配置全在 DingCharacterDB；布局数据按当前角色存。
-- 只有 hidden 即时存档；position 与显示字段进 staged，原生保存提交，撤销/退出回滚。
local addonName, ns = ...
local LCG = LibStub and LibStub("LibCustomGlow-1.0", true)

local function CurrentLayoutName()
  return ns.EditMode.currentLayout or ns.GetActiveLayoutName() or "default"
end

local function AreaList()
  return ns.GetCharacterDB().areas
end

local function AreaDisplay(areaId)
  return ns.GetAreaDisplay(CurrentLayoutName(), areaId)
end

local function AreaLabel(area)
  return "Ding: " .. tostring(area.name or area.id)
end

local function AreaPanelLabel(area)
  return area.name or area.id
end

ns.EditMode = {
  proxies = {},
  ready = false,
  failed = false,
  library = nil,
  editing = false,
  configPreviewOpen = false,
  currentLayout = nil,
  staged = {},
  dirty = false,
  savedDuringExit = false,
}

local proxies = ns.EditMode.proxies
local BuildPreview
local SyncUndoButton
local pendingLayoutSource

local function NotifyRuntime(opts)
  if ns.Runtime and ns.Runtime.Notify then ns.Runtime:Notify(opts) end
end

local function PreviewShouldShow(id)
  local E = ns.EditMode
  return (E.editing or E.configPreviewOpen) and not ns.IsAreaHidden(id)
end

function ns.EditMode.GetProxy(id)
  return proxies[id]
end

local function ValidatePos(pos)
  if type(pos) ~= "table" then return nil end
  local point = pos.point
  local x, y = pos.x, pos.y
  if type(point) ~= "string" or point == "" then return nil end
  if type(x) ~= "number" or x ~= x then return nil end
  if type(y) ~= "number" or y ~= y then return nil end
  return { point = point, x = x, y = y }
end

local function ApplyProxyPos(proxy, pos)
  if not proxy or not pos then return end
  proxy:ClearAllPoints()
  proxy:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
end

local function DefaultPos()
  local p = ns.defaults.areaPosition
  return { point = p.point, x = p.x, y = p.y }
end

-- 已保存的位置：DingCharacterDB.areaLayout[当前布局][区域id]；没有记录就用统一默认位置。
-- 撤销/回滚的参照点是“存档”，不是进入编辑模式时的位置。
local function SavedPos(areaId)
  local rec = ns.GetAreaLayout(CurrentLayoutName(), areaId)
  local pos = rec and ValidatePos(rec.position)
  return pos or DefaultPos()
end

local function CommitPosition(areaId, layoutName, pos)
  local rec = ns.GetAreaLayout(layoutName or "default", areaId, true)
  if rec then rec.position = pos end
end

local function StageField(areaId, field, value)
  if field == "hidden" then return end
  local E = ns.EditMode
  local s = E.staged[areaId]
  if not s then s = {}; E.staged[areaId] = s end
  s[field] = ns.CopyTable(value)
  E.dirty = true
  E.savedDuringExit = false
  -- 暂存一变就同步撤销按钮：v20 移动后库里只走 UpdatePosition，不再重建对话框。
  SyncUndoButton()
end

local function CommitStaged()
  local E = ns.EditMode
  local layoutName = E.currentLayout or "default"
  for areaId, fields in pairs(E.staged) do
    local rec = ns.GetAreaLayout(layoutName, areaId, true)
    if rec then
      for field, value in pairs(fields) do
        if field ~= "hidden" then
          rec[field] = ns.CopyTable(value)
        end
      end
    end
  end
  E.staged = {}
  E.dirty = false
end

local function MarkNativeDirty()
  if EditModeManagerFrame and EditModeManagerFrame.SetHasActiveChanges then
    pcall(EditModeManagerFrame.SetHasActiveChanges, EditModeManagerFrame, true)
  end
  if EditModeManagerFrame and EditModeManagerFrame.TryShowUnsavedChangesGlow then
    pcall(EditModeManagerFrame.TryShowUnsavedChangesGlow, EditModeManagerFrame)
  end
end

-- 原生是否还有未保存变更：只读遍历原生注册系统（我们的代理不在其中）。
-- 2026-12-11 工坊实测：本客户端 registeredSystemFrames 是普通 table（55 项），
-- 每项 HasActiveChanges() 可读、0 次失败，编辑模式关闭时也能读。
local function NativeSystemsDirty()
  local frame = EditModeManagerFrame
  if not frame then return true end          -- 读不到就保守：不熄
  local list = frame.registeredSystemFrames
  if type(list) ~= "table" then return true end
  for _, sf in ipairs(list) do
    if sf and type(sf.HasActiveChanges) == "function" then
      local ok, dirty = pcall(sf.HasActiveChanges, sf)
      if not ok or dirty then return true end
    end
  end
  return false
end

-- 我们自己已经没有未保存变更时，把全局标志交还给原生（对齐原生 CheckForSystemActiveChanges 的效果）：
-- 原生也没有脏 → 熄灭「保存」「撤销所有变更」；原生有脏 → 保持亮，不误熄。
local function ReleaseNativeDirty()
  local E = ns.EditMode
  if E.dirty then return end
  if NativeSystemsDirty() then return end
  local frame = EditModeManagerFrame
  if frame and type(frame.SetHasActiveChanges) == "function" then
    pcall(frame.SetHasActiveChanges, frame, false)
  end
end

-- 让当前打开的对话框重算一次：保存 / 撤销所有变更这两个时机库自己不会刷新
local function RefreshDialogs()
  local lib = ns.EditMode.library
  if not (lib and lib.RefreshFrameSettings) then return end
  for _, proxy in pairs(proxies) do
    if proxy then lib:RefreshFrameSettings(proxy) end
  end
end

function ns.EditMode.SavePosition(areaId, layoutName, point, x, y)
  local pos = ValidatePos({ point = point, x = x, y = y })
  if not pos then return end
  local E = ns.EditMode
  if E.editing then
    E.currentLayout = layoutName or E.currentLayout
    StageField(areaId, "position", pos)
    MarkNativeDirty()
  else
    CommitPosition(areaId, layoutName, pos)
  end
end

local function SyncProxiesToLayout(layoutName)
  local key = layoutName or "default"
  for _, area in ipairs(AreaList()) do
    local proxy = proxies[area.id]
    if proxy then
      local rec = ns.GetAreaLayout(key, area.id)
      local pos = rec and ValidatePos(rec.position) or DefaultPos()
      ApplyProxyPos(proxy, pos)
      BuildPreview(proxy, area.id)
    end
  end
end

function ns.EditMode.ApplyLayout(layoutName)
  if ns.EditMode.editing then return end
  SyncProxiesToLayout(layoutName)
end

--------------------------------------------------------------------------------
-- 编辑模式面板：在原生「高级选项」里作为第四类（标题 + 两列网格）出现，
-- 由 AdvancedOptionsContainer 的垂直布局自动摆放、计入高度；
-- 切基础/高级时随容器自动显隐（原生 LayoutSettings 管）。
-- 显隐是“即时存档”型（与原生勾选一致）：不参与 staged / 保存 / 撤销。
--------------------------------------------------------------------------------

local TITLE_INDEX, CONTAINER_INDEX = 100, 101

local function GetPanelParts()
  local frame = EditModeManagerFrame
  local account = frame and frame.AccountSettings
  local scroll = account and account.SettingsContainer
  if not scroll or type(scroll.GetScrollChild) ~= "function" then return nil end
  local ok, child = pcall(scroll.GetScrollChild, scroll)
  if not ok or not child then return nil end
  return child.AdvancedOptionsContainer, scroll
end

local function UpdatePanelChecks()
  local E = ns.EditMode
  if not E.panelChecks then return end
  for _, item in ipairs(E.panelChecks) do
    pcall(function() item.frame:SetChecked(not ns.IsAreaHidden(item.id)) end)
  end
end

local function BuildPanelBlock()
  local E = ns.EditMode
  if E.panelBlock then return E.panelBlock end
  local adv, scroll = GetPanelParts()
  if not adv then return nil end

  local title = CreateFrame("Frame", nil, adv)
  title:SetSize(225, 32)
  title.layoutIndex = TITLE_INDEX
  local fs = title:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  fs:SetText("Ding")
  fs:SetPoint("LEFT", title, "LEFT", 6, 0)

  local block = CreateFrame("Frame", nil, adv, "EditModeManagerSettingsOptionsContainerTemplate")
  block.layoutIndex = CONTAINER_INDEX

  local checks = {}
  for i, area in ipairs(AreaList()) do
    local row = CreateFrame("Frame", nil, block, "EditModeManagerSettingCheckButtonTemplate")
    row.layoutIndex = i
    if row.Label and row.Label.SetText then row.Label:SetText(AreaPanelLabel(area)) end
    local cb = row.Button
    if cb then
      cb:SetScript("OnClick", function(button)
        ns.SetAreaHidden(area.id, button:GetChecked() ~= true)
      end)
    end
    checks[#checks + 1] = { frame = cb, id = area.id }
  end

  -- 空方案不占位：没有区域时连「Ding」标题也不显示。
  local hasAreas = #checks > 0
  title:SetShown(hasAreas)
  block:SetShown(hasAreas)

  adv.DingTitle, adv.DingContainer = title, block
  E.panelTitle, E.panelBlock, E.panelScroll, E.panelChecks = title, block, scroll, checks
  return block
end

-- 区域增删后原生高级选项里的行需要跟着当前 AreaList 重建；正常使用只在非编辑模式发生。
local function ResetPanelBlock()
  local E = ns.EditMode
  local frame = EditModeManagerFrame
  local account = frame and frame.AccountSettings
  local scroll = account and account.SettingsContainer
  local adv
  if scroll and type(scroll.GetScrollChild) == "function" then
    local ok, child = pcall(scroll.GetScrollChild, scroll)
    if ok and child then adv = child.AdvancedOptionsContainer end
  end

  if E.panelBlock then
    E.panelBlock:Hide()
    E.panelBlock:SetParent(nil)
  end
  if E.panelTitle then
    E.panelTitle:Hide()
    E.panelTitle:SetParent(nil)
  end
  if adv and adv.DingContainer == E.panelBlock then adv.DingContainer = nil end
  if adv and adv.DingTitle == E.panelTitle then adv.DingTitle = nil end
  E.panelTitle, E.panelBlock, E.panelScroll, E.panelChecks = nil, nil, nil, nil
end

local function ApplyProxyVisibility()
  local E = ns.EditMode
  for id, proxy in pairs(proxies) do
    if ns.IsAreaHidden(id) then proxy:Hide() else proxy:Show() end
    if proxy.preview then
      proxy.preview:SetShown(PreviewShouldShow(id))
    end
  end
end

-- 配置窗口打开时的只读预览：复用编辑模式的预览纹理与代理位置，
-- 只切换 preview 的显隐，不进入编辑模式，不显示 LibEditMode 的选中/拖动框。
function ns.EditMode.SetConfigPreviewOpen(open)
  local E = ns.EditMode
  open = open and true or false
  if E.configPreviewOpen == open then return end
  E.configPreviewOpen = open
  ApplyProxyVisibility()
  NotifyRuntime()
end

function ns.EditMode.SyncPanel()
  local E = ns.EditMode
  if not E.ready or E._syncing then return end
  local frame = EditModeManagerFrame
  if not frame then return end
  E._syncing = true
  local ok, err = pcall(function()
    ApplyProxyVisibility()
    local shown = false
    pcall(function() shown = frame:IsShown() end)
    if shown then
      local built = false
      if not E.panelBlock then built = BuildPanelBlock() ~= nil end
      if built then pcall(function() frame:Layout() end) end
      if E.panelScroll then pcall(function() E.panelScroll:UpdateScrollChildRect() end) end
    end
    UpdatePanelChecks()
  end)
  E._syncing = false
  if not ok and ns.RecordErrorLog then
    ns.RecordErrorLog("render", "panel", tostring(err))
  end
end

local function SchedulePanelSync()
  local E = ns.EditMode
  if E._syncQueued then return end
  E._syncQueued = true
  C_Timer.After(0, function()
    E._syncQueued = false
    if E.ready then ns.EditMode.SyncPanel() end
  end)
end

function ns.EditMode.OnEnter()
  local E = ns.EditMode
  if E.editing then return end
  E.editing = true
  E.currentLayout = E.library and E.library:GetActiveLayoutName() or nil
  E.staged = {}
  E.dirty = false
  E.savedDuringExit = false
  SchedulePanelSync()
  NotifyRuntime()
end

function ns.EditMode.OnExit()
  local E = ns.EditMode
  if not E.editing then return end
  -- 原生保存可能发生在 OnHide 之后；延后一帧再决定是否回滚
  C_Timer.After(0, function()
    if not E.editing then return end
    local hadUnsaved = E.dirty and not E.savedDuringExit
    if hadUnsaved then
      for id, proxy in pairs(proxies) do
        ApplyProxyPos(proxy, SavedPos(id))
      end
    end
    E.editing = false
    E.staged = {}
    E.dirty = false
    E.savedDuringExit = false
    E.currentLayout = ns.GetActiveLayoutName()
    ApplyProxyVisibility()
    -- 退出时按当前活动布局再兜底一次（正常切布局已在 OnLayout 刷新）
    ns.EditMode.ApplyLayout(E.currentLayout)
    NotifyRuntime()
    ReleaseNativeDirty()
  end)
end

function ns.EditMode.OnNativeSave()
  local E = ns.EditMode
  if not E.editing then return end
  E.savedDuringExit = true
  CommitStaged()
  RefreshDialogs()
end

-- 撤销所有变更：和原生一样回到“已保存”（不是进入编辑模式时）
function ns.EditMode.OnNativeRevert()
  local E = ns.EditMode
  if not E.editing then return end
  for id, proxy in pairs(proxies) do
    ApplyProxyPos(proxy, SavedPos(id))
  end
  E.staged = {}
  E.dirty = false
  E.savedDuringExit = false
  for id, proxy in pairs(proxies) do BuildPreview(proxy, id) end
  NotifyRuntime()
  RefreshDialogs()
  ReleaseNativeDirty()
end

-- 单个区域撤销：回到已保存的位置
function ns.EditMode.UndoRegion(id)
  local E = ns.EditMode
  if not E.editing or not proxies[id] then return end
  ApplyProxyPos(proxies[id], SavedPos(id))
  E.staged[id] = nil
  E.dirty = next(E.staged) ~= nil
  E.savedDuringExit = false
  BuildPreview(proxies[id], id)
  NotifyRuntime()
  if E.dirty then MarkNativeDirty() else ReleaseNativeDirty() end
  if E.library and E.library.RefreshFrameSettings then
    E.library:RefreshFrameSettings(proxies[id])
  end
end

function ns.EditMode.OnLayout(layoutName)
  local E = ns.EditMode
  local changed = layoutName ~= nil and layoutName ~= E.currentLayout
  E.currentLayout = layoutName or E.currentLayout
  if not E.editing then
    ns.EditMode.ApplyLayout(layoutName)
  elseif changed then
    -- 原生已处理保存/不保存；切布局完成后旧布局的暂存不能留到新布局。
    E.staged = {}
    E.dirty = false
    E.savedDuringExit = false
    ReleaseNativeDirty()
    SyncProxiesToLayout(E.currentLayout)
  end
  SchedulePanelSync()
  NotifyRuntime()
end

local function LayoutName(value)
  if type(value) == "table" then value = value.layoutName end
  if type(value) == "string" and value ~= "" then return value end
end

local function NativeLayoutExists(layoutName)
  local ok, layoutInfo = pcall(C_EditMode.GetLayouts)
  if not ok or type(layoutInfo) ~= "table" or type(layoutInfo.layouts) ~= "table" then return false end
  for _, layout in ipairs(layoutInfo.layouts) do
    if type(layout) == "table" and layout.layoutName == layoutName then return true end
  end
  return false
end

local function OnShowNewLayoutDialog(_, sourceLayout)
  pendingLayoutSource = LayoutName(sourceLayout) or LayoutName(ns.GetActiveLayoutName())
end

-- 原生签名：MakeNewLayout(newLayoutInfo, layoutType, layoutName, isLayoutImported)。
local function OnNewLayoutCreated(_, newLayoutInfo, layoutType, layoutName, isLayoutImported)
  local sourceName = pendingLayoutSource
  pendingLayoutSource = nil
  local targetName = LayoutName(layoutName)
  if not targetName or not NativeLayoutExists(targetName) then return end

  if isLayoutImported then
    ns.LayoutData.Delete(targetName)
  else
    ns.LayoutData.Copy(sourceName, targetName)
  end

  local E = ns.EditMode
  if ns.GetActiveLayoutName() == targetName then
    if E.editing then
      E.currentLayout = targetName
      SyncProxiesToLayout(targetName)
    else
      ns.EditMode.ApplyLayout(targetName)
    end
    SchedulePanelSync()
  end
  NotifyRuntime()
end

local function OnLayoutRenamed(oldName, newName)
  local E = ns.EditMode
  local activeName = ns.GetActiveLayoutName()
  local isCurrent = E.currentLayout == oldName or activeName == oldName or activeName == newName
  ns.LayoutData.Rename(oldName, newName)
  if isCurrent then
    if E.currentLayout == oldName then E.currentLayout = newName end
    if not E.editing then ns.EditMode.ApplyLayout(newName) end
    SchedulePanelSync()
  end
  NotifyRuntime()
end

local function OnLayoutDeleted(layoutName)
  ns.LayoutData.Delete(layoutName)
  NotifyRuntime()
end

local function HookLayoutLifecycle()
  if ns._nativeLayoutLifecycleHooked then return end
  ns._nativeLayoutLifecycleHooked = true
  pcall(hooksecurefunc, EditModeManagerFrame, "ShowNewLayoutDialog", OnShowNewLayoutDialog)
  pcall(hooksecurefunc, EditModeManagerFrame, "MakeNewLayout", OnNewLayoutCreated)
end

local function FindAreaById(id)
  for _, area in ipairs(AreaList()) do
    if area.id == id then return area end
  end
end

-- 每个区域都按 area.skills 逐条生成一枚预览图标（按配置顺序，重复也算）；
-- track/target 也只画配置技能本身，不按 auraIDs 展开；未学会的技能不进入预览。
local PREVIEW_ICON_MASK_ATLAS = "UI-HUD-CoolDownManager-Mask"
local PREVIEW_ICON_OVERLAY_ATLAS = "UI-HUD-CoolDownManager-IconOverlay"
local PREVIEW_ICON_OVERLAY_INSET = 9
local PREVIEW_SWIPE_TEXTURE = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"
local PREVIEW_COOLDOWN_SECONDS = 5

local function PreviewTextures(area)
  local textures = {}
  for _, assoc in ipairs(area.skills or {}) do
    local skill = ns.GetSkill(assoc.skill)
    local tex = skill and ns.GetSkillTexture(skill)
    local learned = type(ns.skillLearned) == "table" and ns.skillLearned[skill.id] == true
    if tex and learned then
      textures[#textures + 1] = { texture = tex, skill = skill, mode = assoc.mode }
    end
  end
  return textures
end

-- 预览只按实际配置出的图标绘制；maxCount 只负责截断，不再补位。
local function LimitPreviewTextures(textures, maxCount)
  local target = math.floor(maxCount)
  for i = #textures, target + 1, -1 do textures[i] = nil end
  return textures
end

local function StopPreviewEffects(preview)
  if not preview then return end
  for _, host in ipairs(preview._glowHosts or {}) do
    if LCG and type(LCG.ProcGlow_Stop) == "function" then
      pcall(LCG.ProcGlow_Stop, host)
    end
  end
  preview._glowHosts = nil
  preview._cooldownFrames = nil
  if preview.SetScript then pcall(preview.SetScript, preview, "OnUpdate", nil) end
end

local function BuildPreviewCooldown(preview, iconSize, gap, index, rightAligned, reverse)
  local cd = CreateFrame("Cooldown", nil, preview, "CooldownFrameTemplate")
  -- CooldownFrameTemplate 自带锚到父框的 TOPLEFT/BOTTOMRIGHT；不清掉会把冷却框拉成整排宽。
  cd:ClearAllPoints()
  cd:SetSize(iconSize, iconSize)
  if rightAligned then
    cd:SetPoint("RIGHT", preview, "RIGHT", -(index - 1) * (iconSize + gap), 0)
  else
    cd:SetPoint("LEFT", preview, "LEFT", (index - 1) * (iconSize + gap), 0)
  end
  cd:SetFrameLevel((preview:GetFrameLevel() or 1) + 1)
  cd:SetSwipeTexture(PREVIEW_SWIPE_TEXTURE)
  cd:SetReverse(reverse)
  cd:SetHideCountdownNumbers(false)
  local color = CooldownViewerConstants and CooldownViewerConstants.ITEM_AURA_COLOR
  if color then
    cd:SetSwipeColor(color:GetRGBA())
  else
    cd:SetSwipeColor(1, 0.95, 0.57, 0.7)
  end
  if cd.SetDrawEdge then cd:SetDrawEdge(false) end
  if cd.SetDrawBling then cd:SetDrawBling(false) end
  if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
  if cd.SetUseAuraDisplayTime then cd:SetUseAuraDisplayTime(true) end
  cd:SetCooldown(GetTime(), PREVIEW_COOLDOWN_SECONDS)
  return cd
end

BuildPreview = function(proxy, id)
  if proxy.preview then
    StopPreviewEffects(proxy.preview)
    proxy.preview:Hide()
    proxy.preview:SetParent(nil)
    proxy.preview = nil
  end

  local area = FindAreaById(id)
  if not area then return end
  local display = AreaDisplay(id)
  local icon, gap = display.iconSize, display.spacing
  local textures = LimitPreviewTextures(PreviewTextures(area), display.maxCount)
  local count = math.max(1, #textures)
  proxy:SetSize(count * icon + (count - 1) * gap, icon)

  local preview = CreateFrame("Frame", nil, proxy)
  preview:SetAllPoints(proxy)
  preview:Hide()
  local overlayFrame = CreateFrame("Frame", nil, preview)
  overlayFrame:SetAllPoints(preview)
  if overlayFrame.SetFrameLevel and preview.GetFrameLevel then
    overlayFrame:SetFrameLevel((preview:GetFrameLevel() or 1) + 2)
  end
  local rightAligned = area.type == ns.AreaType.SKILL and display.align == "right"
  local glowHosts, cooldownFrames = {}, {}
  for i, entry in ipairs(textures) do
    local texture = preview:CreateTexture(nil, "ARTWORK")
    texture:SetSize(icon, icon)
    if rightAligned then
      texture:SetPoint("RIGHT", preview, "RIGHT", -(i - 1) * (icon + gap), 0)
    else
      texture:SetPoint("LEFT", preview, "LEFT", (i - 1) * (icon + gap), 0)
    end
    texture:SetTexture(entry.texture)
    -- 与真实运行时/CDM 一致的图标遮罩 + 外框，统一各图标的边界和观感。
    local mask = preview:CreateMaskTexture()
    mask:SetAtlas(PREVIEW_ICON_MASK_ATLAS)
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
    local overlay = overlayFrame:CreateTexture(nil, "OVERLAY")
    overlay:SetAtlas(PREVIEW_ICON_OVERLAY_ATLAS)
    overlay:SetPoint("TOPLEFT", texture, "TOPLEFT", -PREVIEW_ICON_OVERLAY_INSET, PREVIEW_ICON_OVERLAY_INSET - 1)
    overlay:SetPoint("BOTTOMRIGHT", texture, "BOTTOMRIGHT", PREVIEW_ICON_OVERLAY_INSET, -(PREVIEW_ICON_OVERLAY_INSET - 1))
    if area.type == ns.AreaType.SKILL and entry.mode ~= ns.Mode.COOLDOWN then
      -- 就绪/空缺：与真实自绘图标相同的 ProcGlow。
      local host = CreateFrame("Frame", nil, preview)
      host:SetSize(icon, icon)
      if rightAligned then
        host:SetPoint("RIGHT", preview, "RIGHT", -(i - 1) * (icon + gap), 0)
      else
        host:SetPoint("LEFT", preview, "LEFT", (i - 1) * (icon + gap), 0)
      end
      host:SetFrameLevel((preview:GetFrameLevel() or 1) + 1)
      host._dingSkillId, host._dingMode = entry.skill.id, entry.mode
      if LCG and type(LCG.ProcGlow_Start) == "function" then
        pcall(LCG.ProcGlow_Start, host, { startAnim = false, duration = 1 })
      end
      glowHosts[#glowHosts + 1] = host
    else
      -- 冷却刷+倒计时：技能区「冷却」reverse=false，track/target reverse=true。
      local cd = BuildPreviewCooldown(preview, icon, gap, i, rightAligned, area.type ~= ns.AreaType.SKILL)
      cd._dingSkillId, cd._dingMode = entry.skill.id, entry.mode
      cooldownFrames[#cooldownFrames + 1] = cd
    end
  end
  preview._overlayFrame = overlayFrame
  preview._glowHosts = glowHosts
  preview._cooldownFrames = cooldownFrames
  if #cooldownFrames > 0 then
    preview._nextCooldownReset = GetTime() + PREVIEW_COOLDOWN_SECONDS
    preview:SetScript("OnUpdate", function(self)
      local now = GetTime()
      if now < (self._nextCooldownReset or 0) then return end
      self._nextCooldownReset = now + PREVIEW_COOLDOWN_SECONDS
      for _, cd in ipairs(self._cooldownFrames or {}) do
        cd:SetCooldown(now, PREVIEW_COOLDOWN_SECONDS)
      end
    end)
  end
  preview:SetShown(PreviewShouldShow(id))
  proxy.preview = preview
end

-- 学会状态变化会改变预览图标的灰显；所有代理重建预览（编辑模式/配置只读预览共用）。
function ns.EditMode.RefreshPreviews()
  for id, proxy in pairs(proxies) do
    BuildPreview(proxy, id)
  end
end

local function CreateOrReuseProxy(id)
  local name = "DingEdit_" .. id
  local proxy = _G[name]
  if not proxy then
    proxy = CreateFrame("Frame", name, UIParent)
  else
    pcall(function() proxy:SetParent(UIParent) end)
  end
  proxy:SetFrameStrata("MEDIUM")
  proxy:SetClampedToScreen(true)
  proxy:Show()
  BuildPreview(proxy, id)
  proxies[id] = proxy
  return proxy
end

local function HookNativeSave()
  if ns._editModeSaveHooked then return end
  ns._editModeSaveHooked = true
  local function onSave() ns.EditMode.OnNativeSave() end
  pcall(hooksecurefunc, C_EditMode, "SaveLayouts", onSave)
  if EditModeManagerFrame then
    pcall(hooksecurefunc, EditModeManagerFrame, "SaveLayouts", onSave)
    local revertButton = EditModeManagerFrame.RevertAllChangesButton
    if revertButton and not ns._editModeRevertButtonHooked then
      ns._editModeRevertButtonHooked = true
      revertButton:HookScript("OnClick", function()
        ns.EditMode.OnNativeRevert()
      end)
    end
    if not ns._editModeRevertMethodHooked and type(EditModeManagerFrame.RevertAllChanges) == "function" then
      local ok = pcall(hooksecurefunc, EditModeManagerFrame, "RevertAllChanges", function()
        ns.EditMode.OnNativeRevert()
      end)
      if ok then ns._editModeRevertMethodHooked = true end
    end
  end
end

-- 原生「撤销变更」只汇总 registeredSystemFrames（原生系统），不知道 Ding 还有未保存的 staged，
-- 会把工具栏标志熄掉。实测（2026-12-11 探针）：退出编辑模式时 editModeActive 已先置 false，
-- 编辑模式内的撤销则仍为 true —— 据此只在“仍在编辑模式”时把标志补回来。
local function HookNativeDirtyReassert()
  if ns._editModeReassertHooked then return end
  ns._editModeReassertHooked = true
  local reasserting = false
  pcall(hooksecurefunc, EditModeManagerFrame, "SetHasActiveChanges", function(_, value)
    if reasserting then return end
    local E = ns.EditMode
    if value == false and E.editing and E.dirty
       and EditModeManagerFrame.editModeActive == true then
      reasserting = true
      pcall(EditModeManagerFrame.SetHasActiveChanges, EditModeManagerFrame, true)
      reasserting = false
    end
  end)
end

local UNDO_TEXT = "撤销变更"

local function IdOfProxy(parent)
  for id, proxy in pairs(proxies) do
    if proxy == parent then return id end
  end
end

-- 「撤销变更」按钮的可用状态 = 该区域有没有未提交的变更（等价原生 HasActiveChanges）
SyncUndoButton = function()
  local E = ns.EditMode
  local lib = E.library
  local dialog = lib and lib.internal and lib.internal.dialog
  if not (dialog and dialog.Buttons) then return end
  local sel = dialog.selection
  local id = sel and IdOfProxy(sel.parent)
  if not id then return end

  local ok, err = pcall(function()
    local enabled = E.staged[id] ~= nil
    for _, child in ipairs({ dialog.Buttons:GetChildren() }) do
      -- 池化复用会清空 layoutIndex；只认当前对话框里已布局的那条我们的按钮。
      if child.layoutIndex and child.Text and child.Text:GetText() == UNDO_TEXT then
        child:SetEnabled(enabled)
        return
      end
    end
  end)
  if not ok and not E.undoRefreshFailed then
    E.undoRefreshFailed = true
    ns.RecordErrorLog("init", "editmode", "撤销按钮状态刷新失败：" .. tostring(err))
  end
end

local function StageAreaSetting(areaId, field, layoutName, value)
  local E = ns.EditMode
  if not E.editing then return end
  E.currentLayout = layoutName or E.currentLayout
  StageField(areaId, field, value)
  MarkNativeDirty()
  local proxy = proxies[areaId]
  if proxy then BuildPreview(proxy, areaId) end
  NotifyRuntime()
end

local function BuildAreaSettings(lib, areaId)
  local types = lib.SettingType
  local function setter(field)
    return function(layoutName, value)
      StageAreaSetting(areaId, field, layoutName, value)
    end
  end
  return {
    {
      kind = types.Dropdown,
      name = "对齐方式",
      desc = "内容少于预览宽度时靠左、居中或靠右。skill 右对齐会让高优先级图标靠右；track/target 只调整整条容器，内部顺序由客户端决定。",
      default = ns.defaults.areaDisplay.align,
      get = function(layoutName) return ns.GetAreaDisplay(layoutName, areaId).align end,
      set = setter("align"),
      values = {
        { text = "左对齐", value = "left" },
        { text = "居中", value = "center" },
        { text = "右对齐", value = "right" },
      },
    },
    {
      kind = types.Slider,
      name = "图标尺寸",
      desc = "单个图标的边长（UI 单位）。",
      default = ns.defaults.areaDisplay.iconSize,
      minValue = 20,
      maxValue = 80,
      valueStep = 1,
      get = function(layoutName) return ns.GetAreaDisplay(layoutName, areaId).iconSize end,
      set = setter("iconSize"),
    },
    {
      kind = types.Slider,
      name = "图标间距",
      desc = "区域内图标之间的间距（UI 单位）。",
      default = ns.defaults.areaDisplay.spacing,
      minValue = 0,
      maxValue = 20,
      valueStep = 1,
      get = function(layoutName) return ns.GetAreaDisplay(layoutName, areaId).spacing end,
      set = setter("spacing"),
    },
    {
      kind = types.Slider,
      name = "图标限制",
      desc = "区域内最多显示的图标数。skill 按关联顺序取前 N 个；track/target 只限制客户端容器的数量，显示哪些及顺序由客户端决定。编辑模式预览最多显示这个数量，不会补足占位图标。",
      default = ns.defaults.areaDisplay.maxCount,
      minValue = 1,
      maxValue = 20,
      valueStep = 1,
      get = function(layoutName) return ns.GetAreaDisplay(layoutName, areaId).maxCount end,
      set = setter("maxCount"),
    },
  }
end

-- 只隐藏 XY 坐标框：保留库 Update/Reset 的全部原逻辑（selection 记账照常），
-- 只在其后 Hide；每次刷新都会 Show，所以必须每次都压回去。
local function HideCoords(lib)
  local coords = lib.internal and lib.internal.dialog and lib.internal.dialog.Coords
  if not coords or coords._dingHidden then return end
  coords._dingHidden = true
  local update, reset = coords.Update, coords.Reset
  if type(update) ~= "function" then return end
  coords.Update = function(self, ...)
    update(self, ...)
    self:Hide()
  end
  if type(reset) == "function" then
    coords.Reset = function(self, ...)
      reset(self, ...)
      self:Hide()
    end
  end
  coords:Hide()
  if coords.Border then coords.Border:Hide() end
end

-- 坐标框被隐藏后拿不到焦点，方向键的处理器（coords.OnKeyDown）就收不到按键。
-- 这里只做“转发”：区域接收按键，原样交给库的处理器，移动规则全部由库决定。
local function ForwardKeyboard(lib, selection)
  if not selection or selection._dingKeyboard then return end
  selection._dingKeyboard = true
  selection:SetScript("OnKeyDown", function(self, key)
    local coords = lib.internal and lib.internal.dialog and lib.internal.dialog.Coords
    if not coords or coords.selection ~= self then
      pcall(self.SetPropagateKeyboardInput, self, true)
      return
    end
    local isArrow = key == "LEFT" or key == "RIGHT" or key == "UP" or key == "DOWN"
    pcall(self.SetPropagateKeyboardInput, self, not isArrow)
    pcall(coords.OnKeyDown, coords, key)
  end)
end

-- LibEditMode 没有公开 UnregisterFrame；注册数据都在它公开的表上，注销时由这里统一清理。
-- 配置窗口只在非编辑模式开放，因此注销时不会有正在编辑的选中框。
local function RegisterArea(area)
  local lib = ns.EditMode.library
  if not lib or not area then return end
  local id = area.id
  local proxy = CreateOrReuseProxy(id)
  lib:AddFrame(proxy, function(_, layoutName, point, x, y)
    ns.EditMode.SavePosition(id, layoutName, point, x, y)
  end, DefaultPos(), AreaLabel(area))
  local sel = lib.frameSelections[proxy]
  lib:AddFrameSettings(proxy, BuildAreaSettings(lib, id))
  lib:AddFrameSettingsButtons(proxy, {
    {
      text = UNDO_TEXT,
      click = function()
        ns.EditMode.UndoRegion(id)
      end,
    },
  })
  ForwardKeyboard(lib, sel)
  return proxy
end

local function UnregisterArea(id)
  local E = ns.EditMode
  local lib = E.library
  local proxy = proxies[id]
  if not proxy then return end

  if lib then
    local sel = lib.frameSelections and lib.frameSelections[proxy]
    if sel then
      sel:Hide()
      if sel.SetParent then sel:SetParent(nil) end
    end
    if lib.frameSelections then lib.frameSelections[proxy] = nil end
    if lib.frameCallbacks then lib.frameCallbacks[proxy] = nil end
    if lib.frameDefaults then lib.frameDefaults[proxy] = nil end
    if lib.frameSettings then lib.frameSettings[proxy] = nil end
    if lib.frameButtons then lib.frameButtons[proxy] = nil end
    local dialog = lib.internal and lib.internal.dialog
    if dialog and dialog.selection and dialog.selection.parent == proxy then
      dialog.selection = nil
      if dialog.Hide then dialog:Hide() end
    end
  end

  if proxy.preview then
    StopPreviewEffects(proxy.preview)
    proxy.preview:Hide()
    proxy.preview:SetParent(nil)
    proxy.preview = nil
  end
  proxy:Hide()
  local name = "DingEdit_" .. id
  if _G[name] == proxy then _G[name] = nil end
  proxy:SetParent(nil)
  proxies[id] = nil
end

function ns.EditMode.OnAreaDataChanged(action, areaId)
  local E = ns.EditMode
  if not E.ready or not E.library then return end

  if action == "skills" then
    local proxy = proxies[areaId]
    if proxy then BuildPreview(proxy, areaId) end
    return
  end

  if action == "reorder" then
    ResetPanelBlock()
    ns.EditMode.SyncPanel()
    return
  end

  if action == "replace" then
    local ids = {}
    for id in pairs(proxies) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do UnregisterArea(id) end
    for _, area in ipairs(AreaList()) do RegisterArea(area) end
    E.staged = {}
    E.dirty = false
    E.savedDuringExit = false
    E.currentLayout = ns.GetActiveLayoutName()
    ResetPanelBlock()
    SyncProxiesToLayout(E.currentLayout)
    ApplyProxyVisibility()
    ReleaseNativeDirty()
    ns.EditMode.SyncPanel()
    return
  end

  if action == "create" then
    RegisterArea(FindAreaById(areaId))
  elseif action == "rename" then
    UnregisterArea(areaId)
    RegisterArea(FindAreaById(areaId))
  elseif action == "delete" then
    UnregisterArea(areaId)
  else
    return
  end

  ResetPanelBlock()
  SyncProxiesToLayout(E.currentLayout or ns.GetActiveLayoutName())
  ns.EditMode.SyncPanel()
end

function ns.EditMode.OnSchemesChanged()
  ns.EditMode.OnAreaDataChanged("replace")
end

-- 库每次刷对话框仍会把按钮强制置亮（"reset from pool"）；在它画完之后补上正确状态。
-- 移动/改设置不经过这里，由 StageField 写入暂存后同步。
local function HookDialog(lib)
  local dialog = lib.internal and lib.internal.dialog
  if not dialog or dialog._dingUndoHooked then return end
  local original = dialog.Update
  if type(original) ~= "function" then return end -- 库内部结构变了：不包装，退化为按钮恒亮
  dialog._dingUndoHooked = true
  dialog.Update = function(self, ...)
    original(self, ...)
    SyncUndoButton()
  end
end

function ns.InitEditMode()
  if ns.EditMode.ready then return true end
  if not ns.db then return false end
  -- 登录早期 UnitClass 还不可用时先不建代理；等 PLAYER_LOGIN / 下一次刷新再建，避免预览按空技能池生成
  if ns.GetPlayerClassToken and not ns.GetPlayerClassToken() then return false end

  local lib = LibStub and LibStub("LibEditMode", true)
  if not lib then
    -- LibEditMode 没加载 = Ding 没加载：只报错、记日志，不渲染任何区域
    if not ns.EditMode.failed then
      ns.EditMode.failed = true
      ns.nativeError = "LibEditMode 未加载：Ding 未初始化"
      ns.RecordErrorLog("init", "editmode", ns.nativeError)
      ns.PrintErrorThrottled("editmode", ns.nativeError)
    end
    ns.EditMode.library = nil
    return false
  end
  ns.EditMode.library = lib

  for _, area in ipairs(AreaList()) do RegisterArea(area) end

  HookDialog(lib)
  HideCoords(lib)

  if not ns._editModeLayoutHooked then
    ns._editModeLayoutHooked = true
    lib:RegisterCallback("layout", function(layoutName)
      ns.EditMode.OnLayout(layoutName)
    end)
  end
  if not ns._editModeLifecycleHooked then
    ns._editModeLifecycleHooked = true
    lib:RegisterCallback("rename", OnLayoutRenamed)
    lib:RegisterCallback("delete", OnLayoutDeleted)
  end
  HookLayoutLifecycle()

  if not ns._editModePreviewHooked then
    ns._editModePreviewHooked = true
    lib:RegisterCallback("enter", function()
      ns.EditMode.OnEnter()
    end)
    lib:RegisterCallback("exit", function()
      ns.EditMode.OnExit()
    end)
  end

  HookNativeSave()
  HookNativeDirtyReassert()

  ns.EditMode.ApplyLayout(lib:GetActiveLayoutName())
  if lib:IsInEditMode() then
    ns.EditMode.OnEnter()
  end
  -- 「高级选项」开关不经过 enter，走 AccountSettings:LayoutSettings：切完刷新滚动范围/勾选
  local account = EditModeManagerFrame and EditModeManagerFrame.AccountSettings
  if account and type(account.LayoutSettings) == "function" then
    pcall(hooksecurefunc, account, "LayoutSettings", SchedulePanelSync)
  end
  -- 回调可能在代理创建前已经触发；下一帧补一次当前布局
  C_Timer.After(0, function()
    if ns.db and not ns.EditMode.editing then
      ns.EditMode.ApplyLayout(lib:GetActiveLayoutName())
    end
  end)

  ns.EditMode.ready = true
  if BuildPanelBlock() then
    pcall(function() EditModeManagerFrame:Layout() end)
    UpdatePanelChecks()
  end
  return true
end
