-- 跑真实 EditModeManagerFrame:MakeNewLayout + LibEditMode 回调 + Ding 钩子。
-- C_EditMode 是 C++ 状态：场景用一小层状态模型回填 GetLayouts/SaveLayouts/OnLayoutAdded。
scenario("editmode: 原生新建布局复制 Ding 布局", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local H = dofile("_sim/helpers/editmode.lua")
  local G = sim.G
  local EMF = G.EditModeManagerFrame
  local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
  end

  -- 夹具是潜行者技能；sim 默认玩家是战士，不改职业就查不到技能池。
  sim.world.player.classFile = "ROGUE"
  sim.world.player.classID = 4
  sim.world.player.className = "Rogue"
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  local presets = G.EditModePresetLayoutManager:GetCopyOfPresetLayouts()
  local state = {
    layouts = { { layoutName = "test", layoutType = G.Enum.EditModeLayoutType.Character, systems = {} } },
    activeLayout = #presets + 1,
  }
  sim.impl["C_EditMode.GetLayouts"] = function() return copy(state) end
  sim.impl["C_EditMode.IsValidLayoutName"] = function(name)
    return type(name) == "string" and name ~= ""
  end

  -- 让真实的 UpdateLayoutInfo 与 LibEditMode 看到首份布局状态。
  EMF:UpdateLayoutInfo(copy(state))
  sim.events.fire("EDIT_MODE_LAYOUTS_UPDATED", copy(state))
  EMF:CreateLayoutTbls()
  EMF:ShowNewLayoutDialog(EMF:GetActiveLayoutInfo()) -- 触发 Ding 记来源布局

  sim.impl["C_EditMode.SaveLayouts"] = function(layoutInfo)
    local saved = {}
    for _, layout in ipairs(layoutInfo.layouts) do
      -- EMF 的列表 = 3 个预设 + 存档布局；GetLayouts 只返回存档布局。
      if layout.layoutType ~= G.Enum.EditModeLayoutType.Preset then saved[#saved + 1] = copy(layout) end
    end
    state.layouts = saved
  end
  sim.impl["C_EditMode.OnLayoutAdded"] = function(index, activate)
    if activate then state.activeLayout = index end
    sim.events.fire("EDIT_MODE_LAYOUTS_UPDATED", copy(state))
  end

  -- 真实原生入口：新建（非导入）时 Ding 应把当前布局的 Ding 数据复制到新布局。
  local newInfo = copy(EMF:GetActiveLayoutInfo())
  EMF:MakeNewLayout(newInfo, G.Enum.EditModeLayoutType.Character, "Testing", false)

  assert(#state.layouts == 2 and state.layouts[2].layoutName == "Testing", "原生布局列表没新增")
  assert(state.activeLayout == #presets + 2, "新布局未置为当前")
  local lib = G.LibStub("LibEditMode")
  assert(lib:GetActiveLayoutName() == "Testing", "LibEditMode 活动布局名不对：" .. tostring(lib:GetActiveLayoutName()))

  local layouts = G.DingCharacterDB.areaLayout
  assert(type(layouts.Testing) == "table", "Ding 没为新布局复制数据")
  assert(layouts.Testing ~= layouts.test, "新布局与来源共享根表")
  assert(layouts.Testing.area_1 ~= layouts.test.area_1, "新布局与来源共享区域表")
  assert(layouts.Testing.area_1.position.x == 321 and layouts.Testing.area_1.position.y == -45,
    "新布局没有复制来源位置")
  assert(layouts.Testing.area_1.maxCount == 2 and layouts.test.area_1.maxCount == 2, "新布局/来源 maxCount 不对")
  assert(layouts.Testing.area_2.align == "left", "新布局没有复制其他区域配置")

  -- 编辑态：带未保存改动时原生导入布局，被丢弃的 staged 不能写回旧布局。
  H.enter(sim)
  H.select(sim, "area_1")
  H.key(sim, "RIGHT")
  assert(layouts.Testing.area_1.position.x == 321, "staged 不应直接写存档")
  EMF:MakeNewLayout(copy(EMF:GetActiveLayoutInfo()), G.Enum.EditModeLayoutType.Character, "Imported", true)
  assert(layouts.Testing.area_1.position.x == 321, "导入丢弃的 staged 不应写回旧布局")
  assert(next(H.ns(sim).EditMode.staged) == nil, "导入后 staged 应已清空")
  assert(layouts.Imported == nil, "导入布局不应复制 Ding 数据")
  assert(H.proxyPos(sim, "area_1") == H.serialize({ point = "CENTER", x = 0, y = 0 }),
    "导入布局后编辑态代理应回到默认位置")

  -- 编辑态：普通新建/复制后，代理必须立即使用刚复制好的 Ding 数据。
  local testingSource
  for _, layout in ipairs(EMF:GetLayouts()) do
    if layout.layoutName == "Testing" then testingSource = layout end
  end
  assert(testingSource, "找不到来源布局 Testing")
  EMF:ShowNewLayoutDialog(copy(testingSource))
  EMF:MakeNewLayout(copy(testingSource), G.Enum.EditModeLayoutType.Character, "CopyInEdit", false)
  assert(layouts.CopyInEdit and layouts.CopyInEdit.area_1.position.x == 321, "新布局数据应复制来源")
  assert(H.proxyPos(sim, "area_1") == H.serialize({ point = "CENTER", x = 321, y = -45 }),
    "编辑态新建后代理应立即同步复制数据")

  -- 本次允许的唯一的 Ding 内部错误日志仍是模拟器边界（AuraContainer 未建模）。
  for _, entry in ipairs(G.DingDB.errorLog or {}) do
    if not tostring(entry.msg):find("AuraContainer", 1, true) then
      error("unexpected Ding error: " .. tostring(entry.kind) .. "/" .. tostring(entry.rule) .. ": " .. tostring(entry.msg))
    end
  end
  print("  boundary: C_EditMode 状态由场景回填；EditModeManagerFrame/LibEditMode/Ding 为真实源码")
end)
