-- 技能音效：事件触发、maxCount 截断仍响、同步不补响。方案切换/重载见 05。

local H = dofile("_sim/helpers/editmode.lua")

scenario("sound: skill alert playback rules", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  H.prepareRogue(sim)

  local learned = { [5277] = true, [13877] = true }
  G.IsSpellKnown = function(id) return learned[id] == true end
  local usable = { [5277] = true, [13877] = false }
  sim.impl["C_Spell.GetSpellCooldown"] = function()
    return {
      isActive = false, isOnGCD = false, isEnabled = true,
      startTime = 0, duration = 0, modRate = 1,
    }
  end
  sim.impl["C_Spell.GetSpellCooldownDuration"] = function()
    return { IsZero = function() return true end }
  end
  sim.impl["C_Spell.IsSpellUsable"] = function(id)
    return usable[id] ~= false, false
  end

  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)
  local ns = H.ns(sim)

  local played = {}
  G.PlaySoundFile = function(path, channel)
    played[#played + 1] = { path = path, channel = channel }
    return true
  end

  G.DingCharacterDB.areas = {
    {
      id = "area_1", type = "skill", name = "音效测试",
      skills = {
        { skill = "evasion", mode = "ready" },
        { skill = "blade_flurry", mode = "ready" },
      },
    },
  }
  G.DingCharacterDB.areaLayout = { test = { area_1 = { maxCount = 1 } } }
  G.DingCharacterDB.sounds = { ["blade_flurry:ready"] = "01_ding" }
  ns.ResetCDMCache()
  ns.Runtime:Reconcile({ allowPoisonCheck = false, forceDraw = true })
  assert(#played == 0, "初始化/对账不应补响")

  usable[13877] = true
  sim.events.fire("SPELL_UPDATE_USABLE")
  sim:advance(0.1)
  assert(#played == 1, "Watcher 从假变真时应播放一次")
  assert(played[1].channel == "Master"
    and played[1].path == "Interface\\AddOns\\Ding\\Media\\Audio\\01_ding.ogg",
    "播放路径或通道不对")
  local entry = ns.lastAreas[1]
  assert(entry and #entry.skills == 1 and entry.skills[1].skill.id == "evasion",
    "maxCount=1 的最终显示应只保留闪避")

  sim.events.fire("SPELL_UPDATE_USABLE")
  sim:advance(0.1)
  assert(#played == 1, "连续为真不应重复响")
  ns.Runtime:Reconcile({ allowPoisonCheck = false })
  assert(#played == 1, "重新对账不应补响")

  usable[13877] = false
  sim.events.fire("SPELL_UPDATE_USABLE")
  sim:advance(0.1)
  usable[13877] = true
  sim.events.fire("SPELL_UPDATE_USABLE")
  sim:advance(0.1)
  assert(#played == 2, "隐藏后再次成立应再响一次")

  print("  sound alert ok")
end)
