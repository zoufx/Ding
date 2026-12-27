-- tests/reload_cases.lua
-- 在全新 Lua 运行时读取 reload_fixture.lua，验证 /reload 后窗口、代理与预览恢复。

-- 重新加载后的角色显式设为已学 18 个预置技能，避免依赖 harness 的默认 LEARNED。
for _, skill in ipairs(NS.Areas.Skills()) do
  for _, spellId in ipairs(skill.spells or {}) do LEARNED[spellId] = true end
  if skill.learnedSpell then LEARNED[skill.learnedSpell] = true end
end
TRAIT_RANKS[105712] = 1
ResetTalentGroupPoints()
SetTalentGroupPoints(TEST_GROUP_IDS.subtlety, 31)
SetTalentGroupPoints(TEST_GROUP_IDS.combat, 16)
local refreshCalls = 0
local realRefreshTalentGroupOrder = NS.Config.RefreshTalentGroupOrder
NS.Config.RefreshTalentGroupOrder = function(...)
  refreshCalls = refreshCalls + 1
  return realRefreshTalentGroupOrder(...)
end
fire("ADDON_LOADED", "Ding")
fire("PLAYER_LOGIN")
check("重载：ADDON_LOADED / PLAYER_LOGIN 不重算技能池顺序", refreshCalls == 0)
fire("PLAYER_ENTERING_WORLD")
advance(0)
NS.Config.RefreshTalentGroupOrder = realRefreshTalentGroupOrder
check("重载：只在进入世界后重算一次技能池顺序", refreshCalls == 1)
local C = NS.Config
local UI = C.ui
local E = NS.EditMode

local function click(button)
  if button and button._customOnMouseUp then
    button._customOnMouseUp(button, "LeftButton", true)
    return
  end
  local fn = assert(button and button:GetScript("OnClick"), "缺少可点击按钮")
  fn(button, "LeftButton")
end

local function modeTile(list, skillId, mode)
  for _, tile in ipairs(list or {}) do
    if tile._skillId == skillId and tile._mode == mode then return tile end
  end
end

check("重载：从角色存档读取两个区域", #NS.Areas.List() == 2
  and NS.Areas.List()[1].id == "area_1" and NS.Areas.List()[2].id == "area_2")
check("重载：设置页重新注册且只有一个 Ding 分类",
  C._settingsRegistered == true and #SETTINGS_CATEGORIES == 1
  and #SETTINGS_ADDON_CATEGORIES == 1 and C.settingsCategory.name == "Ding")
check("重载：小地图按钮按账号存档保持隐藏和位置",
  NS.Minimap.IsVisible() == false and DingDB.minimap.hide == true
  and DingDB.minimap.minimapPos == 137 and DBICON_STUB.registerCount == 1
  and DBICON_STUB.databases.Ding == DingDB.minimap
  and not DBICON_STUB.buttons.Ding:IsShown()
  and C.settingsMinimapCheck:GetChecked() == false)
check("重载：按存档建立代理和四项配置",
  E.GetProxy("area_1") and E.GetProxy("area_2")
  and #(E.library.frameSettings[E.GetProxy("area_1")] or {}) == 4
  and #(E.library.frameSettings[E.GetProxy("area_2")] or {}) == 4)
check("重载：代理显示名恢复", E.library.frameDefaults[E.GetProxy("area_2")].label == "Ding: 爆发")
check("重载：原布局的显隐和显示项保持",
  NS.IsAreaHidden("area_1", "test") == true
  and NS.GetAreaDisplay("test", "area_2").maxCount == 1
  and NS.GetAreaDisplay("test", "area_2").align == "right"
  and NS.GetAreaDisplay("test", "area_2").iconSize == 44
  and NS.GetAreaDisplay("test", "area_2").spacing == 4)
check("重载：保存的位置直接用于代理",
  E.GetProxy("area_2").lastPoint and E.GetProxy("area_2").lastPoint.x == 12
  and E.GetProxy("area_2").lastPoint.y == -34)
check("重载：当前方案音效配置恢复",
  NS.Sound.Get("strike", "ready") == "01_ding"
  and NS.Sound.Get("riposte", "ready") == "02_sword_ring")

SlashCmdList["DING"]("")
check("重载：/ding 仍从技能池首页打开", C.frame:IsShown() and C.view == "pool" and #UI.areaTabs == 2)
check("重载：进入世界后已按当前天赋点数排好技能池顺序（通用→敏锐→战斗→奇袭）",
  #UI.poolGroupOrder == 4
  and UI.poolGroupOrder[1] == TEST_GROUP_IDS.general
  and UI.poolGroupOrder[2] == TEST_GROUP_IDS.subtlety
  and UI.poolGroupOrder[3] == TEST_GROUP_IDS.combat
  and UI.poolGroupOrder[4] == TEST_GROUP_IDS.assassination)
click(UI.areaTabs[2])
check("重载：区域页恢复保存的显示顺序",
  UI.areaTitle ~= nil and UI.areaTitle:GetText() == "爆发" and #UI.shownTiles == 2
  and UI.shownTiles[1]._skillId == "strike"
  and UI.shownTiles[1]._caption:GetText() == "就绪"
  and UI.shownTiles[2]._skillId == "riposte"
  and UI.shownTiles[1]._soundBadge ~= nil
  and UI.shownTiles[2]._soundBadge ~= nil
  and #UI.hiddenTiles == #NS.Areas.EligibleOptions("skill") - 2)
check("重载：预览继续服从布局的 maxCount 截断", #((E.GetProxy("area_2").preview or {}).textures or {}) == 1)

for _, id in ipairs({ 1329283, 1329549, 14251 }) do LEARNED[id] = true end
IN_COMBAT, CAN_ATTACK, TARGET_DEAD, CD_READY = true, true, false, true
setUnit("target", "GUID-RELOAD", "RELOAD")
NS.RefreshLearned()
NS.RefreshDisplay()
local visible = {}
for _, entry in ipairs(NS.lastAreas or {}) do
  if entry.area.id == "area_2" then
    for _, item in ipairs(entry.skills or {}) do visible[#visible + 1] = item.skill.id end
  end
end
check("重载：保存的关联与顺序继续驱动实际显示，maxCount=1 截断", table.concat(visible, ",") == "strike",
  table.concat(visible, ","))

local addTile = modeTile(UI.hiddenTiles, "ghostly_strike", "ready")
UI.displayHeader._rect = { left = 0, bottom = 80, width = 252, height = 22 }
UI.displayGrid._rect = { left = 13, bottom = 0, width = 239, height = 58 }
UI.hiddenHeader._rect = { left = 0, bottom = 300, width = 252, height = 22 }
UI.hiddenGrid._rect = { left = 13, bottom = 400, width = 239, height = 116 }
CURSOR_X, CURSOR_Y = 80, 91
local start = addTile:GetScript("OnDragStart")
start(addTile)
local monitor = UI.dragMonitor
monitor:GetScript("OnUpdate")(monitor, 0)
monitor:GetScript("OnEvent")(monitor, "GLOBAL_MOUSE_UP", "LeftButton")
advance(0)
check("重载：可以继续从窗口追加技能并立即写入当前角色数据",
  #NS.Areas.Find("area_2").skills == 3 and NS.Areas.Find("area_2").skills[3].skill == "ghostly_strike"
  and C.drag == nil and not UI.dragMonitor:IsShown())

local created = NS.Areas.Create("重载后新增", "target")
check("重载：nextAreaId 保持单调，不覆盖已有区域", created and created.id == "area_6" and created.id ~= "area_1")
check("重载：新增区域立即进入编辑模式注册",
  E.GetProxy("area_6") ~= nil and E.library.frameSelections[E.GetProxy("area_6")] ~= nil
  and #E.library.frameSettings[E.GetProxy("area_6")] == 4)
