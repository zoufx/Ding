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
  assert(ns.Sound.Set("strike", "ready", "01_ding") == true, "默认方案应能保存音效")

  assert(S.Create("第二方案") == true, "新建方案失败")
  assert(S.GetActiveName() == "第二方案")
  assert(#ns.Areas.List() == 0, "新方案应为空白")
  assert(ns.Sound.Get("strike", "ready") == nil, "新方案不应继承旧方案音效")
  assert(ns.Sound.Set("strike", "ready", "02_sword_ring") == true, "第二方案应能保存音效")
  assert(H.proxy(sim, "area_1") == nil, "切换方案后旧区域代理应注销")

  local area = assert(ns.Areas.Create("第二区", "skill"), "第二方案创建区域失败")
  assert(H.proxy(sim, area.id) ~= nil, "新方案区域应注册代理")
  assert(H.proxyPos(sim, area.id) == H.serialize({ point = "CENTER", x = 0, y = 0 }),
    "新方案区域应使用默认位置")

  assert(S.Switch("默认") == true)
  assert(#ns.Areas.List() == 4, "切回默认方案区域数不对")
  assert(ns.Sound.Get("strike", "ready") == "01_ding", "默认方案音效应恢复")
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
  assert(ns.Sound.Get("strike", "ready") == "02_sword_ring", "第二方案音效应恢复")
  assert(H.proxyPos(sim, "area_1") == H.serialize({ point = "CENTER", x = 0, y = 0 }),
    "第二方案的位置存档应独立")
  assert(S.Switch("默认") == true)
  assert(ns.Sound.Get("strike", "ready") == "01_ding", "再次切回默认音效应恢复")
  assert(H.proxyPos(sim, "area_1") == defaultPos)

  assert(S.Copy("默认", "默认副本") == true, "复制方案失败")
  assert(S.GetActiveName() == "默认副本", "复制方案后应选中副本")
  assert(ns.Sound.Get("strike", "ready") == "01_ding", "复制方案后应使用副本音效")
  assert(#ns.Areas.List() == 4, "副本应包含默认方案区域")
  assert(H.proxy(sim, "area_1") ~= nil, "复制方案后应重建副本代理")
  assert(H.proxyPos(sim, "area_1") == defaultPos, "副本应继承默认方案位置")

  -- 新版 sim 的原生重载：按 savedState 重建客户端，而不是直接复用内存里的 Ding 表。
  assert(S.Switch("第二方案") == true)
  local saved = sim:savedState()
  assert(saved.DingCharacterDB.activeScheme == "第二方案", "savedState 应包含当前方案")
  assert(saved.DingCharacterDB.sounds
    and saved.DingCharacterDB.sounds["strike:ready"] == "02_sword_ring",
    "savedState 应包含当前方案音效")
  local reloaded = sim:reload()
  reloaded:expectNoErrors("Ding")
  reloaded:expectNoGamepadTaint("Ding")
  reloaded:expectNoStrandedWaits("Ding")
  H.prepareRogue(reloaded)
  assert(reloaded.flavor == "forever", "重载后应仍是 Forever 客户端")
  local reloadedNs = H.ns(reloaded)
  assert(reloadedNs.Schemes.GetActiveName() == "第二方案", "重载后当前方案未恢复")
  assert(reloadedNs.Sound.Get("strike", "ready") == "02_sword_ring",
    "重载后当前方案音效应恢复")
  assert(#reloadedNs.Areas.List() == 1 and reloadedNs.Areas.List()[1].name == "第二区",
    "重载后应只恢复当前方案的区域")
  assert(H.proxy(reloaded, area.id) ~= nil and H.proxy(reloaded, "area_4") == nil,
    "重载后只应重建当前方案的区域代理")
  assert(H.proxyPos(reloaded, area.id) == H.serialize({ point = "CENTER", x = 0, y = 0 }),
    "重载后第二方案区域应使用保存的默认位置")
  assert(reloadedNs.Schemes.Switch("默认") == true
    and reloadedNs.Sound.Get("strike", "ready") == "01_ding",
    "重载后其他方案音效也应保留")
  print("  scheme switch ok")
end)
