# 技术事实 F. CDM 与编辑模式

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。

### F1. CDM 没有条件逻辑

- **事实**：官方 API 面只有 `C_CooldownViewer` 的 5 个函数，没有任何条件/规则接口。
- **影响**：这就是 Ding 的定位空间。

### F2. CDM 的提示绑“光环实例”，不绑单位

- **现象**：切目标仍倒数；被闷目标挨打则立刻消失。
- **证据**：用户实测（2026-12-03）。

### F3. 编辑模式的原生 system 不能新增

- **事实**：`Enum.EditModeSystem` 是固定枚举；`RegisterSystemFrame` 是内部方法，不能直接调用。
- **现状**：已用 **LibEditMode** 接入按角色 `areas` 动态生成的 Ding 代理（`DingEdit_<区域id>`），不注册原生 system；详见 `docs/ref/编辑模式.md`。
- **限制**：没有原生 system 列表项。2026-12-09 曾因原生接入不可行而把吸附/红线移出待办；**2026-12-19 升级 LibEditMode 20 后，库自带拖动吸附/参考线**（复用原生 `EditModeMagnetismManager`，不动 system 列表），真机确认与原生一致，见 `编辑模式.md` 十一 / `技术事实-K` K8。
- **2026-12-15 复核**：确认没有给第三方插件的 system / setting / account setting 接入接口；社区方案（LibEditMode、LibEQOL、EditModeExpanded）全是代理或另开面板。**不注册，不再调研**；显隐走编辑模式 UI 内自建容器（见 `编辑模式.md` 八），数据角色级存 `DingCharacterDB.areaLayout`（2026-12-17 重构后）。

### F4. 原生「保存 / 撤销所有变更」只认一个全局布尔，可只读遍历判断原生是否脏（2026-12-11 实测）

- **机制（源码）**：`EditModeManagerFrame:SetHasActiveChanges(v)` 是唯一控制那两个工具栏按钮的地方——写 `self.hasActiveChanges = v`，再 `SaveChangesButton:SetEnabled(v)`、`RevertAllChangesButton:SetEnabled(v)`。
  - 置 true：原生系统移动/改设置走 `OnSystemPositionChange` → `systemFrame:SetHasActiveChanges(true)`；而且 `EditModeSystemMixin:SetHasActiveChanges` **只会上传 true，从不上传 false**。
  - 置 false：只有 `ClearActiveChangesFlags()`（`EnterEditMode` / `UpdateLayoutInfo` / `SaveLayouts` 里）和 `CheckForSystemActiveChanges()`（遍历已注册系统后汇总）。
- **实测（本客户端 1.60.1.71346，工坊只读探针）**：
  - `EditModeManagerFrame.registeredSystemFrames` 是**普通 table**（`getmetatable == nil`），`#list = 55`；
  - 55 项全部有 `system`（number）和 `HasActiveChanges()`，逐项 `pcall` 读取 **55/55 成功、0 失败**；
  - 脏标记是纯字段 `sf.hasActiveChanges`（boolean），`HasActiveChanges()` 只读它；
  - **编辑模式关闭时也能读**（探针在模式外执行，全部成功）；
  - Ding 的四个 `DingEdit_*` 代理**不在** `registeredSystemFrames` 里，父级是 `UIParent`，没有 `HasActiveChanges`。
- **坑**：本客户端 `EditModeManagerFrame.IsEnabled` 是 nil（`PlayerFrame.IsEnabled` 正常）。**不要对管理器调 `:IsEnabled()`**，会报 "attempt to call a nil value"。
- **用途**：插件在“自己已无未保存变更”时，可只读遍历原生系统判断原生是否脏；原生不脏才回调 `SetHasActiveChanges(false)` 熄灭按钮，原生脏则保持亮。这样不会误熄原生自己的变更。实现见 `EditMode.lua` 的 `NativeSystemsDirty` / `ReleaseNativeDirty`。

### F5. 编辑模式面板「框体列表」的实际结构（2026-12-14 实测，2026-12-15 更新）

- **面板链**：`EditModeManagerFrame.AccountSettings.SettingsContainer`（ScrollFrame，宽 470）→ `GetScrollChild()`：本客户端是 **LayoutFrame**（宽 450）。**高度自适应内容**：最终态（含 Ding 第四类）`ScrollChild` 与 `AdvancedOptionsContainer` 均 608 高，`GetVerticalScrollRange()=0`、无滚动条（`scrollBarHideIfUnscrollable=true`）。
- **容器字段**（2026-12-15 实机复测）：`SettingsContainer.ScrollChild.AdvancedOptionsContainer`（高级，VerticalLayoutFrame，6 个原生子项：三分类的标题/容器，layoutIndex 1–6）与 `...BasicOptionsContainer`（基础，450×96）**都存在**；它们没有 `name` 属性（只有 `parentKey` 字段），所以 `GetName()` 与 `_G` 查不到。早先“没有这两个字段”是查错对象/名字的误判（查的是 `AccountSettings` 与全局名）。
- **行**：实际在 `EditModeManagerFrame.AccountSettings.settingsCheckButtons`（32 个设置键 → CheckButton）；可见 25 行、两列、每行 225×32，按 `layoutIndex` 装进 ScrollChild 下的容器。行由硬编码 `checkBoxSetupData` + 静态 XML 帧生成，只被 `LayoutSettings` / `PrepareSettingsCheckButtonVisibility` 遍历；**没有给插件追加自定义 setting 行的入口**（2026-12-15 调研）。
- **布局机制（仍有效）**：
  1. ScrollChild 是 **`ResizeLayout`**（`IgnoreLayoutIndex()` 返回 true）：按子项实际占据区域算自身大小、**不移动子项**；子项不设 `ignoreInLayout` 时其高度会被计入总高。
  2. `AdvancedOptionsContainer` 是 `VerticalLayoutFrame`（`IgnoreLayoutIndex=false`），按子项 `layoutIndex` 垂直排列并计高；三个两列内容容器是 `EditModeManagerSettingsOptionsContainerTemplate`（GridLayoutFrame，stride=2）。
  3. 外层 `EditModeManagerFrame` / `AccountSettings` / `SettingsContainer` 也都是 LayoutFrame，**子项高度变化不会自动重排外层**；调 `EditModeManagerFrame:Layout()` 会级联重排全树，所以只调最外层即可。
  4. 滚动范围不随内容高度自动刷新：高度变化后要调 `SettingsContainer:UpdateScrollChildRect()`。当前内容不超高（range=0、无滚动条），仍保留该调用以防小分辨率/内容变长。
  5. 切「高级选项」只走 `AccountSettings:LayoutSettings`（不经过 `UpdateSystems` 等），它会 `SetShown` 两个容器并 `EditModeManagerFrame:Layout()`；Ding 的块随容器自动显隐，hook 它只用于补 `UpdateScrollChildRect()` + 刷新勾选。
- **第四类容器（2026-12-15 实测，现已实现）**：在 `AdvancedOptionsContainer` 下加标题帧（225×32，`layoutIndex=100`）与网格容器（`EditModeManagerSettingsOptionsContainerTemplate`，`layoutIndex=101`，450×64），内含 4 个子行（`layoutIndex` 1–4）。调 `EditModeManagerFrame:Layout()` 后自动排在 Misc 之后、计入高度（512→608）；清理后恢复 512。行用原生模板 **`EditModeManagerSettingCheckButtonTemplate`**（225×32、32×32 CheckButton、Label 锚在按钮 `RIGHT+5`、`GameFontHighlightMedium`），只覆盖 `Button` 的 OnClick；网格子项必须自带尺寸，否则容器缩成 52×25。引用字段放在 `AdvancedOptionsContainer.DingTitle` / `DingContainer`（无全局名）；旧全局名 `DingEditPanelBlock` 已不用。
- **历史（已废弃，留作教训）**：旧方案在 ScrollChild 里自建块，靠 `MarkIgnoreInLayout` 忽略布局 + 手动 `SetHeight` / 高度复原（高级 618、基础 202）——第四类落地后全部删除。`MarkIgnoreInLayout` 只设子项 `ignoreInLayout=true` 且无反向 API。`InterfaceOptionsCheckButtonTemplate` 的 CheckButton 不能直接 `SetSize` 拉伸（纹理被拉宽、勾选 25×26、间距 `RIGHT-2`，与原生行不同）。
- **可用**：`InterfaceOptionsCheckButtonTemplate`、`Texture:SetColorTexture`（做背景）。**不可用**：`SetBackdrop`（本客户端不存在，调用报 `attempt to call a nil value`）。
- **判断是否在编辑模式**：`EditModeManagerFrame.editModeActive` 是 **nil**；`IsEditModeActive()` 在面板打开时返回 true（关闭时读到 nil，未复测）。Ding 进入编辑模式不依赖它，走 LibEditMode `enter` 回调（`OnEnter`）+ `InitEditMode` 预建；只在 `HookNativeDirtyReassert` 里用 `editModeActive == true` 区分“编辑模式内撤销”和“退出时清标志”（见 `编辑模式.md` 四）。
- **原生补偿不因这个结构变化而退役**：面板里放块 ≠ 注册原生 system；`registeredSystemFrames` 仍是 55 项，Ding 代理不在其中。

### F6. 编辑模式布局生命周期入口与实参（2026-12-18）

- **静态索引**：工坊 UI 索引（索引版本 2026.11.24.1，扫描客户端 1.60.1.71037）里，`EditModeManagerFrameMixin:MakeNewLayout` 的签名是 `(newLayoutInfo, layoutType, layoutName, isLayoutImported)`；`ShowNewLayoutDialog` 的签名是 `(layoutInfo)`。冒号方法的 `self` 不在参数列表里，所以 `hooksecurefunc(EditModeManagerFrame, "MakeNewLayout", function(_, newLayoutInfo, layoutType, layoutName, isLayoutImported) ... end)` 的 `layoutName` 是第 4 个回调实参、`isLayoutImported` 是第 5 个。`newLayoutInfo` 的实际类型未单独读；Ding 只用 `layoutName` 和 `isLayoutImported`。
- **运行中（1.60.1.71542）**：`EditModeManagerFrame.MakeNewLayout`、`ShowNewLayoutDialog` 都是 function，并且 frame 上这两个方法与对应 mixin 原函数不是同一引用（`SaveLayouts`、`SetHasActiveChanges` 也已被包装；未 hook 的 `RenameLayout`、`DeleteLayout` 等仍与原 mixin 相等）。`debug`/`getinfo` 在当前环境为 nil，不能直接读取钩子闭包形参。
- **`C_EditMode.GetLayouts()`（同一运行客户端）**：顶层 `activeLayout` 是 number、`layouts` 是 table（本轮 4 项）；每个 layout 是 table，字段为 `interfaceStyle`（number）、`layoutName`（string）、`layoutType`（number）、`systems`（table）。`EditModeManagerFrame:GetLayouts()` 另含 3 个 Preset，本轮共 7 项。
- **回调**：加载完成后 `LibEditMode.anonCallbacksRename / Delete / Layout / Enter / Exit` 各 1 个，`Create` 为 0。Ding 不注册 `create`；Rename/Delete 使用库里已实测参数正确的回调。

---
