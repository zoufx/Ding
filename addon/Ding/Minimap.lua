-- Ding/Minimap.lua
-- 职责：向 LibDBIcon 注册 Ding 的小地图按钮，转发左右键并同步显示偏好。
local addonName, ns = ...

local M = {}
ns.Minimap = M

local BUTTON_NAME = "Ding"
local ICON_PATH = "Interface\\AddOns\\Ding\\Media\\DingMinimapIcon.tga"
local ICON_SIZE = 20

local function OnClick(_, button)
  local config = ns.Config
  if not config then return end
  if button == "LeftButton" then
    if config.Toggle then config.Toggle() end
  elseif button == "RightButton" then
    if config.OpenSettings then config.OpenSettings() end
  end
end

local function OnTooltipShow(tooltip)
  tooltip:AddLine("Ding", 1, 1, 1)
  tooltip:AddLine("左键：配置界面", 1, 1, 1)
  tooltip:AddLine("右键：使用说明", 1, 1, 1)
end

function M.Init()
  if M.registered then return true end
  local db = ns.db
  if type(db) ~= "table" or type(db.minimap) ~= "table" then return false end
  local dataBroker = LibStub("LibDataBroker-1.1", true)
  local dbIcon = LibStub("LibDBIcon-1.0", true)
  if not dataBroker or not dbIcon then return false end
  local object = M.dataObject
  if not object then
    object = dataBroker:NewDataObject(BUTTON_NAME, {
      type = "launcher",
      icon = ICON_PATH,
      OnClick = OnClick,
      OnTooltipShow = OnTooltipShow,
    })
    M.dataObject = object
  end
  local ok, err = pcall(dbIcon.Register, dbIcon, BUTTON_NAME, object, db.minimap)
  if not ok then
    if ns.RecordErrorLog then ns.RecordErrorLog("init", "minimap", tostring(err)) end
    return false
  end
  local iconOk, iconErr = pcall(dbIcon.SetButtonIcon, dbIcon, BUTTON_NAME, ICON_PATH, ICON_SIZE, "CENTER", 0, 0)
  if not iconOk and ns.RecordErrorLog then
    ns.RecordErrorLog("init", "minimap", tostring(iconErr))
  end
  M.dbIcon = dbIcon
  M.registered = true
  return true
end

function M.SetVisible(visible)
  local db = ns.db
  if type(db) ~= "table" or type(db.minimap) ~= "table" then return false end
  db.minimap.hide = not visible
  if M.dbIcon and M.registered then
    M.dbIcon:Refresh(BUTTON_NAME, db.minimap)
  end
  return true
end

function M.IsVisible()
  local db = ns.db
  return type(db) == "table" and type(db.minimap) == "table" and not db.minimap.hide
end
