local H = dofile("_sim/helpers/editmode.lua")

scenario("schemes ui: 配置窗口方案下拉", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)
  local ns = H.ns(sim)
  local C = ns.Config
  local commands = sim:slashCommands("Ding")
  assert(#commands == 1 and commands[1] == "/ding", "Ding 应只注册 /ding 命令")
  sim:slash("/ding")
  assert(C.frame and C.frame:IsShown(), "游戏内 /ding 命令没有打开配置窗口")
  assert(C.ui.schemeDropdown ~= nil, "方案下拉不存在")
  local ok, err = pcall(C.ui.schemeDropdown.GenerateMenu, C.ui.schemeDropdown)
  assert(ok, tostring(err))
  C.OpenSchemeExportDialog()
  local box = C.ui.modalExportBox
  assert(box ~= nil, "导出弹窗没有编码编辑框")
  assert(box:GetWidth() > 0, "导出编码框宽度为 0")
  assert(box:GetText() == assert(ns.Transfer.ExportScheme(ns.Schemes.GetActiveName())),
    "导出弹窗文字应等于当前方案编码")
  sim:advance(0.05)
  assert(box:HasFocus(), "导出编码框应获得键盘焦点")
  sim:pressEscape()
  assert(not C.frame:IsShown(), "Esc 应关闭配置窗口")
end)
