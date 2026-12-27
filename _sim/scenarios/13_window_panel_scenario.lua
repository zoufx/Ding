-- 配置窗口接入原生 UIParentPanelManager：左栏排槽、同级并排、center 大窗口关闭、互斥拒绝与关闭提示。
local H = dofile("_sim/helpers/editmode.lua")

scenario("window panel: 配置窗口走原生 UIPanelManager 的左栏排槽与关闭", {}, function(sim)
  local G = sim.G
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  sim:advance(0.05)
  local ns = H.ns(sim)
  local C = ns.Config

  sim:slash("/ding")
  sim:advance(0.05)
  local f = C.frame
  assert(f and f:IsShown(), "/ding 应显示配置窗口")
  local attrs = G.UIPanelWindows["DingConfigFrame"]
  assert(attrs and attrs.area == "left" and attrs.pushable == 1
    and attrs.extraWidth == 62 and attrs.whileDead == 1,
    "DingConfigFrame 的原生 UIPanel 属性不正确")
  local inSpecial = false
  for _, name in ipairs(G.UISpecialFrames) do
    if name == "DingConfigFrame" then inSpecial = true end
  end
  assert(not inSpecial, "DingConfigFrame 不应再依赖 UISpecialFrames 关闭")
  assert(G.GetUIPanel("left") == f, "Ding 打开后应占原生 left 槽")
  local left, bottom, width, height = f:GetRect()
  assert(left == 16 and width == 430 and height == 609,
    "Ding 左栏位置/尺寸不符合原生布局")
  print("  note: native left slot -> left=" .. tostring(left) .. " bottom=" .. tostring(bottom))

  -- 同级左栏窗口（与 CDM 设置同属 left/pushable=1）：并排不重叠。
  local other = G.CreateFrame("Frame", "ProbeLeftPanel", G.UIParent)
  other:SetSize(399, 609)
  other:Hide()
  G.RegisterUIPanel(other, { area = "left", pushable = 1, whileDead = 1 })
  G.ShowUIPanel(other)
  assert(other:IsShown() and f:IsShown(), "同级 pushable 左栏窗口应与 Ding 并排显示")
  assert(G.GetUIPanel("left") == f and G.GetUIPanel("center") == other,
    "排槽顺序不符合原生规则")
  local fl, fb, fw, fh = f:GetRect()
  local ol, ob, ow, oh = other:GetRect()
  assert(fl + fw <= ol, "Ding 与同级左栏窗口发生重叠")
  print("  note: side by side -> ding right=" .. tostring(fl + fw) .. " other left=" .. tostring(ol))

  G.HideUIPanel(other)
  assert(not other:IsShown() and f:IsShown() and G.GetUIPanel("left") == f,
    "关闭同级窗口后 Ding 仍应留在 left")

  -- 打开原生设置大窗口（center）：Ding 被原生自动关闭，预览撤销。
  local notice = {}
  local realNotice = G.UIErrorsFrame.AddExternalWarningMessage
  G.UIErrorsFrame.AddExternalWarningMessage = function(_, message)
    notice[#notice + 1] = message
  end
  G.ShowUIPanel(G.SettingsPanel)
  assert(G.SettingsPanel:IsShown(), "原生设置大窗口没有打开")
  assert(not f:IsShown(), "打开 center 大窗口应自动关闭 Ding")
  assert(G.GetUIPanel("center") == G.SettingsPanel and G.GetUIPanel("left") == nil,
    "center 槽状态不正确")
  assert(ns.EditMode.configPreviewOpen == false, "Ding 被原生关闭后应撤销只读预览")
  -- 设置窗开着时 /ding 应被原生拒绝。
  local opened = C.Open()
  assert(opened == false and not f:IsShown(), "center 独占期间 C.Open 应被原生拒绝")
  G.HideUIPanel(G.SettingsPanel)
  assert(not G.SettingsPanel:IsShown())

  -- 重新打开后，原生隐藏走 OnHide：释放 left 槽并保留已保存提示。
  sim:slash("/ding")
  assert(f:IsShown() and G.GetUIPanel("left") == f, "关闭设置窗后应能重新打开 Ding")
  C.changed = true
  G.HideUIPanel(f)
  assert(not f:IsShown() and G.GetUIPanel("left") == nil, "原生隐藏 Ding 后应释放 left 槽")
  assert(C.changed == false and #notice == 1 and notice[1] == "Ding 配置已保存",
    "原生隐藏 Ding 时 OnHide 仍应处理已保存提示且只提示一次")
  assert(ns.EditMode.configPreviewOpen == false, "隐藏后预览应撤销")
  G.UIErrorsFrame.AddExternalWarningMessage = realNotice

  -- 再次打开，Esc 也应走原生关闭。
  sim:slash("/ding")
  assert(f:IsShown() and G.GetUIPanel("left") == f)
  sim:pressEscape()
  assert(not f:IsShown() and G.GetUIPanel("left") == nil, "Esc 应通过原生关闭 Ding")
  assert(ns.EditMode.configPreviewOpen == false, "Esc 关闭后预览应撤销")
end)
