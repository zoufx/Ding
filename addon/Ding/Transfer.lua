-- Ding/Transfer.lua
-- 方案导入导出：UTF-8 JSON -> Base64，外加版本/长度/校验码。
-- 只用纯 Lua 的编码解码，不执行导入文本。
local addonName, ns = ...

local T = {}
ns.Transfer = T
local N = ns.Names

local MAX_TEXT_LENGTH = 512 * 1024
local MAX_JSON_LENGTH = 384 * 1024
T.MAX_TEXT_LENGTH = MAX_TEXT_LENGTH

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_VALUE = {}
for i = 1, #B64 do B64_VALUE[B64:byte(i)] = i - 1 end

local function Adler32(s)
  local a, b = 1, 0
  for i = 1, #s do
    a = (a + s:byte(i)) % 65521
    b = (b + a) % 65521
  end
  return b * 65536 + a
end

local function Base64Encode(data)
  local out = {}
  for i = 1, #data, 3 do
    local a, b, c = data:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    out[#out + 1] = B64:sub(math.floor(n / 262144) % 64 + 1, math.floor(n / 262144) % 64 + 1)
      .. B64:sub(math.floor(n / 4096) % 64 + 1, math.floor(n / 4096) % 64 + 1)
    if b then
      out[#out + 1] = B64:sub(math.floor(n / 64) % 64 + 1, math.floor(n / 64) % 64 + 1)
      out[#out + 1] = c and B64:sub(n % 64 + 1, n % 64 + 1) or "="
    else
      out[#out + 1] = "=="
    end
  end
  return table.concat(out)
end

local function Base64Decode(text)
  if #text % 4 ~= 0 then error("长度不对") end
  local out = {}
  for i = 1, #text, 4 do
    local c1, c2, c3, c4 = text:sub(i, i), text:sub(i + 1, i + 1), text:sub(i + 2, i + 2), text:sub(i + 3, i + 3)
    local v1, v2 = B64_VALUE[c1:byte()], B64_VALUE[c2:byte()]
    if not v1 or not v2 then error("字符无效") end
    local pad3, pad4 = c3 == "=", c4 == "="
    if pad3 and not pad4 then error("填充无效") end
    local v3 = pad3 and 0 or B64_VALUE[c3:byte()]
    local v4 = pad4 and 0 or B64_VALUE[c4:byte()]
    if (not pad3 and not v3) or (not pad4 and not v4) then error("字符无效") end
    if i + 3 < #text and (pad3 or pad4) then error("填充无效") end
    local n = v1 * 262144 + v2 * 4096 + v3 * 64 + v4
    local a = math.floor(n / 65536) % 256
    local b = math.floor(n / 256) % 256
    local c = n % 256
    out[#out + 1] = string.char(a)
    if not pad3 then out[#out + 1] = string.char(b) end
    if not pad4 then out[#out + 1] = string.char(c) end
  end
  return table.concat(out)
end

local JSON_ESCAPES = {
  [8] = "\\b", [9] = "\\t", [10] = "\\n", [12] = "\\f", [13] = "\\r",
  [34] = '\\"', [92] = "\\\\",
}

local function EncodeString(s)
  local out = { '"' }
  local start = 1
  for i = 1, #s do
    local b = s:byte(i)
    local rep
    if b < 32 then
      rep = JSON_ESCAPES[b] or string.format("\\u%04x", b)
    elseif b == 34 or b == 92 then
      rep = JSON_ESCAPES[b]
    end
    if rep then
      if i > start then out[#out + 1] = s:sub(start, i - 1) end
      out[#out + 1] = rep
      start = i + 1
    end
  end
  if start <= #s then out[#out + 1] = s:sub(start) end
  out[#out + 1] = '"'
  return table.concat(out)
end

local function EncodeNumber(n)
  if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
    error("数字无效")
  end
  return string.format("%.17g", n)
end

local function EncodeValue(value, depth, seen)
  depth = depth + 1
  if depth > 64 then error("数据嵌套过深") end
  local tv = type(value)
  if tv == "string" then return EncodeString(value) end
  if tv == "number" then return EncodeNumber(value) end
  if tv == "boolean" then return value and "true" or "false" end
  if tv ~= "table" then error("不支持的数据类型：" .. tv) end
  if seen[value] then error("数据循环引用") end
  seen[value] = true
  local count, maxKey = 0, 0
  for k in pairs(value) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
      count = -1
      break
    end
    count = count + 1
    if k > maxKey then maxKey = k end
  end
  local out = {}
  if count == maxKey and count > 0 then
    for i = 1, count do out[#out + 1] = EncodeValue(value[i], depth, seen) end
    seen[value] = nil
    return "[" .. table.concat(out, ",") .. "]"
  end
  if count >= 0 and count == 0 then
    seen[value] = nil
    return "{}"
  end
  if count > 0 then error("数组下标不连续") end
  local keys = {}
  for k in pairs(value) do
    if type(k) ~= "string" then error("对象键必须是字符串") end
    keys[#keys + 1] = k
  end
  table.sort(keys)
  for _, k in ipairs(keys) do
    out[#out + 1] = EncodeString(k) .. ":" .. EncodeValue(value[k], depth, seen)
  end
  seen[value] = nil
  return "{" .. table.concat(out, ",") .. "}"
end

local function CodepointToUtf8(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
  end
  if cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64,
    0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local function DecodeJson(text)
  local pos, len = 1, #text
  local function fail(message) error(message, 0) end
  local function skip()
    while pos <= len do
      local b = text:byte(pos)
      if b == 32 or b == 9 or b == 10 or b == 13 then pos = pos + 1 else break end
    end
  end
  local parseValue
  local function parseString()
    pos = pos + 1
    local parts = {}
    while pos <= len do
      local b = text:byte(pos)
      if b == 34 then
        pos = pos + 1
        return table.concat(parts)
      elseif b == 92 then
        pos = pos + 1
        local esc = text:sub(pos, pos)
        if esc == '"' or esc == "\\" or esc == "/" then
          parts[#parts + 1] = esc
          pos = pos + 1
        elseif esc == "b" then parts[#parts + 1] = "\b"; pos = pos + 1
        elseif esc == "f" then parts[#parts + 1] = "\f"; pos = pos + 1
        elseif esc == "n" then parts[#parts + 1] = "\n"; pos = pos + 1
        elseif esc == "r" then parts[#parts + 1] = "\r"; pos = pos + 1
        elseif esc == "t" then parts[#parts + 1] = "\t"; pos = pos + 1
        elseif esc == "u" then
          local hex = text:sub(pos + 1, pos + 4)
          if #hex ~= 4 or not hex:match("^%x%x%x%x$") then fail("转义字符无效") end
          local cp = tonumber(hex, 16)
          if cp >= 0xD800 and cp <= 0xDFFF then fail("转义字符无效") end
          parts[#parts + 1] = CodepointToUtf8(cp)
          pos = pos + 5
        else
          fail("转义字符无效")
        end
      elseif b < 32 then
        fail("字符串中有控制字符")
      else
        local start = pos
        while pos <= len do
          local c = text:byte(pos)
          if c == 34 or c == 92 or c < 32 then break end
          pos = pos + 1
        end
        parts[#parts + 1] = text:sub(start, pos - 1)
      end
    end
    fail("字符串未闭合")
  end

  local function parseNumber()
    local start = pos
    if text:byte(pos) == 45 then pos = pos + 1 end
    local digits = 0
    while pos <= len do
      local b = text:byte(pos)
      if b >= 48 and b <= 57 then pos = pos + 1; digits = digits + 1 else break end
    end
    if digits == 0 then fail("数字格式错误") end
    if text:byte(pos) == 46 then
      pos = pos + 1
      local frac = 0
      while pos <= len do
        local b = text:byte(pos)
        if b >= 48 and b <= 57 then pos = pos + 1; frac = frac + 1 else break end
      end
      if frac == 0 then fail("数字格式错误") end
    end
    local e = text:byte(pos)
    if e == 101 or e == 69 then
      pos = pos + 1
      local sign = text:byte(pos)
      if sign == 43 or sign == 45 then pos = pos + 1 end
      local exp = 0
      while pos <= len do
        local b = text:byte(pos)
        if b >= 48 and b <= 57 then pos = pos + 1; exp = exp + 1 else break end
      end
      if exp == 0 then fail("数字格式错误") end
    end
    local n = tonumber(text:sub(start, pos - 1))
    if not n or n ~= n or n == math.huge or n == -math.huge then fail("数字无效") end
    return n
  end

  parseValue = function(depth)
    if depth > 64 then fail("数据嵌套过深") end
    skip()
    local b = text:byte(pos)
    if not b then fail("数据不完整") end
    if b == 34 then return parseString() end
    if b == 123 then
      pos = pos + 1
      local obj = {}
      skip()
      if text:byte(pos) == 125 then pos = pos + 1; return obj end
      while true do
        skip()
        if text:byte(pos) ~= 34 then fail("对象键格式错误") end
        local key = parseString()
        skip()
        if text:byte(pos) ~= 58 then fail("对象格式错误") end
        pos = pos + 1
        obj[key] = parseValue(depth + 1)
        skip()
        local c = text:byte(pos)
        if c == 44 then pos = pos + 1
        elseif c == 125 then pos = pos + 1; return obj
        else fail("对象格式错误") end
      end
    end
    if b == 91 then
      pos = pos + 1
      local arr = {}
      skip()
      if text:byte(pos) == 93 then pos = pos + 1; return arr end
      while true do
        arr[#arr + 1] = parseValue(depth + 1)
        skip()
        local c = text:byte(pos)
        if c == 44 then pos = pos + 1
        elseif c == 93 then pos = pos + 1; return arr
        else fail("数组格式错误") end
      end
    end
    if text:sub(pos, pos + 3) == "true" then pos = pos + 4; return true end
    if text:sub(pos, pos + 4) == "false" then pos = pos + 5; return false end
    if b == 45 or (b >= 48 and b <= 57) then return parseNumber() end
    fail("不支持的数据")
  end

  local value = parseValue(1)
  skip()
  if pos <= len then fail("数据后有多余内容") end
  return value
end

function T.EncodePayload(payload)
  local ok, result = pcall(function()
    local json = EncodeValue(payload, 0, {})
    return "DING1:" .. #json .. ":" .. Adler32(json) .. ":" .. Base64Encode(json)
  end)
  if not ok then return nil, "编码失败：" .. tostring(result) end
  return result
end

function T.DecodeText(text)
  if type(text) ~= "string" then return nil, "没有可导入的数据。" end
  if #text > MAX_TEXT_LENGTH then return nil, "导入数据过长。" end
  local clean = text:gsub("%s+", "")
  local version = clean:match("^DING(%d+):")
  if not version then return nil, "无法识别的导入数据。" end
  if version ~= "1" then return nil, "不支持的导入数据版本。" end
  local len, sum, encoded = clean:match("^DING1:(%d+):(%d+):([A-Za-z0-9+/=]+)$")
  if not len then return nil, "导入数据格式错误。" end
  local ok, json = pcall(Base64Decode, encoded)
  if not ok then return nil, "导入数据已损坏。" end
  if #json ~= tonumber(len) or Adler32(json) ~= tonumber(sum) then
    return nil, "导入数据不完整或已损坏。"
  end
  if #json > MAX_JSON_LENGTH then return nil, "导入数据过长。" end
  local ok2, payload = pcall(DecodeJson, json)
  if not ok2 then return nil, "导入数据格式错误。" end
  return payload
end

local function IsFiniteNumber(v)
  return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function ArrayCount(value)
  if type(value) ~= "table" then return nil end
  local count, maxKey = 0, 0
  for k in pairs(value) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then return nil end
    count = count + 1
    if k > maxKey then maxKey = k end
  end
  if count ~= maxKey then return nil end
  return count
end

local VALID_ALIGN = { left = true, center = true, right = true }

local function NormalizeAreas(rawAreas)
  if rawAreas == nil then rawAreas = {} end
  local count = ArrayCount(rawAreas)
  if not count then return nil, "区域数据格式错误。" end
  if count > (ns.Areas.MAX_AREAS or 8) then return nil, "最多 8 个区域。" end
  local areas, seen = {}, {}
  for i = 1, count do
    local a = rawAreas[i]
    if type(a) ~= "table" then return nil, "区域数据格式错误。" end
    if type(a.id) ~= "string" or a.id == "" or seen[a.id] then return nil, "区域 id 无效或重复。" end
    if type(a.type) ~= "string" or not ns.areaTypes[a.type] then return nil, "区域类型无效。" end
    if type(a.name) ~= "string" then return nil, "区域名称无效。" end
    local areaName, nameErr = N.ValidateAreaName(a.name)
    if not areaName then return nil, nameErr or "区域名称无效。" end
    local rawSkills = a.skills
    if rawSkills == nil then rawSkills = {} end
    local skillCount = ArrayCount(rawSkills)
    if not skillCount then return nil, "技能关联数据格式错误。" end
    local skills = {}
    for j = 1, skillCount do
      local item = rawSkills[j]
      if type(item) ~= "table" or type(item.skill) ~= "string" or item.skill == ""
          or type(item.mode) ~= "string" or item.mode == "" then
        return nil, "技能关联数据格式错误。"
      end
      skills[j] = { skill = item.skill, mode = item.mode }
    end
    seen[a.id] = true
    areas[i] = { id = a.id, type = a.type, name = areaName, skills = skills }
  end
  return areas, seen
end

local function NormalizeAreaLayout(raw, areaSet)
  if raw == nil then return {} end
  if type(raw) ~= "table" then return nil, "布局数据格式错误。" end
  local out = {}
  for layoutName, bucket in pairs(raw) do
    if type(layoutName) ~= "string" or layoutName == "" or type(bucket) ~= "table" then
      return nil, "布局数据格式错误。"
    end
    local clean = {}
    for areaId, rec in pairs(bucket) do
      if type(areaId) ~= "string" then return nil, "区域 id 无效。" end
      if areaSet[areaId] then
        if type(rec) ~= "table" then return nil, "区域布局数据格式错误。" end
        local r = {}
        if rec.position ~= nil then
          local p = rec.position
          if type(p) ~= "table" or type(p.point) ~= "string" or p.point == ""
              or not IsFiniteNumber(p.x) or not IsFiniteNumber(p.y) then
            return nil, "区域位置数据无效。"
          end
          r.position = { point = p.point, x = p.x, y = p.y }
        end
        if rec.maxCount ~= nil then
          if not IsFiniteNumber(rec.maxCount) or rec.maxCount < 1 or rec.maxCount > 20 then
            return nil, "图标限制必须在 1 到 20 之间。"
          end
          r.maxCount = rec.maxCount
        end
        if rec.align ~= nil then
          if not VALID_ALIGN[rec.align] then return nil, "对齐方式无效。" end
          r.align = rec.align
        end
        if rec.iconSize ~= nil then
          if not IsFiniteNumber(rec.iconSize) or rec.iconSize < 20 or rec.iconSize > 80 then
            return nil, "图标尺寸必须在 20 到 80 之间。"
          end
          r.iconSize = rec.iconSize
        end
        if rec.spacing ~= nil then
          if not IsFiniteNumber(rec.spacing) or rec.spacing < 0 or rec.spacing > 20 then
            return nil, "图标间距必须在 0 到 20 之间。"
          end
          r.spacing = rec.spacing
        end
        if rec.hidden ~= nil then
          if type(rec.hidden) ~= "boolean" then return nil, "显隐设置无效。" end
          if rec.hidden then r.hidden = true end
        end
        if next(r) then clean[areaId] = r end
      end
    end
    if next(clean) then out[layoutName] = clean end
  end
  return out
end

function T.NormalizeImport(raw)
  if type(raw) ~= "table" then return nil, "导入数据格式错误。" end
  if raw.name ~= nil and type(raw.name) ~= "string" then return nil, "方案名称数据无效。" end
  local name, nameErr = N.ValidateSchemeName(raw.name)
  if not name then return nil, nameErr or "方案名称无效。" end
  local areas, areaSet = NormalizeAreas(raw.areas)
  if not areas then return nil, areaSet or "区域数据格式错误。" end
  local areaLayout, err = NormalizeAreaLayout(raw.areaLayout, areaSet)
  if not areaLayout then return nil, err end
  local nextAreaId = 1
  if raw.nextAreaId ~= nil then
    if not IsFiniteNumber(raw.nextAreaId) or raw.nextAreaId < 1 then return nil, "nextAreaId 无效。" end
    nextAreaId = math.floor(raw.nextAreaId)
  end
  for _, area in ipairs(areas) do
    local suffix = tonumber(area.id:match("^area_(%d+)$"))
    if suffix and suffix + 1 > nextAreaId then nextAreaId = suffix + 1 end
  end
  local sounds, soundErr = ns.Sound.NormalizeMap(raw.sounds, true)
  if not sounds then return nil, soundErr end
  return {
    name = name, areas = areas, areaLayout = areaLayout,
    sounds = sounds, nextAreaId = nextAreaId,
  }
end

function T.GetExistingLayoutNames()
  local set = {}
  if type(C_EditMode) == "table" and type(C_EditMode.GetLayouts) == "function" then
    local ok, info = pcall(C_EditMode.GetLayouts)
    if ok and type(info) == "table" and type(info.layouts) == "table" then
      for _, layout in ipairs(info.layouts) do
        if type(layout) == "table" and type(layout.layoutName) == "string" then
          set[layout.layoutName] = true
        end
      end
    end
  end
  for _, pair in ipairs({
    { "EDIT_MODE_MODERN_SYSTEM_MAP", "Modern" },
    { "EDIT_MODE_CLASSIC_SYSTEM_MAP", "Classic" },
    { "EDIT_MODE_GAMEPAD_SYSTEM_MAP", "Gamepad" },
  }) do
    if rawget(_G, pair[1]) then set[pair[2]] = true end
  end
  return set
end

function T.GetMissingLayouts(areaLayout)
  local existing = T.GetExistingLayoutNames()
  local missing = {}
  for layoutName in pairs(areaLayout or {}) do
    if type(layoutName) == "string" and not existing[layoutName] then
      missing[#missing + 1] = layoutName
    end
  end
  table.sort(missing)
  return missing
end

function T.ExportScheme(name)
  local data = ns.Schemes.GetData(name)
  if not data then return nil, "找不到要导出的方案。" end
  return T.EncodePayload({
    name = name,
    areas = ns.CopyTable(data.areas or {}),
    areaLayout = ns.CopyTable(data.areaLayout or {}),
    sounds = ns.CopyTable(data.sounds or {}),
    nextAreaId = data.nextAreaId or 1,
  })
end

function T.PlanImport(text)
  local raw, err = T.DecodeText(text)
  if not raw then return nil, err end
  local payload, verr = T.NormalizeImport(raw)
  if not payload then return nil, verr end
  return { payload = payload, missing = T.GetMissingLayouts(payload.areaLayout) }
end

function T.ApplyImport(plan, name, ignoreMissing)
  if type(plan) ~= "table" or type(plan.payload) ~= "table" then
    return nil, "没有可导入的数据。"
  end
  if plan.missing and #plan.missing > 0 and not ignoreMissing then
    return nil, "missing_layouts"
  end
  local areaLayout = ns.CopyTable(plan.payload.areaLayout or {})
  if ignoreMissing and plan.missing then
    for _, layoutName in ipairs(plan.missing) do areaLayout[layoutName] = nil end
  end
  return ns.Schemes.AddImported(name, plan.payload.areas, areaLayout,
    plan.payload.nextAreaId, ns.CopyTable(plan.payload.sounds or {}))
end

return T
