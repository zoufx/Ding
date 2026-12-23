-- 技能池分组顺序：API 天赋组信息/点数由测试桩提供（70425 forever_sim 不模拟真实天赋提交），
-- 验证 Ding 的统计、排序、缓存与事件触发逻辑；不代表当前客户端真实返回值或事件投递。

local H = dofile("_sim/helpers/editmode.lua")

scenario("skill pool order: 天赋组点数排序与事件触发", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  H.prepareRogue(sim)

  local groupNodes = {
    { groupID = 11580, displayName = "奇袭", orderIndex = 0, nodes = { 105721, 105742 } },
    { groupID = 11573, displayName = "战斗", orderIndex = 1, nodes = { 105708, 105719 } },
    { groupID = 11572, displayName = "敏锐", orderIndex = 2, nodes = { 105750, 105751 } },
  }
  local nodeIDs, nodeGroups, ranks = {}, {}, {}
  for _, def in ipairs(groupNodes) do
    for _, nodeID in ipairs(def.nodes) do
      nodeIDs[#nodeIDs + 1] = nodeID
      nodeGroups[nodeID] = { def.groupID, 12700 + def.groupID }
      ranks[nodeID] = 0
    end
  end
  table.sort(nodeIDs)

  local function setGroupPoints(groupID, points)
    for _, def in ipairs(groupNodes) do
      if def.groupID == groupID then
        for _, nodeID in ipairs(def.nodes) do ranks[nodeID] = 0 end
        ranks[def.nodes[1]] = points
        return
      end
    end
    error("unknown group " .. tostring(groupID))
  end

  sim.impl["C_ClassTalents.GetActiveConfigID"] = function() return 1240266 end
  sim.impl["C_Traits.GetConfigInfo"] = function(configID)
    if configID == 1240266 then
      return { ID = configID, name = "潜行者", treeIDs = { 1111 } }
    end
  end
  sim.impl["C_Traits.GetGroupDisplayInfoByTreeID"] = function(treeID)
    if treeID ~= 1111 then return nil end
    local infos = {}
    for i, def in ipairs(groupNodes) do
      infos[i] = {
        groupID = def.groupID,
        treeID = 1111,
        skillLineID = 0,
        orderIndex = def.orderIndex,
        displayName = def.displayName,
        icon = 0,
      }
    end
    return infos
  end
  sim.impl["C_Traits.GetTreeNodes"] = function(treeID)
    if treeID == 1111 then return nodeIDs end
  end
  sim.impl["C_Traits.GetNodeInfo"] = function(configID, nodeID)
    if configID == 1240266 then
      return { ranksPurchased = ranks[nodeID] or 0, groupIDs = nodeGroups[nodeID] }
    end
  end

  setGroupPoints(11573, 16)
  setGroupPoints(11572, 31)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)
  sim:advance(0.05)

  local ns = H.ns(sim)
  local C = ns.Config
  local ui = C.ui
  assert(C.Open(), "配置窗口未打开")
  local function expectOrder(label, want)
    local actual = table.concat(ui.poolGroupOrder or {}, ",")
    assert(actual == want, label .. "；实际=" .. actual .. "，期望=" .. want)
  end

  expectOrder("进入世界后按 通用→敏锐→战斗→奇袭", "general,11572,11573,11580")
  local function headerText(groupID)
    local header = ui.poolHeaders[groupID]
    local region = header.GetTitleRegion and header:GetTitleRegion() or header
    return region:GetText()
  end
  assert(headerText(11580) == "奇袭", "奇袭标题应来自 API displayName")
  assert(headerText(11573) == "战斗", "战斗标题应来自 API displayName")
  assert(headerText(11572) == "敏锐", "敏锐标题应来自 API displayName")
  assert(headerText("general") == "通用", "通用组应固定第一并显示通用")

  setGroupPoints(11572, 0)
  setGroupPoints(11580, 10)
  setGroupPoints(11573, 20)
  sim.events.fire("TRAIT_CONFIG_UPDATED")
  sim.events.fire("ACTIVE_COMBAT_CONFIG_CHANGED")
  sim.events.fire("SPELLS_CHANGED")
  sim:advance(0.05)
  expectOrder("其他天赋/技能事件不重算，仍用旧缓存", "general,11572,11573,11580")

  sim.events.fire("PLAYER_TALENT_UPDATE")
  sim:advance(0.05)
  expectOrder("PLAYER_TALENT_UPDATE 后按新点数排序 通用→战斗→奇袭→敏锐", "general,11573,11580,11572")

  setGroupPoints(11572, 10)
  setGroupPoints(11580, 10)
  setGroupPoints(11573, 10)
  sim.events.fire("PLAYER_TALENT_UPDATE")
  sim:advance(0.05)
  expectOrder("同分时按 API orderIndex 排序 通用→奇袭→战斗→敏锐", "general,11580,11573,11572")

  C.Close()
  setGroupPoints(11572, 31)
  setGroupPoints(11580, 0)
  setGroupPoints(11573, 0)
  sim.events.fire("PLAYER_TALENT_UPDATE")
  sim:advance(0.05)
  assert(C.Open(), "配置窗口重开失败")
  expectOrder("窗口关闭时只更新缓存，重开显示新顺序 通用→敏锐→奇袭→战斗", "general,11572,11580,11573")
  C.Close()

  print("  boundary: 70425 API/事件/C_Traits 均由测试桩提供；不是当前客户端实测")
end)
