-- Ding/Areas.lua
-- 角色区域实例与区域-技能关联的唯一写入入口。
-- 技能池只读并来自职业预置；区域与关联均为角色级数据。
local addonName, ns = ...

ns.Areas = ns.Areas or {}
local A = ns.Areas
local N = ns.Names
A.MAX_AREAS = 8

local function FindIndex(id)
  for i, area in ipairs(ns.GetCharacterDB().areas) do
    if type(area) == "table" and area.id == id then return i, area end
  end
end

function A.Find(id)
  local _, area = FindIndex(id)
  return area
end

function A.List()
  return ns.GetCharacterDB().areas
end

function A.IsEditing()
  local E = ns.EditMode
  if E and E.editing then return true end
  local lib = E and E.library
  if lib and type(lib.IsInEditMode) == "function" then
    local ok, active = pcall(lib.IsInEditMode, lib)
    if ok and active then return true end
  end
  return false
end

function A.ModeSupportedForType(areaType, skill, mode)
  local typeInfo = ns.areaTypes[areaType]
  if not typeInfo or type(skill) ~= "table" or type(skill.modes) ~= "table" then return false end
  local data = skill.modes[mode]
  if data == nil or data == false then return false end

  local allowed = false
  for _, candidate in ipairs(typeInfo.allowedModes or {}) do
    if candidate == mode then allowed = true; break end
  end
  if not allowed then return false end

  -- track/target 只靠客户端光环候选显示；没有 auraIDs 的 mode 加进去也不会显示。
  if areaType ~= ns.AreaType.SKILL then
    return type(data) == "table" and type(data.auraIDs) == "table" and #data.auraIDs > 0
  end
  return true
end

function A.CanMonitor(areaType, skillOrId, mode)
  local skill = skillOrId
  if type(skillOrId) ~= "table" then skill = ns.GetSkill(skillOrId) end
  return A.ModeSupportedForType(areaType, skill, mode)
end

function A.Skills()
  local list = {}
  for id, skill in pairs(ns.GetSkillPool()) do
    if type(skill) == "table" then list[#list + 1] = skill end
  end
  table.sort(list, function(a, b)
    local an, bn = tostring(a.name or a.id), tostring(b.name or b.id)
    if an == bn then return tostring(a.id) < tostring(b.id) end
    return an < bn
  end)
  return list
end

function A.EligibleOptions(areaType)
  local options = {}
  for _, skill in ipairs(A.Skills()) do
    local modes = skill.modes or {}
    for _, modeDef in ipairs(ns.ModeDefs) do
      local mode = modeDef.value
      if A.ModeSupportedForType(areaType, skill, mode) then
        options[#options + 1] = { skill = skill, mode = mode }
      end
    end
  end
  return options
end

function A.SkillSupport(skill)
  local support = {}
  if type(skill) ~= "table" then return support end
  for _, areaTypeDef in ipairs(ns.AreaTypeDefs) do
    local areaType = areaTypeDef.value
    local modes = {}
    for _, modeDef in ipairs(ns.ModeDefs) do
      local mode = modeDef.value
      if A.ModeSupportedForType(areaType, skill, mode) then modes[#modes + 1] = mode end
    end
    if #modes > 0 then support[#support + 1] = { areaType = areaType, modes = modes } end
  end
  return support
end

local function Notify(action, areaId)
  if action == "delete" and ns.RemoveAreaDisplay then pcall(ns.RemoveAreaDisplay, areaId) end
  local E = ns.EditMode
  if E and E.OnAreaDataChanged then
    local ok, err = pcall(E.OnAreaDataChanged, action, areaId)
    if not ok then
      ns.RecordErrorLog("render", "area-change", tostring(err))
      ns.PrintErrorThrottled("area-change", "区域更新失败（已记录）")
    end
  end
  if ns.Runtime and ns.Runtime.Notify then ns.Runtime:Notify() end
end

function A.Create(name, areaType)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  if #A.List() >= A.MAX_AREAS then return nil, "最多 8 个区域。" end
  local validName, nameErr = N.ValidateAreaName(name)
  if not validName then return nil, nameErr end
  name = validName
  if not ns.areaTypes[areaType] then return nil, "区域类型无效。" end
  for _, existing in ipairs(A.List()) do
    if existing.name == name then return nil, "已经有同名区域。" end
  end

  local char = ns.GetCharacterDB()
  local n = math.floor(tonumber(char.nextAreaId) or 1)
  if n < 1 then n = 1 end
  local id
  repeat
    id = "area_" .. tostring(n)
    n = n + 1
  until not A.Find(id)
  char.nextAreaId = n

  local area = { id = id, type = areaType, name = name, skills = {} }
  local areas = A.List()
  areas[#areas + 1] = area
  Notify("create", id)
  return area
end

function A.Rename(id, name)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  local area = A.Find(id)
  if not area then return nil, "找不到这个区域。" end
  local validName, nameErr = N.ValidateAreaName(name)
  if not validName then return nil, nameErr end
  name = validName
  for _, existing in ipairs(A.List()) do
    if existing ~= area and existing.name == name then return nil, "已经有同名区域。" end
  end
  if area.name == name then return true end
  area.name = name
  Notify("rename", id)
  return true
end

function A.Delete(id)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  local index, area = FindIndex(id)
  if not area then return nil, "找不到这个区域。" end
  table.remove(A.List(), index)
  local char = ns.GetCharacterDB()
  for _, layout in pairs(char.areaLayout) do
    if type(layout) == "table" then layout[id] = nil end
  end
  Notify("delete", id)
  return true
end

function A.AddSkill(areaId, skillId, mode, index)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  local area = A.Find(areaId)
  if not area then return nil, "找不到这个区域。" end
  local skill = ns.GetSkill(skillId)
  if not A.ModeSupportedForType(area.type, skill, mode) then
    return nil, "当前区域不能监控这个技能方式。"
  end
  area.skills = area.skills or {}
  local assoc = { skill = skillId, mode = mode }
  if index ~= nil then
    index = math.floor(tonumber(index) or (#area.skills + 1))
    if index < 1 then index = 1 end
    if index > #area.skills + 1 then index = #area.skills + 1 end
    table.insert(area.skills, index, assoc)
  else
    index = #area.skills + 1
    area.skills[index] = assoc
  end
  Notify("skills", areaId)
  return index
end

function A.RemoveSkill(areaId, index)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  local area = A.Find(areaId)
  if not area then return nil, "找不到这个区域。" end
  local list = area.skills or {}
  if type(index) ~= "number" or index ~= math.floor(index) or not list[index] then
    return nil, "找不到这条技能关联。"
  end
  table.remove(list, index)
  Notify("skills", areaId)
  return true
end

-- 把关联移动到最终列表的第 targetIndex 位（和拖放后的落点一致）。
function A.MoveSkillTo(areaId, index, targetIndex)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  local area = A.Find(areaId)
  if not area then return nil, "找不到这个区域。" end
  if area.type ~= ns.AreaType.SKILL then return nil, "这个区域不按列表顺序决定显示优先级。" end
  local list = area.skills or {}
  if type(index) ~= "number" or index ~= math.floor(index) or not list[index] then
    return nil, "找不到这条技能关联。"
  end
  targetIndex = math.floor(tonumber(targetIndex) or index)
  if targetIndex < 1 then targetIndex = 1 end
  if targetIndex > #list then targetIndex = #list end
  if targetIndex == index then return true end
  local assoc = table.remove(list, index)
  table.insert(list, targetIndex, assoc)
  Notify("skills", areaId)
  return true
end

-- 把区域移动到最终列表的第 targetIndex 位（和拖动标签后的落点一致）。
function A.MoveAreaTo(areaId, targetIndex)
  if A.IsEditing() then return nil, "请先退出编辑模式。" end
  local list = A.List()
  local index, area = FindIndex(areaId)
  if not area then return nil, "找不到这个区域。" end
  targetIndex = math.floor(tonumber(targetIndex) or index)
  if targetIndex < 1 then targetIndex = 1 end
  if targetIndex > #list then targetIndex = #list end
  if targetIndex == index then return true end
  table.remove(list, index)
  table.insert(list, targetIndex, area)
  Notify("reorder", areaId)
  return true
end

return A
