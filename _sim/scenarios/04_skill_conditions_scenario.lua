-- 死亡印记 / 绞喉的可测逻辑：条件分支、可见列表、连击点事件过滤。
--
-- 边界：固定 pin 的 forever_sim 不给 C_Spell 真实数据，且它在 sim.inCombat 时会把冷却 API
-- 的整个返回表包成 secret（与当前客户端部分字段可读的行为不同）。因此这里用测试桩提供
-- UnitPower / C_Spell / CDM / 目标状态；用 UnitAffectingCombat 桩表达 Ding 看到的战斗状态，
-- 保持 sim.inCombat=false 让这些测试输入可读。这验证的是 Ding 的逻辑，不是当前客户端的
-- 实际返回值、事件载荷或机密性。

local H = dofile("_sim/helpers/editmode.lua")

scenario("skills: 刺击/死亡印记/绞喉/割裂/切割条件及连击点事件过滤", {}, function(sim)
  local G = sim.G
  H.prepareRogue(sim)

  local learned = { [1329549] = true, [1316709] = true, [11289] = true, [11275] = true, [5171] = true, [14183] = true, [14278] = true,
    [13877] = true, [13750] = true, [5277] = true, [2983] = true }
  G.IsSpellKnown = function(id) return learned[id] == true end

  local inCombat = false
  local comboPoints = 0
  local comboPointsSecret = false
  local cooldownActive = {}
  local usable = { [1329549] = true, [11289] = true, [11275] = true, [1316709] = true, [5171] = true, [14183] = true, [14278] = true }
  local noPower = {}
  local onGCD = {}
  local traitRanks = { [105750] = 0 }

  local garroteFrame = {
    cooldownID = 200242,
    cooldownInfo = { spellID = 11289, linkedSpellIDs = { 703, 8631, 8632, 8633, 11289, 11290 } },
    isActive = false,
    auraDataUnit = nil,
  }
  local ruptureFrame = {
    cooldownID = 200247,
    cooldownInfo = { spellID = 11275, linkedSpellIDs = { 1943, 8639, 8640, 11273, 11274, 11275 } },
    isActive = false,
    auraDataUnit = nil,
  }
  local sliceFrame = {
    cooldownID = 200249,
    cooldownInfo = { spellID = 6774, linkedSpellIDs = { 5171, 6774 } },
    isActive = false,
    auraDataUnit = nil,
  }
  local function setFrameActive(frame, active, unit)
    frame.isActive = active and true or false
    frame.auraDataUnit = active and (unit or "target") or nil
  end
  local garrotePool = { items = { garroteFrame, ruptureFrame, sliceFrame } }
  local targetClassification, targetIsBoss, targetLevel = "normal", false, 60
  local inGroup, inRaid = false, false
  G.BuffBarCooldownViewer = {
    itemFramePool = {
      EnumerateActive = function()
        local i = 0
        return function()
          i = i + 1
          return garrotePool.items[i]
        end
      end,
    },
  }

  sim.world.units.target = {
    name = "训练假人",
    guid = "Creature-0-0000-0000-00001",
    level = 60,
    friendly = false,
    dead = false,
  }
  for _, id in ipairs({ 1316709, 1325756, 1325757, 1325758 }) do
    sim.world.spells[id] = { name = "死亡印记", icon = 132094 }
  end
  for _, id in ipairs({ 703, 8631, 8632, 8633, 11289, 11290 }) do
    sim.world.spells[id] = { name = "绞喉", icon = 132297 }
  end
  for _, id in ipairs({ 1943, 8639, 8640, 11273, 11274, 11275 }) do
    sim.world.spells[id] = { name = "割裂", icon = 132302 }
  end
  for _, id in ipairs({ 5171, 6774 }) do
    sim.world.spells[id] = { name = "切割", icon = 132306 }
  end

  sim.impl.UnitAffectingCombat = function(unit)
    return unit == "player" and inCombat or false
  end
  sim.impl.UnitPower = function(unit, powerType)
    if unit == "player" and powerType == G.Enum.PowerType.ComboPoints then
      if comboPointsSecret then return sim.secret.wrap(comboPoints) end
      return comboPoints
    end
    return 100
  end
  sim.impl.UnitClassification = function(unit)
    return unit == "target" and targetClassification or "normal"
  end
  sim.impl.UnitIsBossMob = function(unit)
    return unit == "target" and targetIsBoss or false
  end
  sim.impl.UnitLevel = function(unit)
    return unit == "target" and targetLevel or 0
  end
  sim.impl.IsInGroup = function() return inGroup end
  sim.impl.IsInRaid = function() return inRaid end
  sim.impl["C_Spell.GetSpellCooldown"] = function(id)
    local gcd = onGCD[id] == true
    local active = cooldownActive[id] == true or gcd
    return {
      isActive = active,
      isOnGCD = gcd,
      isEnabled = true,
      startTime = 0,
      duration = active and 30 or 0,
      modRate = 1,
    }
  end
  sim.impl["C_Spell.GetSpellCooldownDuration"] = function(id)
    return {
      IsZero = function()
        return cooldownActive[id] ~= true
      end,
    }
  end
  sim.impl["C_Spell.IsSpellUsable"] = function(id)
    return usable[id] == true, noPower[id] == true
  end
  sim.impl["C_ClassTalents.GetActiveConfigID"] = function() return 1 end
  sim.impl["C_Traits.GetConfigIDByTreeID"] = function() return nil end
  sim.impl["C_Traits.GetNodeInfo"] = function(configID, nodeID)
    if configID == 1 then
      return { ranksPurchased = traitRanks[nodeID] or 0 }
    end
  end

  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  local ns = H.ns(sim)

  local area = G.DingCharacterDB.areas[1]
  area.skills = {
    { skill = "death_mark", mode = "ready" },
    { skill = "garrote", mode = "missing" },
  }
  G.DingCharacterDB.areaLayout.test.area_1.maxCount = 5
  ns.ResetCDMCache()
  assert(ns.GetSkill("death_mark").modes.cooldown == nil, "死亡印记不应再有冷却模式")

  local function visible()
    for _, entry in ipairs(ns.lastAreas or {}) do
      if entry.area.id == "area_1" then
        local out = {}
        for _, item in ipairs(entry.skills or {}) do
          out[#out + 1] = item.skill.id .. ":" .. item.mode
        end
        return table.concat(out, ",")
      end
    end
    return ""
  end

  local function expect(label, want)
    ns.RefreshDisplay()
    local got = visible()
    assert(got == want, label .. ": got [" .. got .. "] want [" .. want .. "]")
  end

  inCombat = true
  targetClassification = "normal"
  inGroup, inRaid, targetIsBoss, targetLevel = false, false, false, 60
  setFrameActive(garroteFrame, false)
  setFrameActive(ruptureFrame, false)
  ns.ResetCDMCache()
  for _, cp in ipairs({ 0, 1, 2, 3 }) do
    comboPoints = cp
    expect("绞喉缺失：" .. cp .. " 连击点且目标无绞喉时显示", "garrote:missing")
  end
  for _, cp in ipairs({ 4, 5 }) do
    comboPoints = cp
    expect("绞喉缺失：" .. cp .. " 连击点时隐藏（与预谋一致 <=3）", "")
  end
  comboPoints = 2
  comboPointsSecret = true
  expect("绞喉缺失：连击点 secret 时隐藏", "")
  comboPointsSecret = false
  comboPoints = 3
  expect("3 连击点：死亡印记不就绪，绞喉缺失提醒", "garrote:missing")
  comboPoints = 4
  expect("4 连击点且无绞喉：绞喉与死亡印记都不显示", "")
  setFrameActive(garroteFrame, true)
  setFrameActive(ruptureFrame, true)
  ns.ResetCDMCache()
  expect("4 连击点+双流血+单人普通目标：死亡印记就绪", "death_mark:ready")
  usable[1316709] = false
  expect("死亡印记默认 usable 不可用：隐藏", "")
  usable[1316709] = true
  expect("死亡印记恢复默认 usable：可用时恢复", "death_mark:ready")
  setFrameActive(ruptureFrame, false)
  ns.ResetCDMCache()
  expect("缺割裂时死亡印记隐藏", "")
  setFrameActive(ruptureFrame, true)
  setFrameActive(garroteFrame, false)
  ns.ResetCDMCache()
  expect("4 连击点缺绞喉时死亡印记与绞喉都隐藏", "")

  comboPoints = 3
  usable[11289] = false
  expect("绞喉不可用：隐藏", "")
  usable[11289] = true
  noPower[11289] = true
  expect("绞喉 noPower：隐藏", "")
  noPower[11289] = nil
  expect("绞喉可用且无绞喉：恢复", "garrote:missing")

  setFrameActive(garroteFrame, true)
  comboPoints = 4
  ns.ResetCDMCache()
  expect("目标已有绞喉：绞喉隐藏，双流血死亡印记显示", "death_mark:ready")
  garrotePool.items = { ruptureFrame }
  ns.ResetCDMCache()
  expect("绞喉 CDM 条目缺失：绞喉与死亡印记都隐藏", "")
  garrotePool.items = { garroteFrame, ruptureFrame }
  setFrameActive(garroteFrame, true)
  setFrameActive(ruptureFrame, true)
  ns.ResetCDMCache()

  comboPointsSecret = true
  expect("连击点是 secret：死亡印记隐藏", "")
  comboPointsSecret = false

  cooldownActive[1316709] = true
  expect("死亡印记冷却中：不显示就绪", "")
  cooldownActive[1316709] = nil
  expect("单人普通目标：死亡印记不再被场景门槛隐藏", "death_mark:ready")
  inGroup = true
  targetClassification, targetIsBoss, targetLevel = "elite", false, 60
  expect("小队非首领精英：死亡印记不再被场景门槛隐藏", "death_mark:ready")
  inGroup = false
  targetClassification, targetIsBoss, targetLevel = "normal", false, 60

  -- 事件链：只有 player 的 COMBO_POINTS 载荷应驱动刷新。
  comboPoints = 3
  ns.RefreshDisplay()
  assert(visible() == "", "事件测试前置状态不对：" .. visible())
  comboPoints = 4
  sim.events.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
  sim:advance(0.1)
  assert(visible() == "", "ENERGY 载荷不应触发连击点刷新")
  sim.events.fire("UNIT_POWER_FREQUENT", "target", "COMBO_POINTS")
  sim:advance(0.1)
  assert(visible() == "", "非 player 的 COMBO_POINTS 不应触发刷新")
  sim.events.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
  sim:advance(0.1)
  assert(visible() == "death_mark:ready", "player 的 COMBO_POINTS 应刷新出死亡印记")
  comboPoints = 3
  sim.events.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
  sim:advance(0.1)
  assert(visible() == "", "连击点降回 3 后应刷新隐藏死亡印记")

  -- 割裂：CDM 缺失隐藏；场景分类/组队状态不再影响显示。
  usable[11275] = true
  garrotePool.items = { garroteFrame, ruptureFrame }
  setFrameActive(ruptureFrame, false)
  targetClassification = "normal"
  inGroup, inRaid, targetIsBoss, targetLevel = false, false, false, 60
  ns.ResetCDMCache()
  local function ruptureReady()
    local skill = ns.GetSkill("rupture")
    return ns.IsSkillModeVisible(skill, "missing", skill.modes.missing)
  end
  assert(ruptureReady() == false, "3 连击点时不应提示割裂")
  comboPoints = 4
  assert(ruptureReady() == true, "单人普通目标且无割裂时应提示割裂")
  setFrameActive(ruptureFrame, true)
  assert(ruptureReady() == false, "目标已有割裂时应隐藏割裂提醒")
  setFrameActive(ruptureFrame, false)
  garrotePool.items = { garroteFrame }
  ns.ResetCDMCache()
  assert(ruptureReady() == false, "找不到割裂 CDM 条目时应隐藏")
  garrotePool.items = { garroteFrame, ruptureFrame }
  ns.ResetCDMCache()
  for _, classification in ipairs({ "normal", "trivial", "minus", "rare" }) do
    targetClassification = classification
    assert(ruptureReady() == true, "割裂不应再受单人分类影响：" .. classification)
  end
  for _, classification in ipairs({ "elite", "rareelite", "worldboss" }) do
    targetClassification = classification
    assert(ruptureReady() == true, "割裂单人 " .. classification .. " 仍按技能条件显示")
  end
  inGroup = true
  targetClassification, targetIsBoss, targetLevel = "elite", false, 60
  assert(ruptureReady() == true, "割裂不应再受小队非首领状态影响")
  targetIsBoss = true
  assert(ruptureReady() == true, "割裂小队首领仍按技能条件显示")
  targetIsBoss, targetLevel = false, -1
  assert(ruptureReady() == true, "割裂小队骷髅等级精英仍按技能条件显示")
  targetClassification, targetLevel = "normal", 60
  inGroup, inRaid = false, true
  targetIsBoss = false
  assert(ruptureReady() == true, "割裂不应再受团队普通目标状态影响")
  targetClassification = "elite"
  targetIsBoss = true
  assert(ruptureReady() == true, "割裂团队首领仍按技能条件显示")
  targetClassification, targetIsBoss, targetLevel = "normal", false, 60
  inGroup, inRaid = false, false
  setFrameActive(garroteFrame, false)
  ns.ResetCDMCache()
  local garroteSkill = ns.GetSkill("garrote")
  comboPoints = 3
  assert(ns.IsSkillModeVisible(garroteSkill, "missing", garroteSkill.modes.missing) == true,
    "绞喉缺失：3 连击点且目标无绞喉时显示")
  comboPoints = 4
  assert(ns.IsSkillModeVisible(garroteSkill, "missing", garroteSkill.modes.missing) == false,
    "绞喉缺失：4 连击点且目标无绞喉时隐藏")

  -- 切割：缺失模式，连击点 >=1，不再受场景门槛影响，CDM 读自身光环状态。
  local sliceSkill = ns.GetSkill("slice_and_dice")
  local function sliceMissing()
    return ns.IsSkillModeVisible(sliceSkill, "missing", sliceSkill.modes.missing)
  end
  garrotePool.items = { garroteFrame, ruptureFrame, sliceFrame }
  setFrameActive(sliceFrame, false)
  setFrameActive(garroteFrame, false)
  ns.ResetCDMCache()
  inCombat = true
  targetClassification, inGroup, inRaid, targetIsBoss, targetLevel = "normal", false, false, false, 60
  comboPoints = 0
  assert(sliceMissing() == false, "切割：0 连击点隐藏")
  comboPoints = 1
  assert(sliceMissing() == true, "切割：单人普通目标、1 连击点且自身无切割时显示")
  targetClassification = "elite"
  inGroup = true
  targetIsBoss = false
  assert(sliceMissing() == true, "切割：小队非首领不再被场景门槛隐藏")
  targetIsBoss = true
  assert(sliceMissing() == true, "切割：小队首领仍按技能条件显示")
  inGroup = false
  targetIsBoss = false
  setFrameActive(sliceFrame, true, "player")
  ns.ResetCDMCache()
  assert(sliceMissing() == false, "切割：CDM 读到自身有切割时隐藏")
  setFrameActive(sliceFrame, true, "target")
  ns.ResetCDMCache()
  assert(sliceMissing() == true, "切割：target 单位不当作自身切割")
  setFrameActive(sliceFrame, false)
  garrotePool.items = { garroteFrame, ruptureFrame }
  ns.ResetCDMCache()
  assert(sliceMissing() == false, "切割：CDM 找不到条目隐藏")
  garrotePool.items = { garroteFrame, ruptureFrame, sliceFrame }
  ns.ResetCDMCache()
  onGCD[5171] = true
  sim.events.fire("SPELL_UPDATE_COOLDOWN")
  sim:advance(0.1)
  assert(sliceMissing() == true, "切割：GCD 不影响显示")
  onGCD[5171] = nil

  -- 刺击：靴中剑 5/5 时额外要求连击点 <= 3。
  local strike = ns.GetSkill("strike")
  local function strikeReady()
    return ns.IsSkillModeVisible(strike, "ready", strike.modes.ready)
  end
  traitRanks[105750] = 5
  comboPoints = 3
  assert(strikeReady() == true, "靴中剑 5/5 + 3 连击点应显示刺击")
  comboPoints = 4
  assert(strikeReady() == false, "靴中剑 5/5 + 4 连击点应隐藏刺击")
  comboPoints = 5
  assert(strikeReady() == false, "靴中剑 5/5 + 5 连击点应隐藏刺击")
  traitRanks[105750] = 4
  assert(strikeReady() == true, "靴中剑 4/5 不增加连击点条件")
  traitRanks[105750] = 0
  assert(strikeReady() == true, "没有靴中剑不增加连击点条件")
  traitRanks[105750] = 5
  comboPointsSecret = true
  assert(strikeReady() == false, "靴中剑 5/5 且连击点 secret：隐藏刺击")
  comboPointsSecret = false
  comboPoints = 5
  local realNodeInfo = sim.impl["C_Traits.GetNodeInfo"]
  sim.impl["C_Traits.GetNodeInfo"] = function() error("blocked") end
  assert(strikeReady() == true, "靴中剑等级读取失败按未点满处理")
  sim.impl["C_Traits.GetNodeInfo"] = realNodeInfo

  -- 预谋：就绪模式额外要求连击点 <= 3，与刺击共用连击点判定但不依赖靴中剑。
  local premeditation = ns.GetSkill("premeditation")
  local function premeditationReady()
    return ns.IsSkillModeVisible(premeditation, "ready", premeditation.modes.ready)
  end
  local function premeditationCooldown()
    return ns.IsSkillModeVisible(premeditation, "cooldown", premeditation.modes.cooldown)
  end
  traitRanks[105750] = 0
  for _, cp in ipairs({ 0, 1, 2, 3 }) do
    comboPoints = cp
    assert(premeditationReady() == true, "预谋：" .. cp .. " 连击点应显示就绪")
  end
  for _, cp in ipairs({ 4, 5 }) do
    comboPoints = cp
    assert(premeditationReady() == false, "预谋：" .. cp .. " 连击点应隐藏就绪")
  end
  comboPointsSecret = true
  comboPoints = 0
  assert(premeditationReady() == false, "预谋：连击点 secret 时隐藏就绪")
  comboPointsSecret = false
  comboPoints = 5
  inCombat = false
  cooldownActive[14183] = true
  assert(premeditationCooldown() == true, "预谋：冷却模式不受连击点 4/5 影响")
  inCombat = true
  cooldownActive[14183] = nil
  comboPoints = 3
  assert(premeditationReady() == true, "预谋：恢复就绪条件后显示")

  -- 剑刃乱舞 / 冲动 / 闪避 / 疾跑：就绪、冷却同预谋通用逻辑，但不要求目标、不看连击点。
  local realTarget = sim.world.units.target
  sim.world.units.target = {
    name = "友方阵亡目标", guid = "Creature-0-0000-0000-00002", level = 60,
    friendly = true, dead = true,
  }
  local selfSkillCases = {
    { id = "blade_flurry", name = "剑刃乱舞", spell = 13877 },
    { id = "adrenaline_rush", name = "冲动", spell = 13750 },
    { id = "evasion", name = "闪避", spell = 5277 },
    { id = "sprint", name = "疾跑", spell = 2983 },
  }
  for _, case in ipairs(selfSkillCases) do
    local skill = ns.GetSkill(case.id)
    assert(skill ~= nil, case.name .. "：技能应存在")
    local function readyVisible()
      return ns.IsSkillModeVisible(skill, "ready", skill.modes.ready)
    end
    local function cooldownVisible()
      return ns.IsSkillModeVisible(skill, "cooldown", skill.modes.cooldown)
    end
    usable[case.spell] = true
    noPower[case.spell] = nil
    cooldownActive[case.spell] = nil
    comboPoints = 5
    inCombat = false
    assert(readyVisible() == true, case.name .. "：无目标要求，非战斗、5 连击点仍就绪")
    inCombat = true
    assert(readyVisible() == true, case.name .. "：战斗中就绪不受限制")
    usable[case.spell] = false
    assert(readyVisible() == false, case.name .. "：不可用时隐藏就绪")
    usable[case.spell] = true
    noPower[case.spell] = true
    assert(readyVisible() == false, case.name .. "：noPower 时隐藏就绪")
    noPower[case.spell] = nil
    cooldownActive[case.spell] = true
    assert(readyVisible() == false, case.name .. "：冷却中隐藏就绪")
    assert(cooldownVisible() == false, case.name .. "：战斗中隐藏冷却")
    inCombat = false
    usable[case.spell] = false
    assert(cooldownVisible() == true, case.name .. "：非战斗冷却中显示，不检查可用、不看连击点")
    usable[case.spell] = true
    cooldownActive[case.spell] = nil
    assert(cooldownVisible() == false, case.name .. "：冷却结束后隐藏冷却")
    assert(readyVisible() == true, case.name .. "：恢复就绪条件后显示")
  end
  usable[13877], usable[13750], usable[5277], usable[2983] = nil, nil, nil, nil
  sim.world.units.target = realTarget
  inCombat = true
  cooldownActive[14183] = nil

  -- 绞喉：连击点事件直接驱动显隐；鬼魅攻击不共用这个连击点门槛。
  setFrameActive(garroteFrame, false)
  ns.ResetCDMCache()
  comboPoints = 3
  ns.RefreshDisplay()
  assert(visible() == "garrote:missing", "绞喉事件前置状态不对：" .. visible())
  comboPoints = 5
  sim.events.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
  sim:advance(0.1)
  assert(visible() == "", "连击点升到 5 后应刷新隐藏绞喉")
  comboPoints = 2
  sim.events.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
  sim:advance(0.1)
  assert(visible() == "garrote:missing", "连击点降到 2 后应刷新显示绞喉")

  local ghostly = ns.GetSkill("ghostly_strike")
  local function ghostlyReady()
    return ns.IsSkillModeVisible(ghostly, "ready", ghostly.modes.ready)
  end
  comboPoints = 5
  assert(ghostlyReady() == true, "鬼魅攻击：5 连击点且目标无绞喉时仍就绪")
  comboPoints = 3
  assert(ghostlyReady() == true, "鬼魅攻击：3 连击点且目标无绞喉时就绪")

  print("  boundary: 71542 API/事件/连击点/C_Traits 均由测试桩提供；不是当前客户端实测")
end)
