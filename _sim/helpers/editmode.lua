-- 编辑模式无头场景公用驱动（仅测试侧，不进入插件）。
--
-- 边界（沿用 docs/ref/技术事实-K-自动测试.md）：
-- * forever_sim 的 C_EditMode 是空桩，这里只回填场景用到的最小状态；
-- * Blizzard_ActionBar 是打开 EditModeManagerFrame 的必要 UI（有已知基线噪声）；
-- * 本驱动直接调 LibEditMode 挂在 EditModeManagerFrame.OnShow/OnHide 上的回调进入/退出
--   编辑模式，绕开原生 EditModeManagerFrame:EnterEditMode 里依赖未加载 UI 的设置流程。
--   这正是 LibEditMode 用来驱动 Ding 的那两个入口；EMF.editModeActive/shown 同步模拟。

local H = {}

function H.copy(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, x in pairs(v) do out[H.copy(k, seen)] = H.copy(x, seen) end
  return out
end

function H.lib(sim)
  return sim.G.LibStub("LibEditMode")
end

local function nsFromUpvalues(fn)
  if type(fn) ~= "function" then return nil end
  for i = 1, 24 do
    local name, value = debug.getupvalue(fn, i)
    if not name then break end
    if type(value) == "table" and value.EditMode and value.InitEditMode then return value end
  end
end

function H.ns(sim)
  if sim._dingNs then return sim._dingNs end
  local lib = H.lib(sim)
  local G = sim.G
  for _, area in ipairs(G.DingCharacterDB.areas) do
    local proxy = G["DingEdit_" .. area.id]
    local ns = proxy and nsFromUpvalues(lib.frameCallbacks[proxy])
    if ns then sim._dingNs = ns; return ns end
  end
  for _, list in ipairs({ lib.anonCallbacksEnter, lib.anonCallbacksExit, lib.anonCallbacksLayout,
                          lib.anonCallbacksRename, lib.anonCallbacksDelete }) do
    for _, fn in ipairs(list or {}) do
      local ns = nsFromUpvalues(fn)
      if ns then sim._dingNs = ns; return ns end
    end
  end
  error("cannot reach Ding namespace through LibEditMode callbacks")
end

function H.prepareRogue(sim)
  sim.world.player.classFile = "ROGUE"
  sim.world.player.classID = 4
  sim.world.player.className = "Rogue"
end

-- 登录前加载 Blizzard_ActionBar（见场景 options），登录后调用。
-- 回填 C_EditMode.GetLayouts/SaveLayouts/IsValidLayoutName，并让真实 EMF:UpdateLayoutInfo 吃进首份布局。
function H.installLayoutModel(sim, opts)
  opts = opts or {}
  local G = sim.G
  local EMF = G.EditModeManagerFrame
  local presets = G.EditModePresetLayoutManager:GetCopyOfPresetLayouts()
  local layouts = opts.layouts or {
    { layoutName = "test", layoutType = G.Enum.EditModeLayoutType.Character, systems = {} },
  }
  local state = {
    layouts = H.copy(layouts),
    activeLayout = #presets + (opts.active or 1),
  }
  sim._editState = state
  sim._presetCount = #presets
  sim.impl["C_EditMode.GetLayouts"] = function() return H.copy(state) end
  sim.impl["C_EditMode.IsValidLayoutName"] = function(name)
    return type(name) == "string" and name ~= ""
  end
  sim.impl["C_EditMode.SaveLayouts"] = function(layoutInfo)
    local saved = {}
    for _, layout in ipairs(layoutInfo.layouts or {}) do
      if layout.layoutType ~= G.Enum.EditModeLayoutType.Preset then
        saved[#saved + 1] = H.copy(layout)
      end
    end
    state.layouts = saved
  end
  EMF:UpdateLayoutInfo(H.copy(state))
  sim.events.fire("EDIT_MODE_LAYOUTS_UPDATED", H.copy(state))
  EMF:CreateLayoutTbls()
  sim:advance(0.05)
  return state
end

-- 只跑 LibEditMode 的 OnShow/OnHide hook，绕过原生 EnterEditMode 依赖的未加载 UI。
function H.enter(sim)
  local EMF = sim.G.EditModeManagerFrame
  local st = sim.widgets.state[EMF]
  EMF.editModeActive = true
  st.shown = true
  for _, hook in ipairs((st.hooks and st.hooks.OnShow) or {}) do hook(EMF) end
  sim:advance(0.2)
end

function H.exit(sim)
  local EMF = sim.G.EditModeManagerFrame
  local st = sim.widgets.state[EMF]
  EMF.editModeActive = false
  st.shown = false
  for _, hook in ipairs((st.hooks and st.hooks.OnHide) or {}) do hook(EMF) end
  sim:advance(0.2)
end

function H.proxy(sim, id)
  return sim.G["DingEdit_" .. id]
end

function H.select(sim, id)
  local lib = H.lib(sim)
  local proxy = H.proxy(sim, id)
  local sel = assert(lib.frameSelections[proxy], "no selection for " .. tostring(id))
  sim:input(function() sim.widgets.dispatch(sel, "OnMouseDown", "LeftButton") end)
  sim:advance(0.05)
  return sel
end

function H.currentSelection(sim)
  local d = H.lib(sim).internal.dialog
  return d and d.selection
end

-- 真实走库的键盘路径：选中帧的 OnKeyDown → Ding.ForwardKeyboard → coords.OnKeyDown → 库移动。
function H.key(sim, key, mods)
  local sel = assert(H.currentSelection(sim), "no selected Ding area")
  mods = mods or {}
  local oldShift, oldAlt, oldCtrl = sim.modifiers.shift, sim.modifiers.alt, sim.modifiers.ctrl
  sim.modifiers.shift = mods.shift or nil
  sim.modifiers.alt = mods.alt or nil
  sim.modifiers.ctrl = mods.ctrl or nil
  sim.widgets.dispatch(sel, "OnKeyDown", key)
  sim.modifiers.shift, sim.modifiers.alt, sim.modifiers.ctrl = oldShift, oldAlt, oldCtrl
  sim:advance(0.05)
end

-- 近似拖动：库的 OnDragStart/OnDragStop 是真实源码；sim 的 StartMoving 是空操作（StopMovingOrSizing 只处理 StartSizing），
-- 所以这里把它们之间“光标把框带到新位置”用 SetPoint 表达，停止时由库自己 normalize + 回调。
function H.drag(sim, id, x, y)
  local lib = H.lib(sim)
  local proxy = H.proxy(sim, id)
  local sel = assert(lib.frameSelections[proxy], "no selection for " .. tostring(id))
  sim:input(function() sim.widgets.dispatch(sel, "OnDragStart", "LeftButton") end)
  proxy:ClearAllPoints()
  proxy:SetPoint("CENTER", sim.G.UIParent, "CENTER", x, y)
  sim:input(function() sim.widgets.dispatch(sel, "OnDragStop", "LeftButton") end)
  sim:advance(0.05)
end

function H.dialog(sim)
  local lib = H.lib(sim)
  return lib.internal and lib.internal.dialog
end

function H.buttonById(d)
  local found = {}
  if not d:IsShown() then return found end
  for _, c in ipairs({ d.Buttons:GetChildren() }) do
    if c:IsShown() and c.layoutIndex then found[c.layoutIndex] = c end
  end
  return found
end

function H.buttonByText(sim, text)
  local d = assert(H.dialog(sim), "no dialog")
  if not d:IsShown() then return nil end
  for _, c in ipairs({ d.Buttons:GetChildren() }) do
    if c:IsShown() and c.Text and c.Text:GetText() == text then return c end
  end
end

function H.clickUndo(sim)
  local b = assert(H.buttonByText(sim, "撤销变更"), "undo button not shown")
  sim:click(b)
  sim:advance(0.05)
end

function H.clickResetPosition(sim)
  local d = assert(H.dialog(sim), "no dialog")
  local byIndex = H.buttonById(d)
  local b = byIndex[2]
  assert(b, "reset position button not shown")
  sim:click(b)
  sim:advance(0.05)
end

function H.settings(sim)
  local d = assert(H.dialog(sim), "no dialog")
  local sel = assert(d.selection, "no selected area")
  return assert(H.lib(sim).frameSettings[sel.parent], "no frame settings"), sel.parent
end

function H.applySetting(sim, name, value)
  local list = H.settings(sim)
  for _, s in ipairs(list) do
    if s.name == name then
      s.set(H.lib(sim):GetActiveLayoutName(), value, false)
      sim:advance(0.05)
      return s
    end
  end
  error("unknown Ding setting: " .. tostring(name))
end

function H.clickSave(sim)
  sim:click(sim.G.EditModeManagerFrame.SaveChangesButton)
  sim:advance(0.05)
end

function H.clickRevertAll(sim)
  sim:click(sim.G.EditModeManagerFrame.RevertAllChangesButton)
  sim:advance(0.05)
end

function H.num(v)
  if v ~= v then return "nan" end
  if v == math.huge then return "inf" end
  if v == -math.huge then return "-inf" end
  if type(v) == "number" then
    local rounded = math.floor(v + 0.5)
    if math.abs(v - rounded) < 1e-9 then return string.format("%d", rounded) end
  end
  return string.format("%.9g", v)
end

local function sortedKeys(t)
  local keys = {}
  for k in pairs(t) do
    if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end
  end
  table.sort(keys, function(a, b)
    if type(a) == type(b) then return tostring(a) < tostring(b) end
    return type(a) < type(b)
  end)
  return keys
end

function H.serialize(v)
  local tv = type(v)
  if tv == "number" then return H.num(v)
  elseif tv == "string" then return string.format("%q", v)
  elseif tv == "boolean" or tv == "nil" then return tostring(v)
  elseif tv == "table" then
    local parts = {}
    for _, k in ipairs(sortedKeys(v)) do
      local x = v[k]
      local tx = type(x)
      if tx ~= "function" and tx ~= "userdata" and tx ~= "thread" then
        parts[#parts + 1] = tostring(k) .. "=" .. H.serialize(x)
      end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "<" .. tv .. ">"
end

function H.proxyPos(sim, id)
  local proxy = H.proxy(sim, id)
  if not proxy then return "nil" end
  local point, _, _, x, y = proxy:GetPoint(1)
  return H.serialize({ point = point, x = x, y = y })
end

-- 改造前后差分对比用的“可观察状态”：只放玩家/存档/界面能看到的结果，不放实现细节。
function H.snapshot(sim)
  local G, lib, ns = sim.G, H.lib(sim), H.ns(sim)
  local E = ns.EditMode
  local EMF = G.EditModeManagerFrame
  local d = H.dialog(sim)
  local fields = {}
  local function add(k, v) fields[#fields + 1] = k .. "=" .. tostring(v) end

  add("editing", lib:IsInEditMode())
  add("currentLayout", E.currentLayout)
  add("dirty", E.dirty)
  add("staged", H.serialize(E.staged))
  add("saved", H.serialize(G.DingCharacterDB.areaLayout))
  add("dialogShown", d and d:IsShown() or false)
  local selected
  if d and d.selection then
    for id, proxy in pairs(E.proxies) do
      if proxy == d.selection.parent then selected = id; break end
    end
  end
  add("selected", selected or "-")

  local buttons = {}
  if d and d:IsShown() and d.Buttons then
    for _, c in ipairs({ d.Buttons:GetChildren() }) do
      if c:IsShown() then
        buttons[#buttons + 1] = {
          index = c.layoutIndex or -1,
          text = c.Text and c.Text:GetText() or "",
          enabled = c:IsEnabled() and true or false,
        }
      end
    end
  end
  table.sort(buttons, function(a, b)
    if a.index == b.index then return tostring(a.text) < tostring(b.text) end
    return a.index < b.index
  end)
  local bparts = {}
  for _, b in ipairs(buttons) do
    bparts[#bparts + 1] = string.format("%s:%s:%s", tostring(b.index), tostring(b.text), tostring(b.enabled))
  end
  add("buttons", table.concat(bparts, "|"))

  local ids = {}
  for id in pairs(E.proxies) do ids[#ids + 1] = id end
  table.sort(ids)
  local pparts = {}
  for _, id in ipairs(ids) do pparts[#pparts + 1] = id .. ":" .. H.proxyPos(sim, id) end
  add("proxies", table.concat(pparts, "|"))

  add("nativeActive", EMF.HasActiveChanges and EMF:HasActiveChanges() or false)
  add("nativeSaveEnabled", EMF.SaveChangesButton and EMF.SaveChangesButton:IsEnabled() or false)
  add("nativeRevertEnabled", EMF.RevertAllChangesButton and EMF.RevertAllChangesButton:IsEnabled() or false)
  return table.concat(fields, " ")
end

function H.newTrace(name)
  return { name = name, lines = {} }
end

function H.record(trace, sim, label)
  trace.lines[#trace.lines + 1] = label .. " => " .. H.snapshot(sim)
end

function H.writeTrace(trace, path)
  if not path then return end
  local f = assert(io.open(path, "w"), "cannot open trace file: " .. tostring(path))
  f:write("scenario=", trace.name, "\n")
  for _, line in ipairs(trace.lines) do f:write(line, "\n") end
  f:close()
end

return H
