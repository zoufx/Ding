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

return S
