# 技术事实 G. UI 尺寸

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。

### G1. UI 单位与像素不是 1:1

- **现象**：`UIParent:GetEffectiveScale()` 报 0.65，但实际渲染约 0.95。
- **方案**：按像素调尺寸时**以截图实测为准**；本机 51 UI 单位 ≈ 48 像素。当前默认 `iconSize = 50`（每区域可覆盖，默认统一 50）。
- **证据**：截图测量（2026-12-03）。

### G2. iconSize 的单位与默认值（2026-12-05）

- FA 的图标 `width`/`height` 是 **48 UI 单位**（`ForeverAuras.lua` 里 `regionType="icon"` 的 `width=48`），不是像素；曾对齐 FA 用 48，2026-12-09 起统一为 **50**，不再有 1.07 缩放（见 `docs/功能说明.md`）。
- 当前 `iconSize` 是区域级配置（`areaLayout` 可覆盖）；缺省取 `ns.defaults.areaDisplay.iconSize = 50`。不再有全局 `DingDB.iconSize`。

### G3. LargeSideTabButtonTemplate 只能 SetScale 整体缩小（2026-12-27，build 1.60.1.71619）

- 模板 `LargeSideTabButtonTemplate`（`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml`，mixin `SidePanelTabButtonMixin`）默认 55×55；背景/选中/高亮/遮罩/发光贴图都是固定在 CENTER 的 55×60 普通 Texture/MaskTexture（`common-sidetab*`），不是 NineSlice，也没有 OnSizeChanged。
- 只 `SetSize(40,40)` 只改命中框：视觉贴图仍 55×60 居中溢出，Icon 仍 18×18，不可用。
- 用 `SetScale(40/55)` 整体等比缩到 40×40（18×18 图标显示约 13.09，3 UI 间距变约 2.18）；按中心锚会右移 (55−40)/2=7.5，需 `ClearAllPoints()` 后改锚 `TOPLEFT`→上一标签 `BOTTOMLEFT` `(0,-3)` 才与标签列左边缘对齐。
- `HelpTip:Show(parent, info, relativeRegion)` 把 `parent` 设为子级（缩放会继承），`relativeRegion` 只用于锚定；直接让被缩放的＋标签当 `parent` 会让整个气泡一起缩到 0.727。应传未缩放的 `C.frame` 作 `parent`、＋标签作第三参 `relativeRegion`，隐藏用 `HelpTip:Hide(C.frame, text)`。

---
