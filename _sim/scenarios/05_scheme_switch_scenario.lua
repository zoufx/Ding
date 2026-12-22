local H = dofile("_sim/helpers/editmode.lua")

scenario("schemes: 切换方案重建代理/预览与编辑模式数据", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)

  local ns = H.ns(sim)
  local S = ns.Schemes
  local defaultPos = H.serialize({ point = "CENTER", x = 321, y = -45 })
  assert(S.GetActiveName() == "默认", "老存档应成为默认方案")
  assert(H.proxy(sim, "area_1") ~= nil, "默认方案应有代理")
  assert(H.proxyPos(sim, "area_1") == defaultPos, "默认方案初始位置不对")

  assert(S.Create("第二方案") == true, "新建方案失败")
  assert(S.GetActiveName() == "第二方案")
  assert(#ns.Areas.List() == 0, "新方案应为空白")
  assert(H.proxy(sim, "area_1") == nil, "切换方案后旧区域代理应注销")

  local area = assert(ns.Areas.Create("第二区", "skill"), "第二方案创建区域失败")
  assert(H.proxy(sim, area.id) ~= nil, "新方案区域应注册代理")
  assert(H.proxyPos(sim, area.id) == H.serialize({ point = "CENTER", x = 0, y = 0 }),
    "新方案区域应使用默认位置")

  assert(S.Switch("默认") == true)
  assert(#ns.Areas.List() == 4, "切回默认方案区域数不对")
  assert(H.proxyPos(sim, "area_1") == defaultPos, "切回默认方案位置不对")

  H.enter(sim)
  assert(G.DingEdit_area_1 ~= nil)
  H.select(sim, "area_1")
  H.key(sim, "RIGHT")
  assert(ns.EditMode.staged.area_1.position.x == 322, "编辑模式未暂存移动")
  H.exit(sim)
  assert(G.DingCharacterDB.areaLayout.test.area_1.position.x == 321, "退出未保存应回滚")

  assert(S.Switch("第二方案") == true)
  assert(#ns.Areas.List() == 1 and ns.Areas.List()[1].name == "第二区")
  assert(H.proxyPos(sim, "area_1") == H.serialize({ point = "CENTER", x = 0, y = 0 }),
    "第二方案的位置存档应独立")
  assert(S.Switch("默认") == true)
  assert(H.proxyPos(sim, "area_1") == defaultPos)
  print("  scheme switch ok")
end)
