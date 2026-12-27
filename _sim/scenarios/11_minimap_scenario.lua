local H = dofile("_sim/helpers/editmode.lua")

scenario("minimap: Ding 小地图按钮注册、显隐和左右键", {}, function(sim)
  local G = sim.G
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  sim:advance(0.05)

  local ns = H.ns(sim)
  assert(ns.Minimap and ns.Minimap.registered, "Ding 没有向 LibDBIcon 注册")
  local icon = G.LibStub("LibDBIcon-1.0"):GetMinimapButton("Ding")
  assert(icon and icon:IsShown(), "Ding 小地图按钮不存在或默认没有显示")
  assert(icon.icon:GetWidth() == 20 and icon.icon:GetHeight() == 20,
    "Ding 小地图图标不是 20×20")
  assert(type(G.DingDB.minimap) == "table" and G.DingDB.minimap.hide == false,
    "账号存档缺少默认显示状态")

  local checkbox = assert(ns.Config.settingsMinimapCheck)
  assert(checkbox:GetChecked() == true and checkbox.Text:GetText() == "显示小地图图标",
    "设置页小地图复选框没有按存档勾选")
  sim:click(checkbox)
  assert(G.DingDB.minimap.hide == true and not icon:IsShown(), "取消勾选没有隐藏小地图按钮")
  sim:click(checkbox)
  assert(G.DingDB.minimap.hide == false and icon:IsShown(), "重新勾选没有恢复小地图按钮")

  sim:click(icon, "LeftButton")
  assert(ns.Config.frame:IsShown(), "左键没有打开配置窗口")
  sim:click(icon, "LeftButton")
  assert(not ns.Config.frame:IsShown(), "再次左键没有关闭配置窗口")
  sim:click(icon, "LeftButton")
  assert(ns.Config.frame:IsShown(), "关闭后再次左键没有重新打开配置窗口")
  local openedCategory
  local originalOpen = G.Settings.OpenToCategory
  G.Settings.OpenToCategory = function(categoryID) openedCategory = categoryID end
  local ok, err = pcall(function() sim:click(icon, "RightButton") end)
  G.Settings.OpenToCategory = originalOpen
  assert(ok, tostring(err))
  assert(not ns.Config.frame:IsShown(), "右键前没有收起配置窗口")
  assert(openedCategory == ns.Config.settingsCategory:GetID(), "右键没有打开 Ding 设置分类")
end)
