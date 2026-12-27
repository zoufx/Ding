local H = dofile("_sim/helpers/editmode.lua")

scenario("editmode panel: 空方案不显示 Ding 标题与空勾选块", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)

  local ns = H.ns(sim)
  local S = ns.Schemes
  local E = ns.EditMode
  assert(E.panelTitle and E.panelTitle:IsShown(), "有区域时 Ding 标题应显示")
  assert(E.panelBlock and E.panelBlock:IsShown() and #E.panelChecks == 4,
    "有区域时勾选块应显示且行数等于区域数")

  -- 空方案在配置窗口建好后，进入编辑模式时才按当前方案重建面板。
  assert(S.Create("空面板") == true, "新建空方案失败")
  H.enter(sim)
  assert(#ns.Areas.List() == 0, "新方案应为空")
  assert(E.panelTitle and not E.panelTitle:IsShown(), "空方案不应显示 Ding 标题")
  assert(E.panelBlock and not E.panelBlock:IsShown(), "空方案不应显示空勾选块")
  assert(E.panelChecks and #E.panelChecks == 0, "空方案不应有勾选行")
  assert(E.panelTitle:GetParent() == E.panelBlock:GetParent(),
    "隐藏的 Ding 标题和空块应仍挂在原生高级选项容器下")
  H.exit(sim)

  local first = assert(ns.Areas.Create("首个", "skill"), "空方案添加第一个区域失败")
  H.enter(sim)
  assert(E.panelTitle:IsShown() and E.panelBlock:IsShown(), "添加第一个区域后应显示 Ding 标题和勾选块")
  assert(#E.panelChecks == 1 and E.panelChecks[1].id == first.id, "勾选行应跟随首个区域")
  H.exit(sim)

  assert(ns.Areas.Delete(first.id) == true, "删除唯一区域失败")
  H.enter(sim)
  assert(not E.panelTitle:IsShown() and not E.panelBlock:IsShown(),
    "删到 0 个区域后应再次隐藏 Ding 标题和空勾选块")
  assert(#E.panelChecks == 0, "删到 0 个区域后不应有勾选行")
  H.exit(sim)

  assert(S.Switch("默认") == true, "切回默认方案失败")
  H.enter(sim)
  assert(E.panelTitle:IsShown() and E.panelBlock:IsShown() and #E.panelChecks == 4,
    "切回有区域的方案后应恢复显示")
  H.exit(sim)
  print("  editmode panel visibility ok")
end)
