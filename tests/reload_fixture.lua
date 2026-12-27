-- 模拟 /reload 后 SavedVariables 里的角色级配置（配置窗口操作后的形状）。
DingDB = { errorLog = {}, perf = {}, minimap = { hide = true, minimapPos = 137 } }
DingCharacterDB = {
  nextAreaId = 6,
  areas = {
    {
      id = "area_1", type = "track", name = "追踪",
      skills = { { skill = "sap", mode = "selfbuff" } },
    },
    {
      id = "area_2", type = "skill", name = "爆发",
      skills = {
        { skill = "strike", mode = "ready" },
        { skill = "riposte", mode = "ready" },
      },
    },
  },
  areaLayout = {
    test = {
      area_1 = { hidden = true },
      area_2 = {
        position = { point = "CENTER", x = 12, y = -34 },
        maxCount = 1, align = "right", iconSize = 44, spacing = 4,
      },
    },
  },
  sounds = {
    ["strike:ready"] = "01_ding",
    ["riposte:ready"] = "02_sword_ring",
  },
}
