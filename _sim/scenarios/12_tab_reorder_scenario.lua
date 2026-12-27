-- 区域标签右键菜单与左键拖动排序：在 forever_sim 的真实布局里核对标签几何、落点、
-- 顺序写入、重建与取消；菜单外观和真实输入手感不在本场景覆盖内。

local H = dofile("_sim/helpers/editmode.lua")

local function describe(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
  return table.concat(parts, " | ")
end

scenario("config tabs: 区域标签右键菜单与拖动排序", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  sim:advance(0.05)
  local ns = H.ns(sim)
  local C = assert(ns.Config)
  assert(C.Open() == true, "配置窗口打不开")
  sim:advance(0.05)
  local ui = C.ui
  assert(ui.tabDragMonitor and not ui.tabDragMonitor:IsShown(), "标签拖动监视器初始应隐藏")
  local function plusTop()
    local _, bottom, _, height = ui.plusTab:GetScaledRect()
    return bottom + height
  end
  local restPlusTop = plusTop()
  local function ids()
    local out = {}
    for i, area in ipairs(ns.Areas.List()) do out[i] = area.id end
    return table.concat(out, ",")
  end
  assert(ids() == "area_1,area_2,area_3,area_4", "初始区域顺序不符: " .. ids())
  assert(C.view == "pool" and C.selectedAreaId == nil, "配置窗口初始应停在首页")

  -- 右键：不切页、不报错；菜单本身由离线用例验证结构。
  local tab2 = assert(ui.areaTabs[2])
  assert(type(tab2.customMouseUpHandler) == "function", "区域标签没有自定义鼠标抬起回调")
  tab2.customMouseUpHandler(tab2, "RightButton", true)
  sim:advance(0.05)
  assert(C.view == "pool" and C.selectedAreaId == nil, "右键区域标签不应切换当前页")

  -- 拖动：从第一个区域标签拖到第三槽。
  local firstTab = ui.areaTabs[1]
  local sx, sy = firstTab:GetCenter()
  local slotY = {}
  for i, tab in ipairs(ui.areaTabs) do
    local _, y = tab:GetCenter()
    slotY[i] = y
  end
  sim.mouseX, sim.mouseY = sx, sy
  local dragStart = assert(firstTab:GetScript("OnDragStart"), "区域标签没有 OnDragStart")
  sim:input(function() dragStart(firstTab) end)
  assert(C.tabDrag and C.tabDrag.phase == "dragging", "OnDragStart 没有进入拖动状态")
  assert(C.tabDrag.sourceId == "area_1" and C.tabDrag.pos == 1, "拖动源/初始落点不对")
  assert(ui.tabDragMonitor:IsShown(), "开始拖动后监视器应显示")
  assert(math.abs(plusTop() - restPlusTop) < 0.5,
    describe("拖动开始时＋标签被缩放后的锚点偏移抬高", plusTop(), restPlusTop))

  sim.mouseX, sim.mouseY = sx, slotY[3]
  sim:advance(0.05)
  assert(C.tabDrag and C.tabDrag.pos == 3,
    describe("移动到第三槽后 pos 不对", C.tabDrag and C.tabDrag.pos, "startY", sy, "targetY", slotY[3],
      "cursorY", sim.mouseY, "frameTop", C.frame:GetTop(), "grabOffset", C.tabDrag and C.tabDrag.grabOffset))
  assert(ids() == "area_1,area_2,area_3,area_4", "拖动中不应提前改数据顺序")
  sim:advance(0.2)
  local movedTab2 = ui.areaTabs[2]
  local _, settledY = movedTab2:GetCenter()
  assert(math.abs(settledY - slotY[1]) < 1.5,
    describe("让位后的第二个标签未到第一槽", settledY, slotY[1]))
  assert(math.abs(plusTop() - restPlusTop) < 0.5,
    describe("让位后＋标签位置不对", plusTop(), restPlusTop))

  local dragStop = assert(firstTab:GetScript("OnDragStop"), "区域标签没有 OnDragStop")
  sim:input(function() dragStop(firstTab) end)
  assert(C.tabDrag and C.tabDrag.phase == "settle" and C.tabDrag.result == "commit", "松手未进入提交落位")
  sim:advance(0.3)
  assert(C.tabDrag == nil, "落位完成后拖动状态未清空")
  assert(not ui.tabDragMonitor:IsShown(), "落位完成后监视器未隐藏")
  assert(ids() == "area_2,area_3,area_1,area_4", "拖动后区域顺序不对: " .. ids())
  assert(#ui.areaTabs == 4 and ui.areaTabs[1]._areaId == "area_2" and ui.areaTabs[3]._areaId == "area_1",
    "拖动后标签重建顺序不对")
  assert(C.view == "pool" and C.selectedAreaId == nil, "拖动后不应切页")
  assert(math.abs(plusTop() - restPlusTop) < 0.5,
    describe("提交重建后＋标签位置不对", plusTop(), restPlusTop))

  -- 拖到标签列外松手：取消，不写数据。
  local tabNow2 = ui.areaTabs[1]
  local cx, cy = tabNow2:GetCenter()
  local _, slot4Y = ui.areaTabs[4]:GetCenter()
  sim.mouseX, sim.mouseY = cx, cy
  tabNow2:GetScript("OnDragStart")(tabNow2)
  assert(C.tabDrag and C.tabDrag.phase == "dragging", "第二次拖动未开始")
  sim.mouseX, sim.mouseY = ui.homeTab:GetLeft() - 200, slot4Y
  sim:advance(0.05)
  tabNow2:GetScript("OnDragStop")(tabNow2)
  assert(C.tabDrag and C.tabDrag.phase == "settle" and C.tabDrag.result == "cancel", "移出标签列松手未按取消处理")
  sim:advance(0.3)
  assert(C.tabDrag == nil, "取消落位后状态未清空")
  assert(ids() == "area_2,area_3,area_1,area_4", "取消后不应改顺序: " .. ids())
  assert(not ui.tabDragMonitor:IsShown(), "取消后监视器未隐藏")
  assert(math.abs(plusTop() - restPlusTop) < 0.5,
    describe("取消重建后＋标签位置不对", plusTop(), restPlusTop))
end)
