scenario("smoke: Ding 在 71542 UI 上加载", {}, function(sim)
  -- 夹具是潜行者技能；sim 默认玩家是战士，不改职业就查不到技能池。
  sim.world.player.classFile = "ROGUE"
  sim.world.player.classID = 4
  sim.world.player.className = "Rogue"
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  local G = sim.G
  assert(sim.flavor == "forever", "forever_sim 的默认 flavor 应是 Forever")
  assert(G.DingCharacterDB and #G.DingCharacterDB.areas == 4, "角色区域数据未加载")
  assert(G.DingEdit_area_1 and G.DingEdit_area_4, "编辑模式代理没有创建")

  -- 已知边界：forever_sim 没有 AuraContainer 自定义控件类型，Ding 会在自己的 errorLog
  -- 记下这条（不是 Lua 未捕获错误，sim.errors 不记）。上游补上这个话题后删掉这段断言。
  local sawBoundary = false
  for _, entry in ipairs(G.DingDB.errorLog or {}) do
    if tostring(entry.msg):find("AuraContainer", 1, true) then
      sawBoundary = true
    else
      error("unexpected Ding error: " .. tostring(entry.kind) .. "/" .. tostring(entry.rule) .. ": " .. tostring(entry.msg))
    end
  end
  assert(sawBoundary, "expected the AuraContainer missing-widget boundary in DingDB.errorLog")
  print("  boundary: AuraContainer 未建模；track/target 的客户端容器不创建")
end)
