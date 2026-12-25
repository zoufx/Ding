-- 追踪/目标区域音效：用测试桩验证 Reconcile 按可见区域注册/撤销 C_UnitAuras 光环音效。
-- 边界：C_UnitAuras.AddAuraSound/RemoveAuraSound 是桩，只验证 Ding 的同步逻辑，不是客户端行为。

local H = dofile("_sim/helpers/editmode.lua")

scenario("sound: track/target aura sound registration follows visible areas", { blizzardBeforeLogin = { "Blizzard_ActionBar" } }, function(sim)
  local G = sim.G
  H.prepareRogue(sim)
  sim:login({ savedVariables = "_sim/fixtures/areas.lua" })
  H.installLayoutModel(sim)
  local ns = H.ns(sim)

  local adds, removed = {}, {}
  local nextID = 0
  G.Enum.UnitAuraSoundTrigger = { Added = 0 }
  G.C_UnitAuras = G.C_UnitAuras or {}
  G.C_UnitAuras.AddAuraSound = function(trigger, info)
    nextID = nextID + 1
    adds[#adds + 1] = { id = nextID, trigger = trigger, info = info }
    return nextID
  end
  G.C_UnitAuras.RemoveAuraSound = function(id)
    removed[#removed + 1] = id
  end

  G.DingCharacterDB.areas = {
    { id = "area_1", type = "track", name = "追踪", skills = { { skill = "sap", mode = "selfbuff" } } },
    { id = "area_2", type = "target", name = "目标", skills = { { skill = "death_mark", mode = "targetdebuff" } } },
  }
  G.DingCharacterDB.areaLayout = { test = {} }
  G.DingCharacterDB.sounds = {
    ["sap:selfbuff"] = "01_ding",
    ["death_mark:targetdebuff"] = "03_bell_ring",
  }
  ns.ResetCDMCache()
  ns.Runtime:Reconcile({ allowPoisonCheck = false, forceDraw = true })

  assert(#adds == 7, "应注册 sap 3 个 + 死亡印记 4 个，实际 " .. #adds)
  local function expectAdd(spellID, unitToken, path)
    local count = 0
    for _, add in ipairs(adds) do
      if add.info.spellID == spellID then
        count = count + 1
        assert(add.trigger == 0, "应使用 Added 触发")
        assert(add.info.unitToken == unitToken, "单位不对：" .. tostring(add.info.unitToken))
        assert(add.info.soundFileName == path, "音频文件不对：" .. tostring(add.info.soundFileName))
        assert(add.info.outputChannel == "Master", "输出通道不对")
        assert(add.info.throttleSeconds == 1, "节流秒数不对")
      end
    end
    assert(count == 1, "spellID " .. tostring(spellID) .. " 应注册一次，实际 " .. count)
  end
  local ding = "Interface\\AddOns\\Ding\\Media\\Audio\\01_ding.ogg"
  local bell = "Interface\\AddOns\\Ding\\Media\\Audio\\03_bell_ring.ogg"
  expectAdd(1324482, "player", ding)
  expectAdd(1324483, "player", ding)
  expectAdd(1324484, "player", ding)
  expectAdd(1316709, "target", bell)
  expectAdd(1325756, "target", bell)
  expectAdd(1325757, "target", bell)
  expectAdd(1325758, "target", bell)

  ns.Runtime:Reconcile({ allowPoisonCheck = false })
  assert(#adds == 7 and #removed == 0, "重复对账不应增删注册")

  G.DingCharacterDB.areaLayout.test.area_1 = { hidden = true }
  ns.Runtime:Reconcile({ allowPoisonCheck = false })
  assert(#removed == 3 and #adds == 7, "隐藏追踪区域应撤销 sap 的 3 个注册，目标区域保留")

  G.DingCharacterDB.areaLayout.test.area_1 = nil
  ns.Runtime:Reconcile({ allowPoisonCheck = false })
  assert(#removed == 3 and #adds == 10, "恢复显示应重新注册 sap 的 3 个光环")

  ns.EditMode.SetConfigPreviewOpen(true)
  sim:advance(0.05)
  assert(#removed == 10 and #adds == 10, "配置预览遮挡时应撤销全部 7 个注册")

  ns.EditMode.SetConfigPreviewOpen(false)
  sim:advance(0.05)
  assert(#removed == 10 and #adds == 17, "退出遮挡后应重新注册 7 个光环")

  print("  aura sound registration ok")
end)
