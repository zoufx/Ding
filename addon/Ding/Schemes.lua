-- Ding/Schemes.lua
-- 角色级配置方案：当前方案的 areas/areaLayout/nextAreaId 在 DingCharacterDB 顶层；
-- otherSchemes 存其他方案；activeScheme 是当前方案名。
local addonName, ns = ...

ns.Schemes = ns.Schemes or {}
local S = ns.Schemes
local N = ns.Names
local MAX_SCHEMES = 10
local LIMIT_MESSAGE = "最多 " .. MAX_SCHEMES .. " 个方案。"

local function NormalizeScheme(data)
  if type(data) ~= "table" then data = {} end
  if type(data.areas) ~= "table" then data.areas = {} end
  if type(data.areaLayout) ~= "table" then data.areaLayout = {} end
  data.sounds = ns.Sound.NormalizeMap(data.sounds)
  data.nextAreaId = math.max(1, math.floor(tonumber(data.nextAreaId) or 1))
  return data
end

local function Count(char)
  local count = 1
  for name, data in pairs(char.otherSchemes) do
    if name ~= char.activeScheme and type(data) == "table" then count = count + 1 end
  end
  return count
end

function S.Count()
  return Count(ns.GetCharacterDB())
end

function S.GetActiveName()
  return ns.GetCharacterDB().activeScheme
end

function S.GetNames()
  local char = ns.GetCharacterDB()
  local names, seen = {}, {}
  names[1] = char.activeScheme
  seen[char.activeScheme] = true
  for name, data in pairs(char.otherSchemes) do
    if type(name) == "string" and name ~= "" and type(data) == "table" and not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

function S.Exists(name)
  local char = ns.GetCharacterDB()
  return name == char.activeScheme or type(char.otherSchemes[name]) == "table"
end

-- ignoreName 用于重命名：允许改成自己现在的名字。
function S.ValidateName(name, ignoreName)
  local valid, err = N.ValidateSchemeName(name)
  if not valid then return nil, err end
  name = valid
  if S.Exists(name) and name ~= ignoreName then return nil, "已经有同名方案。" end
  return name
end

function S.GetData(name)
  local char = ns.GetCharacterDB()
  if name == char.activeScheme then return NormalizeScheme(char) end
  local data = char.otherSchemes[name]
  if type(data) == "table" then return NormalizeScheme(data) end
end

local function NotifySwitch()
  local E = ns.EditMode
  if E and E.OnSchemesChanged then pcall(E.OnSchemesChanged) end
  if ns.Runtime and ns.Runtime.Notify then ns.Runtime:Notify() end
end

function S.Switch(name)
  local char = ns.GetCharacterDB()
  if type(name) ~= "string" or name == "" then return nil, "方案名称无效。" end
  if name == char.activeScheme then return true end
  local target = char.otherSchemes[name]
  if type(target) ~= "table" then return nil, "找不到这个方案。" end

  target = NormalizeScheme(target)
  local oldName = char.activeScheme
  char.otherSchemes[oldName] = {
    areas = char.areas,
    areaLayout = char.areaLayout,
    sounds = ns.Sound.NormalizeMap(char.sounds),
    nextAreaId = char.nextAreaId,
  }
  char.otherSchemes[name] = nil
  char.activeScheme = name
  char.areas = target.areas
  char.areaLayout = target.areaLayout
  char.sounds = target.sounds
  char.nextAreaId = target.nextAreaId
  NotifySwitch()
  return true
end

function S.Create(name)
  local char = ns.GetCharacterDB()
  local valid, err = S.ValidateName(name)
  if not valid then return nil, err end
  if Count(char) >= MAX_SCHEMES then return nil, LIMIT_MESSAGE end
  char.otherSchemes[valid] = { areas = {}, areaLayout = {}, sounds = {}, nextAreaId = 1 }
  return S.Switch(valid)
end

function S.Copy(sourceName, newName)
  local char = ns.GetCharacterDB()
  local valid, err = S.ValidateName(newName)
  if not valid then return nil, err end
  if Count(char) >= MAX_SCHEMES then return nil, LIMIT_MESSAGE end
  local source = S.GetData(sourceName)
  if not source then return nil, "找不到要复制的方案。" end
  char.otherSchemes[valid] = {
    areas = ns.CopyTable(source.areas),
    areaLayout = ns.CopyTable(source.areaLayout),
    sounds = ns.CopyTable(source.sounds or {}),
    nextAreaId = source.nextAreaId,
  }
  return S.Switch(valid)
end

function S.Rename(oldName, newName)
  local char = ns.GetCharacterDB()
  local valid, err = S.ValidateName(newName, oldName)
  if not valid then return nil, err end
  if not S.Exists(oldName) then return nil, "找不到这个方案。" end
  if valid == oldName then return true end
  if oldName == char.activeScheme then
    char.activeScheme = valid
  else
    char.otherSchemes[valid] = char.otherSchemes[oldName]
    char.otherSchemes[oldName] = nil
  end
  return true
end

function S.Delete(name)
  local char = ns.GetCharacterDB()
  if not S.Exists(name) then return nil, "找不到这个方案。" end
  if Count(char) <= 1 then return nil, "至少保留一个方案。" end
  if name == char.activeScheme then
    local nextName
    for _, candidate in ipairs(S.GetNames()) do
      if candidate ~= name then nextName = candidate; break end
    end
    local ok, err = S.Switch(nextName)
    if not ok then return nil, err end
    char.otherSchemes[name] = nil
  else
    char.otherSchemes[name] = nil
  end
  return true
end

-- 导入用：只新增非当前方案，不主动切换（照原生 CDM 的导入/复制行为）。
function S.AddImported(name, areas, areaLayout, nextAreaId, sounds)
  local char = ns.GetCharacterDB()
  local valid, err = S.ValidateName(name)
  if not valid then return nil, err end
  if Count(char) >= MAX_SCHEMES then return nil, LIMIT_MESSAGE end
  char.otherSchemes[valid] = NormalizeScheme({
    areas = ns.CopyTable(areas or {}),
    areaLayout = ns.CopyTable(areaLayout or {}),
    sounds = ns.CopyTable(sounds or {}),
    nextAreaId = nextAreaId,
  })
  return true
end

S.MAX_SCHEMES = MAX_SCHEMES
S.LIMIT_MESSAGE = LIMIT_MESSAGE
return S
