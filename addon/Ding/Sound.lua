-- Ding/Sound.lua
-- 音效资源白名单、当前方案音效读写与播放。
local addonName, ns = ...

local S = {}
ns.Sound = S

S.BADGE_TEXTURE = "Interface\\AddOns\\Ding\\Media\\SoundBadge.tga"
local AUDIO_DIR = "Interface\\AddOns\\Ding\\Media\\Audio\\"

local options = {
  { id = "01_ding", file = "01_ding.ogg", label = "01_ding" },
  { id = "02_sword_ring", file = "02_sword_ring.ogg", label = "02_sword_ring" },
  { id = "03_bell_ring", file = "03_bell_ring.ogg", label = "03_bell_ring" },
  { id = "04_xylophone", file = "04_xylophone.ogg", label = "04_xylophone" },
  { id = "05_sale_chime", file = "05_sale_chime.ogg", label = "05_sale_chime" },
  { id = "06_kalimba_pluck", file = "06_kalimba_pluck.ogg", label = "06_kalimba_pluck" },
}
local byId = {}
for _, option in ipairs(options) do
  option.path = AUDIO_DIR .. option.file
  byId[option.id] = option
end

function S.Key(skillId, mode)
  if skillId == nil or mode == nil then return nil end
  return tostring(skillId) .. ":" .. tostring(mode)
end

function S.IsValid(soundId)
  return type(soundId) == "string" and byId[soundId] ~= nil
end

function S.GetOptions()
  return options
end

-- strict：导入数据必须整单合法；非严格模式用于清理旧存档里的无效项。
function S.NormalizeMap(raw, strict)
  if raw == nil then return {} end
  if type(raw) ~= "table" then
    if strict then return nil, "音效配置数据格式错误。" end
    return {}
  end
  local out = {}
  for key, soundId in pairs(raw) do
    local skillId, mode
    if type(key) == "string" then
      skillId, mode = key:match("^([^:]+):(.+)$")
    end
    if skillId and mode and byId[soundId] then
      out[key] = soundId
    elseif strict then
      return nil, "音效配置数据无效。"
    end
  end
  return out
end

local function CurrentMap(create)
  local char = ns.GetCharacterDB()
  local map = char.sounds
  if type(map) ~= "table" then
    if not create then return nil end
    map = {}
    char.sounds = map
  end
  return map
end

function S.Get(skillId, mode)
  local key = S.Key(skillId, mode)
  if not key then return nil end
  local map = CurrentMap(false)
  local soundId = map and map[key]
  if byId[soundId] then return soundId end
end

function S.Set(skillId, mode, soundId)
  local key = S.Key(skillId, mode)
  if not key then return false end
  if soundId == nil or soundId == "" then
    local map = CurrentMap(false)
    if map then map[key] = nil end
    return true
  end
  if not byId[soundId] then return false end
  CurrentMap(true)[key] = soundId
  return true
end

function S.Clear(skillId, mode)
  return S.Set(skillId, mode, nil)
end

function S.Play(soundId)
  local option = byId[soundId]
  if not option or type(PlaySoundFile) ~= "function" then return false end
  local ok, willPlay = pcall(PlaySoundFile, option.path, "Master")
  return ok and willPlay ~= false
end

function S.PlayFor(skillId, mode)
  local soundId = S.Get(skillId, mode)
  if not soundId then return false end
  return S.Play(soundId)
end

-- 追踪/目标区域的音效由客户端光环事件触发，注册句柄只在本次界面会话有效。
local AURA_SOUND_UNITS = {
  [ns.AreaType.TRACK] = "player",
  [ns.AreaType.TARGET] = "target",
}
local auraSoundIDs = {}

local function AuraSoundAPIReady()
  return type(C_UnitAuras) == "table"
    and type(C_UnitAuras.AddAuraSound) == "function"
    and type(C_UnitAuras.RemoveAuraSound) == "function"
end

local function BuildDesiredAuraSounds()
  local desired = {}
  local layoutName = ns.GetActiveLayoutName()
  for _, area in ipairs(ns.GetCharacterDB().areas) do
    local unitToken = type(area) == "table" and AURA_SOUND_UNITS[area.type] or nil
    if unitToken and not ns.IsAreaHidden(area.id, layoutName) then
      for _, assoc in ipairs(area.skills or {}) do
        local skill = ns.GetSkill(assoc.skill)
        if skill and ns.Areas and ns.Areas.CanMonitor(area.type, skill, assoc.mode) then
          local soundId = S.Get(assoc.skill, assoc.mode)
          local option = soundId and byId[soundId]
          local data = skill.modes[assoc.mode]
          if option and data then
            for _, auraID in ipairs(data.auraIDs or {}) do
              desired[unitToken .. "|" .. tostring(auraID) .. "|" .. soundId] = {
                unitToken = unitToken,
                spellID = auraID,
                soundFileName = option.path,
              }
            end
          end
        end
      end
    end
  end
  return desired
end

function S.ClearAuraSounds()
  if AuraSoundAPIReady() then
    for _, id in pairs(auraSoundIDs) do
      pcall(C_UnitAuras.RemoveAuraSound, id)
    end
  end
  auraSoundIDs = {}
end

function S.SyncAuraSounds()
  if not AuraSoundAPIReady() then return end
  local desired = BuildDesiredAuraSounds()
  for key, id in pairs(auraSoundIDs) do
    if not desired[key] then
      pcall(C_UnitAuras.RemoveAuraSound, id)
      auraSoundIDs[key] = nil
    end
  end
  for key, info in pairs(desired) do
    if auraSoundIDs[key] == nil then
      local ok, id = pcall(C_UnitAuras.AddAuraSound, Enum.UnitAuraSoundTrigger.Added, {
        unitToken = info.unitToken,
        spellID = info.spellID,
        soundFileName = info.soundFileName,
        outputChannel = "Master",
        throttleSeconds = 1,
      })
      if ok and type(id) == "number" then auraSoundIDs[key] = id end
    end
  end
end

return S
