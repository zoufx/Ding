# 技术事实 G. UI 尺寸

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。

### G1. UI 单位与像素不是 1:1

- **现象**：`UIParent:GetEffectiveScale()` 报 0.65，但实际渲染约 0.95。
- **方案**：按像素调尺寸时**以截图实测为准**；本机 51 UI 单位 ≈ 48 像素。当前默认 `iconSize = 50`（每区域可覆盖，默认统一 50）。
- **证据**：截图测量（2026-12-03）。

### G2. iconSize 的单位与默认值（2026-12-05）

- FA 的图标 `width`/`height` 是 **48 UI 单位**（`ForeverAuras.lua` 里 `regionType="icon"` 的 `width=48`），不是像素；曾对齐 FA 用 48，2026-12-09 起统一为 **50**，不再有 1.07 缩放（见 `docs/功能说明.md`）。
- 当前 `iconSize` 是区域级配置（`areaLayout` 可覆盖）；缺省取 `ns.defaults.areaDisplay.iconSize = 50`。不再有全局 `DingDB.iconSize`。

---
