-- tests/minimap_cases.lua
-- 小地图按钮：LibDBIcon 注册、设置页复选框、左右键与显示状态。

local C = NS.Config
local M = NS.Minimap
local ICON = "Interface\\AddOns\\Ding\\Media\\DingMinimapIcon.tga"

local function clickCheckbox(checked)
  local button = C.settingsMinimapCheck
  button:SetChecked(checked)
  button:GetScript("OnClick")(button, "LeftButton")
end

local function tooltipLines(object)
  local lines = {}
  object.OnTooltipShow({
    AddLine = function(_, text) lines[#lines + 1] = text end,
  })
  return lines
end

check("小地图按钮：旧账号存档没有小地图字段时默认显示",
  type(DingDB.minimap) == "table" and DingDB.minimap.hide == false and M.IsVisible() == true)
check("小地图按钮：初始化只向 LibDBIcon 注册一次，沿用账号存档并写入数据对象",
  M.registered == true and DBICON_STUB.registerCount == 1
  and DBICON_STUB.objects.Ding == LDB_STUB.objects.Ding
  and DBICON_STUB.databases.Ding == DingDB.minimap
  and DBICON_STUB.objects.Ding.type == "launcher"
  and DBICON_STUB.objects.Ding.icon == ICON
  and DBICON_STUB.buttons.Ding and DBICON_STUB.buttons.Ding:IsShown())
check("小地图按钮：用配置界面同款圆形图标，居中放大到 20×20",
  DBICON_STUB.iconOverrides.Ding
  and DBICON_STUB.iconOverrides.Ding.texture == ICON
  and DBICON_STUB.iconOverrides.Ding.size == 20
  and DBICON_STUB.iconOverrides.Ding.framePoint == "CENTER"
  and DBICON_STUB.iconOverrides.Ding.offsetX == 0
  and DBICON_STUB.iconOverrides.Ding.offsetY == 0)
check("小地图按钮：重复初始化不会注册第二个图标",
  M.Init() == true and DBICON_STUB.registerCount == 1)
check("小地图按钮：悬停提示给出插件名和左右键用途",
  table.concat(tooltipLines(DBICON_STUB.objects.Ding), "\n")
    == "Ding\n左键：配置界面\n右键：使用说明")

local title = C.settingsMinimapTitle
local checkbox = C.settingsMinimapCheck
check("设置页：编辑模式按钮之后、快捷键提示之前是小地图按钮标题和勾选框",
  title and title:GetText() == "小地图按钮"
  and title.lastPoint.relativeTo == C.settingsEditButton
  and title.lastPoint.point == "TOPLEFT" and title.lastPoint.relativePoint == "BOTTOMLEFT"
  and title.lastPoint.y == -24
  and checkbox and checkbox.template == "UICheckButtonTemplate"
  and checkbox:GetParent() == C.settingsPage
  and checkbox.lastPoint.relativeTo == title and checkbox.lastPoint.y == -8
  and checkbox.Text and checkbox.Text:GetText() == "显示小地图图标"
  and C.settingsHint.lastPoint.relativeTo == checkbox and C.settingsHint.lastPoint.y == -20
  and checkbox:GetChecked() == true)
check("设置页：小地图按钮标题与现有标题同色",
  title.color[1] == C.settingsUsageTitle.color[1]
  and title.color[2] == C.settingsUsageTitle.color[2]
  and title.color[3] == C.settingsUsageTitle.color[3])

DingDB.minimap.minimapPos = 137
clickCheckbox(false)
check("设置页：取消勾选立即隐藏图标并保存偏好，不改位置角度",
  DingDB.minimap.hide == true and DingDB.minimap.minimapPos == 137
  and M.IsVisible() == false and not DBICON_STUB.buttons.Ding:IsShown())
C.Close()
SlashCmdList["DING"]("")
check("小地图按钮：图标隐藏时 /ding 仍能打开配置窗口", C.frame:IsShown() and C.view == "pool")
C.Close()
Ding_OpenConfigFromBinding()
check("小地图按钮：图标隐藏时快捷键仍能打开配置窗口", C.frame:IsShown() and C.view == "pool")
Ding_OpenConfigFromBinding()
check("小地图按钮：隐藏图标不改变快捷键原行为", not C.frame:IsShown())

clickCheckbox(true)
check("设置页：重新勾选立即显示图标且沿用上次位置",
  DingDB.minimap.hide == false and DingDB.minimap.minimapPos == 137
  and M.IsVisible() == true and DBICON_STUB.buttons.Ding:IsShown())

local object = DBICON_STUB.objects.Ding
C.Close()
object.OnClick(object, "LeftButton")
check("小地图按钮：左键打开配置界面", C.frame:IsShown() and C.view == "pool")
object.OnClick(object, "LeftButton")
check("小地图按钮：配置窗口已打开时再次左键关闭它", not C.frame:IsShown())
object.OnClick(object, "LeftButton")
check("小地图按钮：关闭后再次左键可重新打开配置界面", C.frame:IsShown() and C.view == "pool")

OPEN_TO_CATEGORY_CALLS = {}
object.OnClick(object, "RightButton")
check("小地图按钮：右键收起配置窗口并直接打开 Ding 原生设置分类",
  not C.frame:IsShown() and #OPEN_TO_CATEGORY_CALLS == 1
  and OPEN_TO_CATEGORY_CALLS[1] == C.settingsCategory:GetID())

OPEN_TO_CATEGORY_CALLS = {}
object.OnClick(object, "MiddleButton")
check("小地图按钮：其他鼠标键不触发配置窗口或设置页",
  not C.frame:IsShown() and #OPEN_TO_CATEGORY_CALLS == 0)

local errorLogBefore = #DingDB.errorLog
OPEN_TO_CATEGORY_CALLS = {}
OPEN_TO_CATEGORY_ERROR = "测试：设置面板打开失败"
local openErrResult = C.OpenSettings()
OPEN_TO_CATEGORY_ERROR = nil
local openErrLog = DingDB.errorLog[#DingDB.errorLog]
check("设置页：原生打开报错时返回 false 并记录原始错误",
  openErrResult == false and #DingDB.errorLog == errorLogBefore + 1
  and #OPEN_TO_CATEGORY_CALLS == 1 and openErrLog
  and openErrLog.kind == "ui" and openErrLog.rule == "open_settings"
  and tostring(openErrLog.msg):find("测试：设置面板打开失败", 1, true) ~= nil)

local dataObject = M.dataObject
M.registered = false
M.dbIcon = nil
DBICON_STUB.objects.Ding = nil
DBICON_STUB.buttons.Ding = nil
DBICON_STUB.databases.Ding = nil
DBICON_STUB.iconOverrides.Ding = nil
DBICON_STUB.registerCount = 0
DBICON_STUB.failNextRegister = "测试：模拟注册失败"
errorLogBefore = #DingDB.errorLog
local firstRetry = M.Init()
local retryErrLog = DingDB.errorLog[#DingDB.errorLog]
local retryErrorLogged = #DingDB.errorLog == errorLogBefore + 1 and retryErrLog
  and retryErrLog.kind == "init" and retryErrLog.rule == "minimap"
  and tostring(retryErrLog.msg):find("测试：模拟注册失败", 1, true) ~= nil
local firstRegistered = DBICON_STUB.objects.Ding ~= nil
local secondRetry = M.Init()
check("小地图按钮：首次注册失败会记日志，重试复用数据对象并成功",
  firstRetry == false and retryErrorLogged and not firstRegistered
  and secondRetry == true and M.registered == true
  and M.dataObject == dataObject and LDB_STUB.objects.Ding == dataObject
  and DBICON_STUB.registerCount == 1
  and DBICON_STUB.databases.Ding == DingDB.minimap
  and DBICON_STUB.iconOverrides.Ding and DBICON_STUB.iconOverrides.Ding.size == 20)
