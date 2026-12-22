-- forever_sim savedVariables 形状（返回 { 变量名 = 值 }）。
-- 对应 tests/reload_fixture.lua 的 4 区域布局，但 area_1 位置取可识别的 321/-45。
return {
  DingDB = { errorLog = {}, perf = {} },
  DingCharacterDB = {
    nextAreaId = 5,
    areas = {
      {
        id = "area_1", type = "skill", name = "重要",
        skills = {
          { skill = "strike", mode = "ready" },
          { skill = "ghostly_strike", mode = "ready" },
          { skill = "riposte", mode = "ready" },
          { skill = "premeditation", mode = "ready" },
          { skill = "cold_blood", mode = "ready" },
        },
      },
      {
        id = "area_2", type = "skill", name = "次要",
        skills = {
          { skill = "premeditation", mode = "cooldown" },
          { skill = "cold_blood", mode = "cooldown" },
          { skill = "ghostly_strike", mode = "cooldown" },
          { skill = "kidney_shot", mode = "cooldown" },
          { skill = "poison", mode = "missing" },
        },
      },
      {
        id = "area_3", type = "track", name = "追踪",
        skills = {
          { skill = "sap", mode = "selfbuff" },
          { skill = "gouge", mode = "selfbuff" },
          { skill = "blind", mode = "selfbuff" },
          { skill = "poison_needle", mode = "selfbuff" },
          { skill = "sprint", mode = "selfbuff" },
          { skill = "evasion", mode = "selfbuff" },
        },
      },
      {
        id = "area_4", type = "target", name = "目标",
        skills = {
          { skill = "cheap_shot", mode = "targetdebuff" },
          { skill = "kidney_shot", mode = "targetdebuff" },
        },
      },
    },
    areaLayout = {
      test = {
        area_1 = {
          position = { point = "CENTER", x = 321, y = -45 },
          maxCount = 2, align = "center",
        },
        area_2 = { align = "left" },
        area_3 = { align = "left" },
        area_4 = { align = "left" },
      },
    },
  },
}
