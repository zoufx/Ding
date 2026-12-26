-- Ding/Names.lua
-- 区域名称与方案名称的唯一规则来源：界面输入过滤与各写入入口校验共用同一套字符判断。
local addonName, ns = ...

ns.Names = ns.Names or {}
local N = ns.Names

N.AREA_MAX_CHARS = 5
N.SCHEME_MAX_CHARS = 20

local AREA_FORMAT_ERROR = "区域名称只能包含 1 到 5 个汉字、字母、数字、- 或 _。"
local SCHEME_FORMAT_ERROR = "方案名称只能包含 1 到 20 个汉字、字母、数字、- 或 _。"

function N.Trim(value)
  if type(value) ~= "string" then return nil end
  return value:match("^%s*(.-)%s*$")
end

local function IsHan(codepoint)
  return codepoint >= 0x4E00 and codepoint <= 0x9FFF
end

local function IsNameChar(codepoint)
  return IsHan(codepoint)
    or (codepoint >= 48 and codepoint <= 57)
    or (codepoint >= 65 and codepoint <= 90)
    or (codepoint >= 97 and codepoint <= 122)
    or codepoint == 45   -- -
    or codepoint == 95   -- _
end

-- 读取 index 处的一个 UTF-8 码点；非法字节返回 nil 并只前进一个字节，调用方决定拒绝还是忽略。
local function DecodeUtf8(text, index)
  local first = text:byte(index)
  if not first then return nil, index + 1 end
  if first < 0x80 then return first, index + 1 end

  local continuation, codepoint
  if first >= 0xC2 and first <= 0xDF then
    continuation, codepoint = 1, first - 0xC0
  elseif first >= 0xE0 and first <= 0xEF then
    continuation, codepoint = 2, first - 0xE0
  elseif first >= 0xF0 and first <= 0xF4 then
    continuation, codepoint = 3, first - 0xF0
  else
    return nil, index + 1
  end

  local nextIndex = index + 1
  for _ = 1, continuation do
    local byte = text:byte(nextIndex)
    if not byte or byte < 0x80 or byte > 0xBF then return nil, index + 1 end
    codepoint = codepoint * 64 + (byte - 0x80)
    nextIndex = nextIndex + 1
  end

  if continuation == 2 then
    if codepoint < 0x800 or (codepoint >= 0xD800 and codepoint <= 0xDFFF) then
      return nil, index + 1
    end
  elseif continuation == 3 and (codepoint < 0x10000 or codepoint > 0x10FFFF) then
    return nil, index + 1
  end
  return codepoint, nextIndex
end

local function ValidateName(value, maxChars, isAllowed, emptyMessage, formatError)
  local trimmed = N.Trim(value)
  if not trimmed or trimmed == "" then return nil, emptyMessage end
  local count = 0
  local index = 1
  while index <= #trimmed do
    local codepoint, nextIndex = DecodeUtf8(trimmed, index)
    if not codepoint or not isAllowed(codepoint) then return nil, formatError end
    count = count + 1
    if count > maxChars then return nil, formatError end
    index = nextIndex
  end
  return trimmed
end

function N.ValidateAreaName(value)
  return ValidateName(value, N.AREA_MAX_CHARS, IsNameChar, "区域名称不能为空。", AREA_FORMAT_ERROR)
end

function N.ValidateSchemeName(value)
  return ValidateName(value, N.SCHEME_MAX_CHARS, IsNameChar, "方案名称不能为空。", SCHEME_FORMAT_ERROR)
end

local function SanitizeInput(value, maxChars, isAllowed)
  if type(value) ~= "string" then return "" end
  local parts = {}
  local count = 0
  local index = 1
  while index <= #value and count < maxChars do
    local codepoint, nextIndex = DecodeUtf8(value, index)
    if codepoint and isAllowed(codepoint) then
      count = count + 1
      parts[#parts + 1] = value:sub(index, nextIndex - 1)
    end
    index = nextIndex
  end
  return table.concat(parts)
end

function N.SanitizeAreaInput(value)
  return SanitizeInput(value, N.AREA_MAX_CHARS, IsNameChar)
end

function N.SanitizeSchemeInput(value)
  return SanitizeInput(value, N.SCHEME_MAX_CHARS, IsNameChar)
end

return N
