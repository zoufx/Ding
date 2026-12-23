-- Ding/Core.lua
-- 职责：配置、规则条件、毒药缓存、CDM 联动、合并刷新、事件、命令。
-- 不创建框体（渲染全在 Native.lua）。
local addonName, ns = ...

local NORMAL_EVENTS = {
  "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD",
  "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
  "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_USABLE",
  "SPELL_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COOLDOWN",
  "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE",
  "ACTIVE_COMBAT_CONFIG_CHANGED",
  "PLAYER_EQUIPMENT_CHANGED",
  "WEAPON_ENCHANT_CHANGED",
  "COOLDOWN_VIEWER_DATA_LOADED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",
  "COOLDOWN_VIEWER_TABLE_HOTFIXED", "EDIT_MODE_LAYOUTS_UPDATED",
  "PLAYER_LOGOUT",
}
local UNIT_EVENTS = {
  UNIT_AURA = { "target" },
  UNIT_POWER_FREQUENT = { "player" },
}

ns.db = nil
ns.poisonNeedsWarning = false
ns.skillLearned = {}

--------------------------------------------------------------------------------
-- 错误日志
--------------------------------------------------------------------------------

local lastErrorAt = {}
function ns.PrintErrorThrottled(ruleId, message)
  local now = GetTime()
  if lastErrorAt[ruleId] and now - lastErrorAt[ruleId] < 10 then return end
  lastErrorAt[ruleId] = now
  print("|cffff5555Ding 错误|r [" .. tostring(ruleId) .. "] " .. tostring(message))
end

function ns.RecordErrorLog(kind, ruleId, message)
  local db = ns.db
  if not db then return end
  db.errorLog = db.errorLog or {}
  local key = tostring(kind) .. "|" .. tostring(ruleId) .. "|" .. tostring(message)
  local now = GetTime()
  for _, e in ipairs(db.errorLog) do
    if e.key == key then e.n, e.t = e.n + 1, now; return end
  end
  if #db.errorLog >= 100 then table.remove(db.errorLog, 1) end
  db.errorLog[#db.errorLog + 1] = { key = key, kind = kind, rule = ruleId, msg = message, n = 1, t = now }
end

--------------------------------------------------------------------------------
-- 配置
--------------------------------------------------------------------------------

local function ApplyDefaultConfig(db)
  if type(db.errorLog) ~= "table" then db.errorLog = {} end
  if type(db.perf) ~= "table" then db.perf = {} end
end

function ns.GetCharacterDB()
  if type(DingCharacterDB) ~= "table" then DingCharacterDB = {} end
  local db = DingCharacterDB
  if type(db.areas) ~= "table" then db.areas = {} end
  if type(db.areaLayout) ~= "table" then db.areaLayout = {} end
  db.nextAreaId = tonumber(db.nextAreaId) or 1
  if db.nextAreaId < 1 then db.nextAreaId = 1 end
  if type(db.otherSchemes) ~= "table" then db.otherSchemes = {} end
  if type(db.activeScheme) ~= "string" or db.activeScheme == "" then db.activeScheme = "默认" end
  return db
end

-- 当前方案在角色 DB 顶层；其他方案存 otherSchemes，每项只有 areas/areaLayout/nextAreaId。
function ns.GetSchemeDataList()
  local char = ns.GetCharacterDB()
  local list = { char }
  for name, scheme in pairs(char.otherSchemes) do
    if name ~= char.activeScheme and type(scheme) == "table" then
      if type(scheme.areas) ~= "table" then scheme.areas = {} end
      if type(scheme.areaLayout) ~= "table" then scheme.areaLayout = {} end
      scheme.nextAreaId = math.max(1, math.floor(tonumber(scheme.nextAreaId) or 1))
      list[#list + 1] = scheme
    end
  end
  return list
end

--------------------------------------------------------------------------------
-- 性能日志（只记 refresh / event；不再有 tick）
--------------------------------------------------------------------------------

local PERF_BUCKET_SECONDS = 60
local PERF_MAX_BUCKETS = 720
local PERF_MAX_SESSIONS = 20
local PERF_MAX_SPIKES = 30
local PERF_SPIKE_MS = 2
local PerfClock = debugprofilestop or function() return GetTime() * 1000 end

local P = {
  active = false, startedAt = 0, startedClock = 0, bucketStart = 0, lastSample = 0,
  refreshN = 0, refreshMs = 0, refreshMax = 0,
  eventN = 0, eventMs = 0, eventMax = 0,
  eventCounts = {}, zone = "", combat = false,
  session = { refreshN = 0, refreshMs = 0, refreshMax = 0, eventN = 0, eventMs = 0, eventMax = 0 },
}
ns.Perf = P
ns.PerfClock = PerfClock

local function PerfRound(v) return math.floor(v * 1000 + 0.5) / 1000 end

local function PerfEnsureDB()
  if not ns.db then return nil end
  local p = ns.db.perf
  if type(p) ~= "table" then p = {}; ns.db.perf = p end
  if type(p.enabled) ~= "boolean" then p.enabled = false end
  if type(p.buckets) ~= "table" then p.buckets = {} end
  if type(p.sessions) ~= "table" then p.sessions = {} end
  if type(p.spikes) ~= "table" then p.spikes = {} end
  return p
end

local function PerfResetCounters(now)
  P.bucketStart, P.lastSample = now, now
  P.refreshN, P.refreshMs, P.refreshMax = 0, 0, 0
  P.eventN, P.eventMs, P.eventMax = 0, 0, 0
  for k in pairs(P.eventCounts) do P.eventCounts[k] = nil end
  P.zone, P.combat = "", false
end

local function PerfContext()
  local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
  return { zone = zone, combat = UnitAffectingCombat("player") and true or false }
end

local function PerfAddSpike(kind, ms)
  if not P.active or ms < PERF_SPIKE_MS then return end
  local p = PerfEnsureDB()
  if not p then return end
  local ctx = PerfContext()
  p.spikes[#p.spikes + 1] = { t = time(), kind = kind, ms = PerfRound(ms), zone = ctx.zone, combat = ctx.combat }
  table.sort(p.spikes, function(a, b) return a.ms > b.ms end)
  while #p.spikes > PERF_MAX_SPIKES do table.remove(p.spikes) end
end

function ns.PerfAddRefresh(ms)
  if not P.active then return end
  P.refreshN, P.refreshMs = P.refreshN + 1, P.refreshMs + ms
  if ms > P.refreshMax then P.refreshMax = ms end
  local s = P.session
  s.refreshN, s.refreshMs = s.refreshN + 1, s.refreshMs + ms
  if ms > s.refreshMax then s.refreshMax = ms end
  PerfAddSpike("refresh", ms)
end

function ns.PerfEvent(event)
  if P.active and event then P.eventCounts[event] = (P.eventCounts[event] or 0) + 1 end
end

function ns.PerfAddEvent(event, ms)
  if not P.active then return end
  P.eventN, P.eventMs = P.eventN + 1, P.eventMs + ms
  if ms > P.eventMax then P.eventMax = ms end
  local s = P.session
  s.eventN, s.eventMs = s.eventN + 1, s.eventMs + ms
  if ms > s.eventMax then s.eventMax = ms end
  PerfAddSpike("event:" .. tostring(event), ms)
end

function ns.PerfSample()
  if not P.active then return end
  local now = PerfClock()
  if now - P.lastSample < 1000 then return end
  P.lastSample = now
  local ctx = PerfContext()
  P.zone, P.combat = ctx.zone, ctx.combat
  if now - P.bucketStart >= PERF_BUCKET_SECONDS * 1000 then ns.PerfFlushBucket() end
end

function ns.PerfFlushBucket()
  local p = PerfEnsureDB()
  if not p then return end
  local now = PerfClock()
  local elapsed = math.max(0, (now - P.bucketStart) / 1000)
  local list = {}
  for name, count in pairs(P.eventCounts) do list[#list + 1] = { name = name, count = count } end
  table.sort(list, function(a, b) return a.count > b.count end)
  local events = {}
  for i = 1, math.min(6, #list) do events[#events + 1] = list[i].name .. ":" .. list[i].count end
  p.buckets[#p.buckets + 1] = {
    t = time(), dur = PerfRound(elapsed),
    refreshN = P.refreshN, refreshMs = PerfRound(P.refreshMs), refreshMax = PerfRound(P.refreshMax),
    eventN = P.eventN, eventMs = PerfRound(P.eventMs), eventMax = PerfRound(P.eventMax),
    events = events, zone = P.zone, combat = P.combat,
  }
  while #p.buckets > PERF_MAX_BUCKETS do table.remove(p.buckets, 1) end
  PerfResetCounters(now)
end

function ns.PerfFlush()
  if P.active then ns.PerfFlushBucket() end
end

function ns.PerfStart(silent)
  if P.active then return end
  local p = PerfEnsureDB()
  if not p then return end
  P.active = true
  P.startedAt = time()
  P.startedClock = PerfClock()
  P.session = { refreshN = 0, refreshMs = 0, refreshMax = 0, eventN = 0, eventMs = 0, eventMax = 0 }
  PerfResetCounters(P.startedClock)
  p.enabled = true
  if not silent then
    print("|cff33ff99Ding|r 性能日志已开启（/ding perf off 关闭，/ding perf dump 查看）。")
  end
end

function ns.PerfAutoStart()
  local p = PerfEnsureDB()
  if p and p.enabled and not P.active then ns.PerfStart(true) end
end

function ns.PerfStop(silent)
  if not P.active then return end
  ns.PerfFlushBucket()
  local p = PerfEnsureDB()
  local s = P.session
  local summary = {
    start = P.startedAt, dur = PerfRound((PerfClock() - P.startedClock) / 1000),
    refreshN = s.refreshN, refreshMs = PerfRound(s.refreshMs), refreshMax = PerfRound(s.refreshMax),
    eventN = s.eventN, eventMs = PerfRound(s.eventMs), eventMax = PerfRound(s.eventMax),
  }
  if p then
    p.enabled = false
    p.sessions[#p.sessions + 1] = summary
    while #p.sessions > PERF_MAX_SESSIONS do table.remove(p.sessions, 1) end
  end
  P.active = false
  if not silent then
    local avg = summary.refreshN > 0 and summary.refreshMs / summary.refreshN or 0
    print(string.format("|cff33ff99Ding|r 性能日志已关闭：refresh %d 次，平均 %.2fms，最大 %.2fms。",
      summary.refreshN, avg, summary.refreshMax))
  end
end

function ns.PerfToggle()
  if P.active then ns.PerfStop() else ns.PerfStart() end
end

function ns.PerfStatus()
  local p = PerfEnsureDB()
  if not p then return end
  if P.active then
    local elapsed = (PerfClock() - P.bucketStart) / 1000
    local avg = P.refreshN > 0 and P.refreshMs / P.refreshN or 0
    print(string.format("|cff33ff99Ding|r 性能日志：开启｜本段 %.0fs｜refresh %d 次 平均%.2fms 最大%.2f｜事件 %d｜桶 %d｜尖峰 %d",
      elapsed, P.refreshN, avg, P.refreshMax, P.eventN, #p.buckets, #p.spikes))
  else
    print(string.format("|cff33ff99Ding|r 性能日志：关闭｜历史桶 %d｜会话 %d｜尖峰 %d（/ding perf on 开启）",
      #p.buckets, #p.sessions, #p.spikes))
  end
end

function ns.PerfDump()
  local p = PerfEnsureDB()
  if not p then return end
  if #p.buckets == 0 then print("|cff33ff99Ding|r 还没有性能桶。"); return end
  print("|cff33ff99Ding|r 最近 " .. math.min(10, #p.buckets) .. " 个 1 分钟桶：")
  for i = math.max(1, #p.buckets - 9), #p.buckets do
    local b = p.buckets[i]
    print(string.format("%s｜%.0fs｜ref %d/%.2f max%.2f｜ev %d/%.2f｜events %s｜%s%s",
      date("%H:%M", b.t), b.dur, b.refreshN, b.refreshMs, b.refreshMax,
      b.eventN, b.eventMs, tostring(b.events and table.concat(b.events, ",") or ""),
      tostring(b.zone or ""), b.combat and " 战斗" or ""))
  end
  if #p.spikes > 0 then
    print("|cff33ff99Ding|r 尖峰（前 5）：")
    for i = 1, math.min(5, #p.spikes) do
      local s = p.spikes[i]
      print(string.format("  %s｜%.2fms｜%s｜%s%s", date("%H:%M", s.t), s.ms, tostring(s.kind),
        tostring(s.zone or ""), s.combat and " 战斗" or ""))
    end
  end
end

function ns.PerfReset()
  local p = PerfEnsureDB()
  if not p then return end
  p.buckets, p.sessions, p.spikes = {}, {}, {}
  print("|cff33ff99Ding|r 性能历史已清空。")
end

function ns.FormatPerfReport()
  local avg = P.refreshN > 0 and (P.refreshMs / P.refreshN) or 0
  return string.format("refresh 平均 %.3f ms｜最大 %.3f ms｜样本 %d｜事件 %d",
    avg, P.refreshMax, P.refreshN, P.eventN)
end

--------------------------------------------------------------------------------
-- 技能池与通用条件
--------------------------------------------------------------------------------

local classPoolCache

local function PlayerClassToken()
  if type(UnitClass) == "function" then
    local ok, _, token = pcall(UnitClass, "player")
    if ok and type(token) == "string" and token ~= "" then return token end
  end
end
ns.GetPlayerClassToken = PlayerClassToken

function ns.GetClassRules(token)
  token = token or PlayerClassToken()
  if not token then return nil end
  return ns.classRules and ns.classRules[token]
end

function ns.GetSkillPool()
  if classPoolCache then return classPoolCache end
  local class = ns.GetClassRules()
  local pool = class and class.skills
  if type(pool) ~= "table" then return {} end
  local all = {}
  for id, skill in pairs(pool) do
    skill.id = id
    for _, spellId in ipairs(skill.spells or {}) do all[spellId] = true end
  end
  ns.allSpellIds = all
  classPoolCache = pool
  return pool
end

function ns.GetSkill(skillId)
  return ns.GetSkillPool()[skillId]
end

function ns.GetSkillTexture(skill)
  if type(skill) ~= "table" then return nil end
  if skill.texture then return skill.texture end
  local function SpellTexture(id)
    if type(C_Spell) == "table" and type(C_Spell.GetSpellTexture) == "function" then
      local ok, iconID, originalIconID, conditionalIconID = pcall(C_Spell.GetSpellTexture, id)
      if ok then return originalIconID or iconID or conditionalIconID end
    end
  end
  for _, spellId in ipairs(skill.spells or {}) do
    local tex = SpellTexture(spellId)
    if tex then return tex end
  end
  local modes = skill.modes or {}
  for _, modeDef in ipairs(ns.ModeDefs) do
    local data = modes[modeDef.value]
    if type(data) == "table" then
      for _, auraId in ipairs(data.auraIDs or {}) do
        local tex = SpellTexture(auraId)
        if tex then return tex end
      end
    end
  end
end

local gcdCache = {}
ns.gcdCache = gcdCache

function ns.UpdateCooldownGCD()
  if not ns.allSpellIds then ns.GetSkillPool() end
  for spellId in pairs(ns.allSpellIds or {}) do
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellId)
    local flag
    if ok and info and not issecretvalue(info.isOnGCD) and type(info.isOnGCD) == "boolean" then
      flag = info.isOnGCD
    end
    gcdCache[spellId] = flag
  end
end

local function GetCooldownIsZero(spellId)
  local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, spellId, true)
  if not ok or not duration then return nil end
  local okZero, zero = pcall(duration.IsZero, duration)
  if not okZero or issecretvalue(zero) then return nil end
  return zero == true
end

local function FirstKnownSpell(skill)
  local spells = skill and skill.spells or {}
  if type(IsSpellKnown) == "function" then
    for _, spellId in ipairs(spells) do
      local ok, known = pcall(IsSpellKnown, spellId)
      if ok and known then return spellId end
    end
  end
  return spells[1]
end
ns.FirstKnownSpell = FirstKnownSpell

local function IsSecret(v)
  if type(issecretvalue) ~= "function" then return false end
  local ok, secret = pcall(issecretvalue, v)
  return ok and secret == true
end

local function IsSpellUsableNow(spellId)
  if not spellId then return false end
  local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, spellId)
  if not ok or issecretvalue(usable) or usable ~= true then return false end
  if noPower ~= nil then
    if issecretvalue(noPower) then return false end
    if noPower == true then return false end
  end
  return true
end

local function HasEnoughComboPoints()
  local ok, points = pcall(UnitPower, "player", Enum.PowerType.ComboPoints)
  if not ok or IsSecret(points) or type(points) ~= "number" then return false end
  return points > 3
end

local function HasAtLeastOneComboPoint()
  local ok, points = pcall(UnitPower, "player", Enum.PowerType.ComboPoints)
  if not ok or IsSecret(points) or type(points) ~= "number" then return false end
  return points >= 1
end

local function GetActiveTraitConfigID(treeID)
  if type(C_ClassTalents) == "table"
     and type(C_ClassTalents.GetActiveConfigID) == "function" then
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if ok and not IsSecret(configID) and type(configID) == "number" and configID ~= 0 then
      return configID
    end
  end
  if type(C_Traits) == "table"
     and type(C_Traits.GetConfigIDByTreeID) == "function"
     and type(treeID) == "number" then
    local ok, configID = pcall(C_Traits.GetConfigIDByTreeID, treeID)
    if ok and not IsSecret(configID) and type(configID) == "number" and configID ~= 0 then
      return configID
    end
  end
  return nil
end

local function GetTalentRank(talent)
  if type(talent) ~= "table" then return nil end
  local configID = GetActiveTraitConfigID(talent.treeID)
  if not configID or type(C_Traits) ~= "table"
     or type(C_Traits.GetNodeInfo) ~= "function" then return nil end
  local okNode, info = pcall(C_Traits.GetNodeInfo, configID, talent.nodeID)
  if not okNode or type(info) ~= "table" then return nil end
  local okRank, rank = pcall(function() return info.ranksPurchased end)
  if not okRank or IsSecret(rank) or type(rank) ~= "number" then return nil end
  return rank
end

local function HasAtMostThreeComboPoints()
  local ok, points = pcall(UnitPower, "player", Enum.PowerType.ComboPoints)
  if not ok or IsSecret(points) or type(points) ~= "number" then return false end
  return points <= 3
end

function ns.IsSkillLearned(skill)
  if type(IsSpellKnown) ~= "function" then return true end
  local check = skill.learnedSpell
  if check then
    local ok, known = pcall(IsSpellKnown, check)
    return (not ok) or known == true
  end
  for _, spellId in ipairs(skill.spells or {}) do
    local ok, known = pcall(IsSpellKnown, spellId)
    if ok and known then return true end
  end
  return false
end

function ns.RefreshLearned()
  local changed = false
  for id, skill in pairs(ns.GetSkillPool()) do
    local learned = ns.IsSkillLearned(skill)
    if ns.skillLearned[id] ~= learned then
      ns.skillLearned[id] = learned
      changed = true
    end
  end
  return changed
end

local function IsSkillLearnedCached(skill)
  local value = ns.skillLearned[skill.id]
  if value == nil then
    value = ns.IsSkillLearned(skill)
    ns.skillLearned[skill.id] = value
  end
  return value == true
end

local function CheckConditions(data)
  local combat = data.combat
  if combat == "combat" or combat == "out" then
    local ok, inCombat = pcall(UnitAffectingCombat, "player")
    if not ok then return false end
    if combat == "combat" and not inCombat then return false end
    if combat == "out" and inCombat then return false end
  end
  local needTarget = data.needTarget
  if needTarget ~= nil then
    if needTarget ~= "enemy" and needTarget ~= "friendly" and needTarget ~= "all" then return false end
    local okE, exists = pcall(UnitExists, "target")
    if not okE or not exists then return false end
    local okD, dead = pcall(UnitIsDeadOrGhost, "target")
    if not okD or dead then return false end
    if needTarget == "enemy" then
      local okA, canAttack = pcall(UnitCanAttack, "player", "target")
      if not okA or not canAttack then return false end
    elseif needTarget == "friendly" then
      local okF, isFriend = pcall(UnitIsFriend, "player", "target")
      if not okF or not isFriend then return false end
    end
  end
  return true
end

function ns.IsSkillReadyBase(skill)
  local ready = false
  for _, spellId in ipairs(skill.spells or {}) do
    local known = true
    if type(IsSpellKnown) == "function" then
      local okKnown, k = pcall(IsSpellKnown, spellId)
      known = (not okKnown) or k == true
    end
    if known then
      local ok, info = pcall(C_Spell.GetSpellCooldown, spellId)
      if ok and info and not issecretvalue(info.isActive) then
        if info.isActive == false then
          ready = true
          break
        end
        local zero = GetCooldownIsZero(spellId)
        if zero ~= nil then
          if zero then ready = true; break end
        elseif gcdCache[spellId] == true then
          ready = true
          break
        end
      end
    end
  end
  return ready
end

--------------------------------------------------------------------------------
-- 毒药：检查与显示分离
--------------------------------------------------------------------------------

-- 武器附魔 ID（不是法术 ID）；由 tools/ids.py poison 从客户端 DB2 关系链生成，完整名单见
-- docs/ref/技术事实-J-ID获取.md。其中 623/624/626/627 也曾由实机涂毒样例核对。
local POISON_ENCHANT_IDS = {
  [7] = true, [8] = true, [22] = true, [23] = true, [35] = true,
  [323] = true, [324] = true, [325] = true, [603] = true,
  [623] = true, [624] = true, [625] = true, [626] = true, [627] = true,
  [643] = true, [703] = true, [704] = true, [705] = true, [706] = true,
  [2630] = true, [7254] = true, [7255] = true, [7256] = true,
  [7542] = true, [7651] = true,
}
local POISON_LOW_TIME_MS = 5 * 60 * 1000
local POISON_LOW_CHARGES = 20

local function HasWeapon(invSlot)
  if type(GetInventoryItemID) ~= "function" then return true end
  local ok, itemID = pcall(GetInventoryItemID, "player", invSlot)
  if not ok or IsSecret(itemID) then return true end
  return itemID ~= nil and itemID ~= 0
end

local function PoisonHandNeedsWarning(weaponSlot, invSlot, requireWeapon)
  if requireWeapon and not HasWeapon(invSlot) then return false end
  local ok, list = pcall(C_Item.GetWeaponEnchantInfo, weaponSlot)
  if not ok or type(list) ~= "table" then return false end
  for _, entry in ipairs(list) do
    if type(entry) == "table" and not IsSecret(entry) then
      local has, etype, eid = entry.hasEnchant, entry.enchantType, entry.enchantID
      if IsSecret(has) or IsSecret(etype) or IsSecret(eid) then return false end
      if has and Enum and Enum.ItemEnchantType
         and etype == Enum.ItemEnchantType.Imbue and POISON_ENCHANT_IDS[eid] then
        local timeLeft, charges = entry.timeLeft, entry.charges
        if IsSecret(timeLeft) or IsSecret(charges) then return false end
        local lowTime = type(timeLeft) == "number" and timeLeft < POISON_LOW_TIME_MS
        local lowCharges = type(charges) == "number" and charges < POISON_LOW_CHARGES
        return lowTime or lowCharges
      end
    end
  end
  return true
end

function ns.UpdatePoisonState()
  local main = PoisonHandNeedsWarning(Enum.WeaponSlot.MainHand, INVSLOT_MAINHAND, true)
  local off = PoisonHandNeedsWarning(Enum.WeaponSlot.OffHand, INVSLOT_OFFHAND, true)
  local value = (main or off) and true or false
  local changed = value ~= ns.poisonNeedsWarning
  ns.poisonNeedsWarning = value
  return changed
end

--------------------------------------------------------------------------------
-- CDM 光环联动
--------------------------------------------------------------------------------

local GARROTE_IDS = { 703, 8631, 8632, 8633, 11289, 11290 }
local RUPTURE_IDS = { 1943, 8639, 8640, 11273, 11274, 11275 }
local SLICE_AND_DICE_IDS = { 5171, 6774 }
local CDM_VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer", "BuffBarCooldownViewer" }
local CDM_RETRY_SECONDS = 0.5

local function SpellIdSet(ids)
  local set = {}
  for _, id in ipairs(ids) do set[id] = true end
  return set
end

local function NewCDMAura(cooldownID, ids, unit)
  return {
    cooldownID = cooldownID,
    ids = SpellIdSet(ids),
    unit = unit,
    cache = { state = "unknown", frame = nil, retryAt = 0 },
  }
end

local GARROTE = NewCDMAura(200242, GARROTE_IDS, "target")
local RUPTURE = NewCDMAura(200247, RUPTURE_IDS, "target")
local SLICE_AND_DICE = NewCDMAura(200249, SLICE_AND_DICE_IDS, "player")
local CDM_AURAS = { GARROTE, RUPTURE, SLICE_AND_DICE }

local function ResetCDMCache()
  for _, def in ipairs(CDM_AURAS) do
    local c = def.cache
    c.state, c.frame, c.retryAt = "unknown", nil, 0
  end
end
ns.ResetCDMCache = ResetCDMCache

local function FrameMatchesDebuff(frame, def)
  local okId, cid = pcall(function() return frame.cooldownID end)
  if okId and cid == def.cooldownID then return true end
  local okInfo, info = pcall(function() return frame.cooldownInfo end)
  if not okInfo or not info then return false end
  if def.ids[info.spellID] then return true end
  if type(info.linkedSpellIDs) == "table" then
    for _, id in ipairs(info.linkedSpellIDs) do
      if def.ids[id] then return true end
    end
  end
  return false
end

local function FindDebuffFrame(def)
  for _, name in ipairs(CDM_VIEWERS) do
    local viewer = _G[name]
    if viewer and viewer.itemFramePool then
      local ok, iter = pcall(function() return viewer.itemFramePool:EnumerateActive() end)
      if ok and iter then
        for frame in iter do
          if FrameMatchesDebuff(frame, def) then return frame end
        end
      end
    end
    if viewer then
      -- 有的 CDM 布局里条目不在 active 池时，仍作为 viewer 子框体存在
      local okChildren, children = pcall(function() return viewer:GetChildren() end)
      if okChildren and children then
        for _, child in ipairs(children) do
          if FrameMatchesDebuff(child, def) then return child end
        end
      end
    end
  end
end

local function ReadCDMActive(frame, expectedUnit)
  local okUnit, unit = pcall(function() return frame.auraDataUnit end)
  if not okUnit or IsSecret(unit) then return nil end
  return unit == expectedUnit
end

local function IsCDMAuraPresent(def)
  local c = def.cache
  if c.state == "unavailable" then
    if GetTime() < (c.retryAt or 0) then return nil end
    c.state, c.frame = "unknown", nil
  end
  if c.state == "valid" and c.frame then
    local active = ReadCDMActive(c.frame, def.unit)
    if active ~= nil then return active end
    c.state, c.frame = "unknown", nil
  end
  local frame = FindDebuffFrame(def)
  if not frame then
    c.state, c.frame, c.retryAt = "unavailable", nil, GetTime() + CDM_RETRY_SECONDS
    return nil
  end
  local active = ReadCDMActive(frame, def.unit)
  if active == nil then
    c.state, c.frame, c.retryAt = "unavailable", nil, GetTime() + CDM_RETRY_SECONDS
    return nil
  end
  c.state, c.frame = "valid", frame
  return active
end

local function CDMAuraAbsent(def)
  return IsCDMAuraPresent(def) == false
end

function ns.GetCDMState()
  return GARROTE.cache.state
end

--------------------------------------------------------------------------------
-- 技能特殊逻辑与可见性
--------------------------------------------------------------------------------

ns.skillSpecials = {
  strike_ready = function()
    local class = ns.GetClassRules()
    local talent = class and class.talents and class.talents.boot_knife
    if not talent then return true end
    local rank = GetTalentRank(talent)
    if rank ~= talent.maxRank then return true end
    return HasAtMostThreeComboPoints()
  end,
  premeditation_ready = function()
    return HasAtMostThreeComboPoints()
  end,
  garrote_absent = function()
    return CDMAuraAbsent(GARROTE)
  end,
  garrote_missing = function()
    return HasAtMostThreeComboPoints() and CDMAuraAbsent(GARROTE)
  end,
  rupture_ready = function()
    return HasEnoughComboPoints() and CDMAuraAbsent(RUPTURE)
  end,
  slice_and_dice_missing = function()
    return HasAtLeastOneComboPoint() and CDMAuraAbsent(SLICE_AND_DICE)
  end,
  death_mark_ready = function()
    return HasEnoughComboPoints()
      and IsCDMAuraPresent(GARROTE) == true and IsCDMAuraPresent(RUPTURE) == true
  end,
  poison_missing = function()
    return ns.poisonNeedsWarning == true
  end,
}

function ns.IsSkillModeVisible(skill, mode, modeData)
  modeData = modeData or (skill.modes and skill.modes[mode]) or {}
  if type(modeData) ~= "table" then modeData = {} end
  if not IsSkillLearnedCached(skill) then return false end
  if not CheckConditions(modeData) then return false end

  if mode == ns.Mode.READY then
    if not ns.IsSkillReadyBase(skill) then return false end
  elseif mode == ns.Mode.COOLDOWN then
    if ns.IsSkillReadyBase(skill) then return false end
  elseif mode == ns.Mode.MISSING then
    -- 通用 missing 只过条件，具体判定交给 special
  else
    return false
  end

  if modeData.usable and not IsSpellUsableNow(FirstKnownSpell(skill)) then
    return false
  end

  if modeData.special then
    local fn = ns.skillSpecials[modeData.special]
    if type(fn) ~= "function" then return false end
    local ok, pass = pcall(fn, { skill = skill, mode = mode, data = modeData })
    if not ok or pass == false then return false end
  end
  return true
end

--------------------------------------------------------------------------------
-- 合并刷新
--------------------------------------------------------------------------------

local function RefreshDisplayQueued()
  if ns.refreshQueued then return end
  ns.refreshQueued = true
  C_Timer.After(0, function()
    ns.refreshQueued = false
    if ns.db then ns.RefreshDisplay() end
  end)
end
ns.RequestRefresh = RefreshDisplayQueued

function ns.GetActiveLayoutName()
  local lib = ns.EditMode and ns.EditMode.library
  if lib and type(lib.GetActiveLayoutName) == "function" then
    local ok, name = pcall(lib.GetActiveLayoutName, lib)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  return "default"
end

function ns.GetAreaLayout(layoutName, areaId, create)
  local char = ns.GetCharacterDB()
  local byLayout = char.areaLayout[layoutName]
  if not byLayout then
    if not create then return nil end
    byLayout = {}
    char.areaLayout[layoutName] = byLayout
  end
  local rec = byLayout[areaId]
  if not rec and create then
    rec = {}
    byLayout[areaId] = rec
  end
  return rec
end

-- 每布局数据跟随原生布局生命周期；只操作当前角色的 areaLayout。
function ns.CopyTable(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k, v in pairs(value) do copy[ns.CopyTable(k)] = ns.CopyTable(v) end
  return copy
end

local function IsLayoutName(value)
  return type(value) == "string" and value ~= ""
end

ns.LayoutData = {}

-- 先清目标；来源没有记录时，目标回落到默认值。空来源也可用来清目标。
local function SchemeLayouts()
  local list = {}
  for _, scheme in ipairs(ns.GetSchemeDataList()) do
    list[#list + 1] = scheme.areaLayout
  end
  return list
end

function ns.LayoutData.Copy(sourceName, targetName)
  if not IsLayoutName(targetName) then return false end
  if IsLayoutName(sourceName) and sourceName == targetName then return true end
  for _, layouts in ipairs(SchemeLayouts()) do
    layouts[targetName] = nil
    if IsLayoutName(sourceName) then
      local source = layouts[sourceName]
      if type(source) == "table" then layouts[targetName] = ns.CopyTable(source) end
    end
  end
  return true
end

-- 目标名先清掉陈旧记录，再把旧名的整份数据移过去；来源缺失时目标为空。
function ns.LayoutData.Rename(oldName, newName)
  if not IsLayoutName(oldName) or not IsLayoutName(newName) then return false end
  if oldName == newName then return true end
  for _, layouts in ipairs(SchemeLayouts()) do
    local data = layouts[oldName]
    layouts[oldName] = nil
    layouts[newName] = data
  end
  return true
end

function ns.LayoutData.Delete(layoutName)
  if not IsLayoutName(layoutName) then return false end
  for _, layouts in ipairs(SchemeLayouts()) do
    layouts[layoutName] = nil
  end
  return true
end

function ns.GetAreaDisplay(layoutName, areaId)
  local defaults = ns.defaults.areaDisplay
  layoutName = layoutName or ns.GetActiveLayoutName()
  local rec = ns.GetAreaLayout(layoutName, areaId)
  local display = {
    maxCount = (rec and rec.maxCount) or defaults.maxCount,
    align = (rec and rec.align) or defaults.align,
    iconSize = (rec and rec.iconSize) or defaults.iconSize,
    spacing = (rec and rec.spacing) or defaults.spacing,
  }
  local E = ns.EditMode
  if E and E.editing and E.staged
     and layoutName == (E.currentLayout or ns.GetActiveLayoutName()) then
    local fields = E.staged[areaId]
    if fields then
      if fields.maxCount ~= nil then display.maxCount = fields.maxCount end
      if fields.align ~= nil then display.align = fields.align end
      if fields.iconSize ~= nil then display.iconSize = fields.iconSize end
      if fields.spacing ~= nil then display.spacing = fields.spacing end
    end
  end
  return display
end

function ns.IsAreaHidden(id, layoutName)
  local rec = ns.GetAreaLayout(layoutName or ns.GetActiveLayoutName(), id)
  return rec ~= nil and rec.hidden == true
end

-- 显隐开关是“即时存档”型：直接写 areaLayout 的 hidden，不参与 staged / 保存 / 撤销
function ns.SetAreaHidden(id, hidden)
  if not ns.db then return end
  local rec = ns.GetAreaLayout(ns.GetActiveLayoutName(), id, true)
  if not rec then return end
  if hidden then rec.hidden = true else rec.hidden = nil end
  if ns.EditMode and ns.EditMode.SyncPanel then ns.EditMode.SyncPanel() end
  ns.RequestRefresh()
end

function ns.RefreshDisplay()
  if not ns.db then return end
  local perfStart = P.active and PerfClock() or nil
  local layoutName = ns.GetActiveLayoutName()
  local areas = {}

  for _, area in ipairs(ns.GetCharacterDB().areas) do
    if type(area) == "table" and area.id then
      local display = ns.GetAreaDisplay(layoutName, area.id)
      local hidden = ns.IsAreaHidden(area.id, layoutName)
      local entry = { area = area, display = display, hidden = hidden, skills = {} }
      if area.type == ns.AreaType.SKILL and not hidden then
        local visible = {}
        for i, assoc in ipairs(area.skills or {}) do
          local skill = ns.GetSkill(assoc.skill)
          local data = skill and skill.modes and skill.modes[assoc.mode]
          if data and ns.IsSkillModeVisible(skill, assoc.mode, data) then
            visible[#visible + 1] = { skill = skill, mode = assoc.mode, assocIndex = i }
          end
        end
        while #visible > display.maxCount do table.remove(visible) end
        entry.skills = visible
      end
      areas[#areas + 1] = entry
    end
  end

  local ok, err = pcall(ns.DrawDisplay, areas)
  ns.lastAreas = areas
  if not ok then
    pcall(ns.HideAllDisplay)
    ns.RecordErrorLog("render", "native", tostring(err))
    ns.PrintErrorThrottled("render", "渲染出错（已记录）")
  end
  if perfStart then
    ns.PerfAddRefresh(PerfClock() - perfStart)
    ns.PerfSample()
  end
end

--------------------------------------------------------------------------------
-- 事件
--------------------------------------------------------------------------------

local cdmHooked = false
local function InstallCDMHooks()
  if cdmHooked then return end
  local ok1 = pcall(hooksecurefunc, C_CooldownViewer, "SetLayoutData", function()
    ResetCDMCache()
    ns.RequestRefresh()
  end)
  local ok2 = pcall(hooksecurefunc, C_EditMode, "SaveLayouts", function()
    ResetCDMCache()
    ns.RequestRefresh()
  end)
  if ok1 or ok2 then cdmHooked = true end
end

local talentOrderRefreshQueued = false

local function QueueTalentGroupOrderRefresh()
  if talentOrderRefreshQueued then return end
  talentOrderRefreshQueued = true
  C_Timer.After(0, function()
    talentOrderRefreshQueued = false
    if ns.Config and ns.Config.RefreshTalentGroupOrder then
      ns.Config.RefreshTalentGroupOrder()
    end
  end)
end

local function SyncRuntimeState()
  ns.GetCharacterDB()
  ns.RefreshLearned()
  ResetCDMCache()
  if ns.InitEditMode then ns.InitEditMode() end
  if ns.InitConfigSettings then ns.InitConfigSettings() end
  ns.PerfAutoStart()
end

local function OnAddonEvent(_, event, arg1, arg2)
  local perfStart = P.active and PerfClock() or nil
  if perfStart then ns.PerfEvent(event) end

  if event == "ADDON_LOADED" and arg1 == addonName then
    DingDB = DingDB or {}
    ApplyDefaultConfig(DingDB)
    ns.db = DingDB
    ns.GetCharacterDB()
    ns.InitNativeFrames()
    SyncRuntimeState()
    if ns.Config and ns.Config.RefreshTalentGroupOrder then ns.Config.RefreshTalentGroupOrder() end
    InstallCDMHooks()
    ns.RefreshDisplay()

  elseif event == "PLAYER_LOGIN" then
    SyncRuntimeState()
    if ns.Config and ns.Config.RefreshTalentGroupOrder then ns.Config.RefreshTalentGroupOrder() end
    ns.RequestRefresh()

  elseif event == "PLAYER_ENTERING_WORLD" then
    SyncRuntimeState()
    ns.RequestRefresh()

  elseif event == "SPELLS_CHANGED"
    or event == "TRAIT_CONFIG_UPDATED"
    or event == "PLAYER_TALENT_UPDATE"
    or event == "ACTIVE_COMBAT_CONFIG_CHANGED" then
    if event == "TRAIT_CONFIG_UPDATED"
      or event == "ACTIVE_COMBAT_CONFIG_CHANGED" then
      QueueTalentGroupOrderRefresh()
    end
    if ns.RefreshLearned() then
      if ns.EditMode and ns.EditMode.RefreshPreviews then ns.EditMode.RefreshPreviews() end
      if ns.Config and ns.Config.OnLearnedChanged then ns.Config.OnLearnedChanged() end
    end
    ns.RequestRefresh()

  elseif event == "PLAYER_TARGET_CHANGED" then
    ResetCDMCache()
    -- 目标切换本身仍要整轮刷新；毒药只在目标满足条件时立即重算。
    if CheckConditions({ needTarget = "enemy" }) then
      ns.UpdatePoisonState()
    end
    ns.RequestRefresh()

  elseif event == "UNIT_AURA" then
    ns.RequestRefresh()

  elseif event == "UNIT_POWER_FREQUENT" then
    if arg2 == "COMBO_POINTS" then ns.RequestRefresh() end

  elseif event == "WEAPON_ENCHANT_CHANGED" then
    -- 主/副手涂毒等临时附魔变化；事件到达时 GetWeaponEnchantInfo 已是新值。
    if CheckConditions({ needTarget = "enemy" }) then
      if ns.UpdatePoisonState() then
        ns.RequestRefresh()
      end
    end

  elseif event == "PLAYER_EQUIPMENT_CHANGED" then
    local slot = arg1
    if slot == nil or slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND then
      if CheckConditions({ needTarget = "enemy" }) then
        if ns.UpdatePoisonState() then
          ns.RequestRefresh()
        end
      end
    end

  elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
    ns.RequestRefresh()

  elseif event == "SPELL_UPDATE_COOLDOWN" then
    ns.UpdateCooldownGCD()
    ns.RequestRefresh()

  elseif event == "SPELL_UPDATE_USABLE"
    or event == "ACTIONBAR_UPDATE_USABLE"
    or event == "ACTIONBAR_UPDATE_COOLDOWN" then
    ns.RequestRefresh()

  elseif event == "COOLDOWN_VIEWER_DATA_LOADED"
    or event == "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED"
    or event == "COOLDOWN_VIEWER_TABLE_HOTFIXED"
    or event == "EDIT_MODE_LAYOUTS_UPDATED" then
    ResetCDMCache()
    ns.RequestRefresh()
    if ns.EditMode and ns.EditMode.SyncPanel then ns.EditMode.SyncPanel() end

  elseif event == "PLAYER_LOGOUT" then
    ns.PerfFlush()
  end

  if perfStart then ns.PerfAddEvent(event, PerfClock() - perfStart) end
end

function ns.RegisterAddonEvents()
  local f = ns.frame
  for _, e in ipairs(NORMAL_EVENTS) do f:RegisterEvent(e) end
  for e, units in pairs(UNIT_EVENTS) do
    for _, u in ipairs(units) do f:RegisterUnitEvent(e, u) end
  end
end

--------------------------------------------------------------------------------
-- 生命周期
--------------------------------------------------------------------------------

-- 文件加载阶段只搭事件帧并注册事件；等模块文件都加载完、ADDON_LOADED 到了再初始化状态。
function ns.InitializeAddon()
  ns.refreshQueued = false
  if not ns.frame then ns.frame = CreateFrame("Frame") end
  ns.frame:SetScript("OnEvent", OnAddonEvent)
  ns.RegisterAddonEvents()
end

ns.InitializeAddon()

--------------------------------------------------------------------------------
-- 命令
--------------------------------------------------------------------------------

SLASH_DING1 = "/ding"
SlashCmdList["DING"] = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")

  if msg == "" then
    if ns.Config then ns.Config.Open() else print("|cff33ff99Ding|r 配置窗口未加载。") end

  elseif msg == "test" then
    print("|cff33ff99Ding|r 战斗=" .. tostring(UnitAffectingCombat("player")) ..
      "，目标=" .. (UnitExists("target") and UnitName("target") or "无") ..
      "，区域=" .. tostring(ns.areaCount) ..
      "，毒药=" .. tostring(ns.poisonNeedsWarning) ..
      "，CDM绞喉=" .. tostring(ns.GetCDMState()))

  elseif msg == "perf" then
    ns.PerfToggle()

  elseif msg:match("^perf%s") then
    local sub = msg:match("^perf%s+(%S+)")
    if sub == "on" then ns.PerfStart()
    elseif sub == "off" then ns.PerfStop()
    elseif sub == "status" then ns.PerfStatus()
    elseif sub == "dump" then ns.PerfDump()
    elseif sub == "reset" then ns.PerfReset()
    else print("|cff33ff99Ding|r /ding perf [on|off|status|dump|reset]") end

  elseif msg == "log" then
    local log = ns.db and ns.db.errorLog or {}
    if #log == 0 then
      print("|cff33ff99Ding|r 错误日志为空。")
    else
      print("|cff33ff99Ding|r 错误日志（" .. #log .. " 条）：")
      for _, e in ipairs(log) do
        print(string.format("  [%s] %s ×%d：%s", tostring(e.kind), tostring(e.rule), e.n, tostring(e.msg)))
      end
    end

  elseif msg == "log clear" then
    if ns.db then ns.db.errorLog = {} end
    print("|cff33ff99Ding|r 错误日志已清空。")

  elseif msg == "debug" then
    ns.PrintDebugInfo()
    print("|cff33ff99Ding|r " .. ns.FormatPerfReport())

  else
    print("|cff33ff99Ding|r /ding 打开配置窗口 | /ding test | perf | log | debug")
  end
end
