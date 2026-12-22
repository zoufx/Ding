-- Ding/Data.lua
-- 默认配置（唯一来源）。
local addonName, ns = ...

ns.defaults = {
  areaDisplay = {
    maxCount = 5,            -- 区域内最多显示/预览的图标数（1–20）
    align = "left",          -- center / left / right
    iconSize = 50,           -- 区域图标尺寸（UI 单位）
    spacing = 6,             -- 区域内图标间隙
  },
  areaPosition = { point = "CENTER", x = 0, y = 0 },
}
