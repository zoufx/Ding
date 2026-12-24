-- 编辑模式「撤销变更」按钮与阶段/保存/撤销语义：改造前后差分对比场景。
--
-- 只包含“改造后必须完全不变”的动作与观察；吸附、坐标取整、Alt 步长等 20 版有意变化不在这里断言。
-- 运行方式见 docs/ref/技术事实-K-自动测试.md / tools/sim-compare.py。
-- 已知边界：drag 用 SetPoint 模拟原生拖动路径；sim 的 StartMoving 仍是空操作，StopMovingOrSizing 只处理 StartSizing。

local H = dofile("_sim/helpers/editmode.lua")

local function isUndoEnabled(sim)
  local b = H.buttonByText(sim, "撤销变更")
  return b and b:IsEnabled() or false
end

local function expectUndo(sim, expected, label)
  assert(isUndoEnabled(sim) == expected, label .. ": 撤销变更按钮灰/亮不对（期望 " .. tostring(expected) .. "）")
end

local function savedPos(sim, id, layout)
  local rec = sim.G.DingCharacterDB.areaLayout[layout or "test"][id]
  return rec and rec.position
end

local function expectPos(sim, id, x, y, label)
  local got = H.proxyPos(sim, id)
  local want = H.serialize({ point = "CENTER", x = x, y = y })
  assert(got == want, label .. ": 代理位置不对 got=" .. got .. " want=" .. want)
end

scenario("undo equivalence: 编辑模式撤销按钮与保存/撤销语义", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  local trace = H.newTrace("editmode-undo-equivalence")
  local function snap(label) H.record(trace, sim, label) end

  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)
  snap("boot")

  H.enter(sim)
  snap("enter")
  assert(H.lib(sim):IsInEditMode(), "LibEditMode 未进入编辑模式")

  H.select(sim, "area_1")
  snap("select area_1")
  expectUndo(sim, false, "刚选中")
  assert(savedPos(sim, "area_1").x == 321, "夹具位置应未变")

  H.key(sim, "RIGHT")
  snap("key RIGHT")
  expectUndo(sim, true, "方向键移动后")
  expectPos(sim, "area_1", 322, -45, "key RIGHT")
  assert(savedPos(sim, "area_1").x == 321, "暂存不应改存档")

  H.key(sim, "LEFT")
  snap("key LEFT back to saved pos")
  expectUndo(sim, true, "拖回原位仍亮")
  expectPos(sim, "area_1", 321, -45, "key LEFT")

  H.key(sim, "RIGHT", { shift = true })
  snap("key SHIFT+RIGHT")
  expectUndo(sim, true, "Shift 移动后")
  assert(savedPos(sim, "area_1").x == 321, "Shift 暂存不应改存档")
  H.key(sim, "LEFT", { shift = true })
  snap("key SHIFT+LEFT back")

  H.drag(sim, "area_1", 360, -30)
  snap("drag to 360,-30")
  expectUndo(sim, true, "拖动后")
  assert(savedPos(sim, "area_1").x == 321, "拖动暂存不应改存档")

  H.clickUndo(sim)
  snap("undo click -> saved")
  expectUndo(sim, false, "单区域撤销后")
  expectPos(sim, "area_1", 321, -45, "undo click")
  assert(#H.ns(sim).EditMode.staged == 0, "撤销后 staged 应清空")
  assert(G.EditModeManagerFrame:HasActiveChanges() == false, "撤销后原生标志应熄灭")

  H.applySetting(sim, "对齐方式", "right")
  snap("setting align=right")
  expectUndo(sim, true, "改对齐后")
  assert(G.DingCharacterDB.areaLayout.test.area_1.align == "center", "改设置暂存不应改存档")

  H.applySetting(sim, "图标尺寸", 60)
  snap("setting iconSize=60")
  H.applySetting(sim, "图标间距", 8)
  snap("setting spacing=8")
  H.applySetting(sim, "图标限制", 4)
  snap("setting maxCount=4")
  expectUndo(sim, true, "改四项设置后")
  assert(G.DingCharacterDB.areaLayout.test.area_1.maxCount == 2, "改 maxCount 暂存不应改存档")

  H.clickUndo(sim)
  snap("undo click -> settings restored")
  expectUndo(sim, false, "撤销设置后")
  local rec = G.DingCharacterDB.areaLayout.test.area_1
  assert(rec.align == "center" and rec.maxCount == 2 and rec.iconSize == nil and rec.spacing == nil,
    "单区域撤销应回滚四项设置为已保存值")

  -- 位置 + 设置混合暂存，一次撤销全部回滚
  H.key(sim, "RIGHT")
  H.applySetting(sim, "对齐方式", "right")
  snap("key RIGHT + align=right")
  H.clickUndo(sim)
  snap("undo mixed staged")
  expectUndo(sim, false, "混合暂存撤销后")
  expectPos(sim, "area_1", 321, -45, "undo mixed")
  assert(G.DingCharacterDB.areaLayout.test.area_1.align == "center", "混合撤销后对齐应回已保存")

  -- 库自带「重置位置」→ 暂存默认位置，也应点亮撤销；撤销回已保存位置
  H.clickResetPosition(sim)
  snap("reset position -> default")
  expectUndo(sim, true, "重置位置后")
  expectPos(sim, "area_1", 0, 0, "reset position")
  H.clickUndo(sim)
  snap("undo reset position")
  expectUndo(sim, false, "撤销重置位置后")
  expectPos(sim, "area_1", 321, -45, "undo reset position")

  -- 保存：staged 进存档，按钮熄灭
  H.key(sim, "RIGHT")
  snap("key RIGHT before save")
  H.clickSave(sim)
  snap("native save click")
  expectUndo(sim, false, "保存后")
  assert(savedPos(sim, "area_1").x == 322, "保存应提交位置到存档")
  assert(#H.ns(sim).EditMode.staged == 0, "保存后 staged 应清空")
  assert(G.EditModeManagerFrame:HasActiveChanges() == false, "保存后原生标志应熄灭")

  H.drag(sim, "area_1", 360, 10)
  snap("drag after save")
  expectUndo(sim, true, "保存后再拖")
  H.clickUndo(sim)
  snap("undo -> new saved pos")
  expectUndo(sim, false, "撤销回刚保存位置后")
  expectPos(sim, "area_1", 322, -45, "undo returns to saved 322")

  -- 原生「撤销所有变更」
  H.key(sim, "RIGHT")
  snap("key RIGHT before revert all")
  H.clickRevertAll(sim)
  snap("native revert all click")
  expectUndo(sim, false, "撤销所有变更后")
  expectPos(sim, "area_1", 322, -45, "revert all")
  assert(G.DingCharacterDB.areaLayout.test.area_1.position.x == 322, "撤销所有变更不应改存档")

  -- 切区域：每个区域的撤销状态互不串
  H.select(sim, "area_2")
  snap("select area_2")
  expectUndo(sim, false, "切到 area_2 时")
  H.select(sim, "area_1")
  H.key(sim, "UP")
  snap("area_1 key UP")
  expectUndo(sim, true, "area_1 有暂存")
  H.select(sim, "area_2")
  snap("switch to area_2 while area_1 staged")
  expectUndo(sim, false, "area_2 仍无暂存")
  H.select(sim, "area_1")
  snap("reselect area_1")
  expectUndo(sim, true, "area_1 暂存仍在")

  -- 退出未保存：回滚到已保存位置；staged 清空，重进后按钮灰
  H.exit(sim)
  snap("exit unsaved")
  assert(not H.dialog(sim):IsShown(), "退出后设置框应隐藏")
  expectPos(sim, "area_1", 322, -45, "exit unsaved")
  assert(#H.ns(sim).EditMode.staged == 0, "退出后 staged 应清空")
  assert(G.DingCharacterDB.areaLayout.test.area_1.position.x == 322, "退出未保存不应改存档")

  H.enter(sim)
  snap("re-enter")
  H.select(sim, "area_1")
  snap("re-enter select area_1")
  expectUndo(sim, false, "重进选中")

  -- 保存设置同样走提交
  H.applySetting(sim, "对齐方式", "right")
  snap("re-enter align=right")
  expectUndo(sim, true, "重进改设置")
  H.clickSave(sim)
  snap("save align=right")
  expectUndo(sim, false, "保存设置后")
  assert(G.DingCharacterDB.areaLayout.test.area_1.align == "right", "保存应提交对齐设置")

  H.writeTrace(trace, TRACE_FILE)
  print("  trace lines: " .. #trace.lines .. (TRACE_FILE and (" -> " .. TRACE_FILE) or ""))
end)
