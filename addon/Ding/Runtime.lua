-- Ding/Runtime.lua
-- 配置驱动的运行层：输入实例、去重 Watcher、内部订阅与按需高频事件通道。
local addonName, ns = ...

local R = {}
ns.Runtime = R
R.active = false
R.suppressed = false
R.watchers = {}
R.inputUsers = {}
R.channels = {}
R.entries = {}
R.flushQueued = false

--------------------------------------------------------------------------------
-- 很薄的发布订阅：控制层用同一机制发变更，输入源用 input:<key> 通知 Watcher
--------------------------------------------------------------------------------

local Bus = { topics = {} }
ns.Bus = Bus

function Bus:Subscribe(topic, owner, fn)
  local subs = self.topics[topic]
  if not subs then subs = {}; self.topics[topic] = subs end
  subs[owner] = fn
end

function Bus:Unsubscribe(topic, owner)
  local subs = self.topics[topic]
  if not subs then return end
  subs[owner] = nil
  if next(subs) == nil then self.topics[topic] = nil end
end

function Bus:Publish(topic, ...)
  local subs = self.topics[topic]
  if not subs then return end
  for _, fn in pairs(subs) do fn(...) end
end

local function WatcherKey(skillId, mode)
  return tostring(skillId) .. ":" .. tostring(mode)
end

local function SplitInputKey(key)
  return key:match("^([^:]+):(.+)$")
end

--------------------------------------------------------------------------------
-- 从当前职业规则推导 Watcher 需要的输入；同一份规则数据也用于求值
--------------------------------------------------------------------------------

local function CollectInputs(skill, mode, data)
  local inputs = {}
  local skillId = skill.id
  inputs["learned:" .. tostring(skillId)] = true
  if ns.skillLearned[skillId] ~= true then return inputs end

  if data.combat == "combat" or data.combat == "out" then inputs["combat:player"] = true end
  if data.needTarget ~= nil then inputs["target:unit"] = true end
  if mode == ns.Mode.READY or mode == ns.Mode.COOLDOWN then
    inputs["cooldown:" .. tostring(skillId)] = true
  end
  if data.usable then inputs["usable:" .. tostring(skillId)] = true end

  local class = ns.GetClassRules()
  local def = class and class.conditions and data.special and class.conditions[data.special]
  if type(def) == "table" then
    if def.talent then inputs["talent:" .. tostring(def.talent)] = true end
    local usesCombo = def.comboMin ~= nil or def.comboMax ~= nil
    if usesCombo and def.talent and def.requireMaxRank then
      local talent = class.talents and class.talents[def.talent]
      local rank = talent and ns.GetTalentRank(talent)
      usesCombo = talent ~= nil and rank == talent.maxRank
    end
    if usesCombo then inputs["combo:player"] = true end
    if type(def.cdm) == "table" then
      for _, check in ipairs(def.cdm) do
        if check.name then inputs["cdm:" .. tostring(check.name)] = true end
      end
    end
    if type(def.auras) == "table" then
      for _, check in ipairs(def.auras) do
        if check.unit == "player" then inputs["aura:player"] = true
        elseif check.unit == "target" then inputs["aura:target"] = true end
      end
    end
    if def.poison then inputs["poison:weapon"] = true end
  end
  return inputs
end

--------------------------------------------------------------------------------
-- 高频原始事件通道；低频事件由 Core 常驻入口转到本层的 On* 方法
--------------------------------------------------------------------------------

local HOT_CHANNELS = {
  { key = "target", event = "PLAYER_TARGET_CHANGED" },
  { key = "aura_target", event = "UNIT_AURA", unit = "target" },
  { key = "aura_player", event = "UNIT_AURA", unit = "player" },
  { key = "power", event = "UNIT_POWER_FREQUENT", unit = "player" },
  { key = "cooldown_update", event = "SPELL_UPDATE_COOLDOWN", cooldown = true, updateGcd = true },
  { key = "cooldown_actionbar", event = "ACTIONBAR_UPDATE_COOLDOWN", cooldown = true },
  { key = "usable_spell", event = "SPELL_UPDATE_USABLE", usable = true },
  { key = "usable_actionbar", event = "ACTIONBAR_UPDATE_USABLE", usable = true },
}

local function ChannelForInput(key)
  local kind, value = SplitInputKey(key)
  if kind == "target" then return "target" end
  if kind == "combo" then return "power" end
  if kind == "cooldown" then return "cooldown_update", "cooldown_actionbar" end
  if kind == "usable" then return "usable_spell", "usable_actionbar" end
  if kind == "cdm" then
    local def = ns.GetCDMDefinition(value)
    if def and def.unit == "player" then return "aura_player" end
    if def and def.unit == "target" then return "aura_target" end
  end
  if kind == "aura" then
    if value == "player" then return "aura_player" end
    if value == "target" then return "aura_target", "target" end
  end
end

local function SpellIdsForSkill(skill)
  local set = {}
  for _, id in ipairs(skill and skill.spells or {}) do set[id] = true end
  return set
end

local function ClearGCDForSkill(skill)
  for id in pairs(SpellIdsForSkill(skill)) do ns.gcdCache[id] = nil end
end

local function UpdateGcdFromEvent(skill)
  local ids = SpellIdsForSkill(skill)
  if next(ids) then ns.UpdateCooldownGCD(ids) end
end

function R:EnsureChannel(def)
  local rec = self.channels[def.key]
  if rec then return rec end
  local frame = CreateFrame("Frame")
  frame:SetScript("OnEvent", function(_, event, ...)
    R:HandleHotChannel(def.key, event, ...)
  end)
  rec = { frame = frame, registered = false }
  self.channels[def.key] = rec
  return rec
end

function R:SyncHotChannels()
  local desired = {}
  for key in pairs(self.inputUsers) do
    local a, b = ChannelForInput(key)
    if a then desired[a] = true end
    if b then desired[b] = true end
  end
  for _, def in ipairs(HOT_CHANNELS) do
    local rec = self.channels[def.key]
    local want = desired[def.key] == true
    if want then
      rec = rec or self:EnsureChannel(def)
      if not rec.registered then
        if def.unit then rec.frame:RegisterUnitEvent(def.event, def.unit)
        else rec.frame:RegisterEvent(def.event) end
        rec.registered = true
      end
    elseif rec and rec.registered then
      rec.frame:UnregisterEvent(def.event)
      rec.registered = false
    end
  end
end

function R:PublishInput(key, ...)
  if not self.inputUsers[key] then return end
  Bus:Publish("input:" .. key, ...)
end

function R:PublishCDMUnit(unit)
  local class = ns.GetClassRules()
  for name, spec in pairs(class and class.cdmAuras or {}) do
    if spec.unit == unit then self:PublishInput("cdm:" .. name) end
  end
end

function R:PublishCooldownInputs(updateGcd)
  local seen = {}
  for key in pairs(self.inputUsers) do
    local kind, skillId = SplitInputKey(key)
    if kind == "cooldown" and not seen[skillId] then
      seen[skillId] = true
      local skill = ns.GetSkill(skillId)
      if updateGcd and skill then UpdateGcdFromEvent(skill) end
    end
  end
  for key in pairs(self.inputUsers) do
    if key:match("^cooldown:") then self:PublishInput(key) end
  end
end

function R:PublishUsableInputs()
  for key in pairs(self.inputUsers) do
    if key:match("^usable:") then self:PublishInput(key) end
  end
end

function R:UpdatePoisonOnTarget()
  local w = self.watchers["poison:missing"]
  if not w or not w.inputs["poison:weapon"] then return end
  if ns.CheckConditions({ needTarget = "enemy" }) then ns.UpdatePoisonState() end
end

function R:HandleHotChannel(key, event, arg1, arg2)
  if not self.active or self.suppressed then return end
  local perfStart = ns.Perf and ns.Perf.active and ns.PerfClock and ns.PerfClock() or nil
  if perfStart and ns.PerfEvent then ns.PerfEvent(event) end
  if key == "target" then
    ns.ResetCDMCache()
    self:UpdatePoisonOnTarget()
    self:PublishInput("target:unit")
    self:PublishCDMUnit("target")
    self:PublishInput("aura:target")
  elseif key == "aura_target" then
    self:PublishCDMUnit("target")
    self:PublishInput("aura:target")
  elseif key == "aura_player" then
    self:PublishCDMUnit("player")
    self:PublishInput("aura:player")
  elseif key == "power" then
    if arg1 == "player" and arg2 == "COMBO_POINTS" then self:PublishInput("combo:player") end
  elseif key == "cooldown_update" then
    self:PublishCooldownInputs(true)
  elseif key == "cooldown_actionbar" then
    self:PublishCooldownInputs(false)
  elseif key == "usable_spell" or key == "usable_actionbar" then
    self:PublishUsableInputs()
  end
  if perfStart and ns.PerfAddEvent then ns.PerfAddEvent(event, ns.PerfClock() - perfStart) end
end

function R:OnCombatChanged()
  if self.active and not self.suppressed then self:PublishInput("combat:player") end
end

function R:OnWeaponChanged(slot, isEquipment)
  if not self.active or self.suppressed then return end
  if isEquipment then
    if slot ~= nil and slot ~= INVSLOT_MAINHAND and slot ~= INVSLOT_OFFHAND then return end
  end
  local w = self.watchers["poison:missing"]
  if not w or not w.inputs["poison:weapon"] then return end
  if not ns.CheckConditions({ needTarget = "enemy" }) then return end
  if ns.UpdatePoisonState() then self:PublishInput("poison:weapon") end
end

function R:OnCDMChanged()
  if not self.active or self.suppressed then return end
  local hasCDM = false
  for key in pairs(self.inputUsers) do
    if key:match("^cdm:") then hasCDM = true; break end
  end
  if not hasCDM then return end
  ns.ResetCDMCache()
  local class = ns.GetClassRules()
  for name in pairs(class and class.cdmAuras or {}) do self:PublishInput("cdm:" .. name) end
end

function R:OnCooldownDone(skill)
  if not skill or not self.active or self.suppressed then return end
  self:PublishInput("cooldown:" .. tostring(skill.id))
end

--------------------------------------------------------------------------------
-- Watcher 与订阅
--------------------------------------------------------------------------------

function R:SubscribeWatcherInputs(w, inputs)
  local old = w.inputs or {}
  for key in pairs(old) do
    if not inputs[key] then Bus:Unsubscribe("input:" .. key, w.key) end
  end
  for key in pairs(inputs) do
    if not old[key] then
      Bus:Subscribe("input:" .. key, w.key, function()
        if self.watchers[w.key] ~= w then return end
        w.dirty = true
        self:ScheduleFlush()
      end)
    end
  end
  w.inputs = inputs
end

function R:UnsubscribeWatcher(w)
  for key in pairs(w.inputs or {}) do Bus:Unsubscribe("input:" .. key, w.key) end
end

function R:ClearWatchers()
  for key in pairs(self.inputUsers) do
    local kind, skillId = SplitInputKey(key)
    if kind == "cooldown" then ClearGCDForSkill(ns.GetSkill(skillId)) end
  end
  for key, w in pairs(self.watchers) do
    self:UnsubscribeWatcher(w)
    self.watchers[key] = nil
  end
  self.inputUsers = {}
  self:SyncHotChannels()
end

local function BuildAreaEntry(area, layoutName)
  local display = ns.GetAreaDisplay(layoutName, area.id)
  local hidden = ns.IsAreaHidden(area.id, layoutName)
  local entry = { area = area, display = display, hidden = hidden, skills = {} }
  if area.type == ns.AreaType.SKILL and not hidden then
    for i, assoc in ipairs(area.skills or {}) do
      local skill = ns.GetSkill(assoc.skill)
      local w = R.watchers[WatcherKey(assoc.skill, assoc.mode)]
      if skill and w and w.value == true then
        entry.skills[#entry.skills + 1] = { skill = skill, mode = assoc.mode, assocIndex = i }
      end
    end
    while #entry.skills > display.maxCount do table.remove(entry.skills) end
  end
  return entry
end

local function EntrySignature(entry)
  if not entry then return "" end
  local parts = {
    tostring(entry.hidden), tostring(entry.display.maxCount), tostring(entry.display.align),
    tostring(entry.display.iconSize), tostring(entry.display.spacing),
    tostring(entry.area.type),
  }
  for _, item in ipairs(entry.skills or {}) do
    parts[#parts + 1] = tostring(item.skill.id) .. ":" .. tostring(item.mode) .. ":" .. tostring(item.assocIndex)
  end
  return table.concat(parts, "|")
end

local function CurrentAreaIds()
  local ids = {}
  for _, area in ipairs(ns.GetCharacterDB().areas) do
    if type(area) == "table" and area.id then ids[area.id] = area end
  end
  return ids
end

local function ApplyRuntimeEntries(entries, dirty)
  local ok, err = pcall(ns.ApplyRuntimeDisplay, entries, dirty)
  if not ok then
    if ns.HideAllDisplay then pcall(ns.HideAllDisplay) end
    if ns.RecordErrorLog then ns.RecordErrorLog("render", "native", tostring(err)) end
    if ns.PrintErrorThrottled then ns.PrintErrorThrottled("render", "渲染出错（已记录）") end
  end
end

function R:Reconcile(opts)
  opts = opts or {}
  if not self.active then return end
  local runtimeSuppressed = self:IsSuppressed() and not opts.forceRuntime
  if runtimeSuppressed then
    self:ClearWatchers()
    self.suppressed = true
    if ns.Sound and ns.Sound.ClearAuraSounds then pcall(ns.Sound.ClearAuraSounds) end
    local layoutName = ns.GetActiveLayoutName()
    local oldMap = self.entries or {}
    local newOrder, newMap, dirty = {}, {}, {}
    for _, area in ipairs(ns.GetCharacterDB().areas) do
      if type(area) == "table" and area.id then
        local entry = BuildAreaEntry(area, layoutName)
        newOrder[#newOrder + 1] = entry
        newMap[area.id] = entry
        if opts.forceDraw or not oldMap[area.id]
            or EntrySignature(oldMap[area.id]) ~= EntrySignature(entry)
            or area.type ~= ns.AreaType.SKILL then
          dirty[area.id] = true
        end
      end
    end
    for id in pairs(oldMap) do
      if not newMap[id] and ns.RemoveAreaDisplay then pcall(ns.RemoveAreaDisplay, id) end
    end
    self.entries = newMap
    ns.lastAreas = newOrder
    if next(dirty) ~= nil then ApplyRuntimeEntries(newOrder, dirty) end
    return
  end
  self.suppressed = false

  local layoutName = ns.GetActiveLayoutName()
  local desired = {}
  local areaList = ns.GetCharacterDB().areas
  for _, area in ipairs(areaList) do
    if type(area) == "table" and area.id and area.type == ns.AreaType.SKILL
        and not ns.IsAreaHidden(area.id, layoutName) then
      for _, assoc in ipairs(area.skills or {}) do
        local skill = ns.GetSkill(assoc.skill)
        local data = skill and skill.modes and skill.modes[assoc.mode]
        if data then desired[WatcherKey(skill.id, assoc.mode)] = { skill = skill, mode = assoc.mode, data = data } end
      end
    end
  end

  for key, w in pairs(self.watchers) do
    if not desired[key] then
      self:UnsubscribeWatcher(w)
      self.watchers[key] = nil
    end
  end

  for key, info in pairs(desired) do
    local w = self.watchers[key]
    local newInputs = CollectInputs(info.skill, info.mode, info.data)
    if not w then
      w = { key = key, skill = info.skill, mode = info.mode, data = info.data, inputs = {}, value = false, dirty = true }
      self.watchers[key] = w
      self:SubscribeWatcherInputs(w, newInputs)
    else
      local changed = false
      for inputKey in pairs(w.inputs) do if not newInputs[inputKey] then changed = true end end
      for inputKey in pairs(newInputs) do if not w.inputs[inputKey] then changed = true end end
      if changed then self:SubscribeWatcherInputs(w, newInputs) end
      w.skill, w.mode, w.data = info.skill, info.mode, info.data
    end
  end

  local oldInputUsers = self.inputUsers
  self.inputUsers = {}
  for key, w in pairs(self.watchers) do
    w.areas = {}
    for inputKey in pairs(w.inputs) do
      local users = self.inputUsers[inputKey]
      if not users then users = {}; self.inputUsers[inputKey] = users end
      users[key] = true
    end
  end
  for _, area in ipairs(areaList) do
    if type(area) == "table" and area.id and area.type == ns.AreaType.SKILL
        and not ns.IsAreaHidden(area.id, layoutName) then
      for _, assoc in ipairs(area.skills or {}) do
        local w = self.watchers[WatcherKey(assoc.skill, assoc.mode)]
        if w then w.areas[area.id] = true end
      end
    end
  end
  for key in pairs(oldInputUsers) do
    local kind, skillId = SplitInputKey(key)
    if kind == "cooldown" and not self.inputUsers[key] then ClearGCDForSkill(ns.GetSkill(skillId)) end
  end
  for key in pairs(self.inputUsers) do
    local kind, skillId = SplitInputKey(key)
    if kind == "cooldown" and not oldInputUsers[key] then ClearGCDForSkill(ns.GetSkill(skillId)) end
  end
  self:SyncHotChannels()
  if ns.Sound and ns.Sound.SyncAuraSounds then pcall(ns.Sound.SyncAuraSounds) end

  local poison = self.watchers["poison:missing"]
  if opts.allowPoisonCheck ~= false and poison and poison.inputs["poison:weapon"]
      and ns.CheckConditions({ needTarget = "enemy" }) then
    ns.UpdatePoisonState()
  end

  for _, w in pairs(self.watchers) do
    local value = ns.IsSkillModeVisible(w.skill, w.mode, w.data)
    w.value = value == true
    w.dirty = false
  end

  local oldMap = self.entries or {}
  local newOrder, newMap, dirty = {}, {}, {}
  for _, area in ipairs(areaList) do
    if type(area) == "table" and area.id then
      local entry = BuildAreaEntry(area, layoutName)
      newOrder[#newOrder + 1] = entry
      newMap[area.id] = entry
      if opts.forceDraw or not oldMap[area.id]
          or EntrySignature(oldMap[area.id]) ~= EntrySignature(entry) then
        dirty[area.id] = true
      elseif area.type ~= ns.AreaType.SKILL then
        dirty[area.id] = true
      end
    end
  end
  for id in pairs(oldMap) do
    if not newMap[id] and ns.RemoveAreaDisplay then pcall(ns.RemoveAreaDisplay, id) end
  end
  self.entries = newMap
  ns.lastAreas = newOrder
  if next(dirty) ~= nil then ApplyRuntimeEntries(newOrder, dirty) end
end

function R:ScheduleFlush()
  if self.flushQueued then return end
  self.flushQueued = true
  C_Timer.After(0, function()
    R.flushQueued = false
    R:Flush()
  end)
end

function R:Flush()
  if not self.active or self.suppressed or not ns.db then return end
  local perfStart = ns.Perf and ns.Perf.active and ns.PerfClock and ns.PerfClock() or nil
  local dirtyKeys = {}
  for key, w in pairs(self.watchers) do if w.dirty then dirtyKeys[#dirtyKeys + 1] = key end end
  if #dirtyKeys == 0 then return end

  local dirtyAreas, touched, newlyTrue = {}, {}, {}
  for _, key in ipairs(dirtyKeys) do
    local w = self.watchers[key]
    if w and w.dirty then
      local old = w.value
      local new = ns.IsSkillModeVisible(w.skill, w.mode, w.data) == true
      w.value, w.dirty = new, false
      if new and not old then
        newlyTrue[#newlyTrue + 1] = w
      end
      if new ~= old or (new and w.mode == ns.Mode.COOLDOWN) then
        for entry in pairs(w.areas or {}) do touched[entry] = true end
      end
    end
  end

  if ns.Sound and #newlyTrue > 0 then
    for _, w in ipairs(newlyTrue) do
      pcall(ns.Sound.PlayFor, w.skill.id, w.mode)
    end
  end

  if next(touched) == nil then
    if perfStart then ns.PerfAddRefresh(ns.PerfClock() - perfStart); ns.PerfSample() end
    return
  end
  local layoutName = ns.GetActiveLayoutName()
  local areaById = CurrentAreaIds()
  for areaId in pairs(touched) do
    local area = areaById[areaId]
    if area then
      local old = self.entries[areaId]
      local entry = BuildAreaEntry(area, layoutName)
      local styleDirty = false
      for _, dirtyKey in ipairs(dirtyKeys) do
        local w = self.watchers[dirtyKey]
        if w and w.value and w.mode == ns.Mode.COOLDOWN and w.areas and w.areas[areaId] then styleDirty = true end
      end
      if styleDirty or not old or EntrySignature(old) ~= EntrySignature(entry) then
        self.entries[areaId] = entry
        dirtyAreas[areaId] = true
      end
    end
  end
  if next(dirtyAreas) == nil then
    if perfStart then ns.PerfAddRefresh(ns.PerfClock() - perfStart); ns.PerfSample() end
    return
  end
  local order = {}
  for _, area in ipairs(ns.GetCharacterDB().areas) do
    local entry = self.entries[area.id]
    if entry then order[#order + 1] = entry end
  end
  ns.lastAreas = order
  ApplyRuntimeEntries(order, dirtyAreas)
  if perfStart then
    ns.PerfAddRefresh(ns.PerfClock() - perfStart)
    ns.PerfSample()
  end
end

function R:IsSuppressed()
  local E = ns.EditMode
  return E ~= nil and (E.editing == true or E.configPreviewOpen == true)
end

function R:Notify(opts)
  if not self.active then return end
  -- 编辑模式内的拖动/滑块只影响静态预览，实时运行已暂停；退出时统一对账。
  if ns.EditMode and ns.EditMode.editing and self.suppressed then return end
  self:Reconcile(opts or {})
end

function R:FullRefresh()
  self.active = true
  self:Reconcile({ forceRuntime = true, forceDraw = true, allowPoisonCheck = false })
end

return R
