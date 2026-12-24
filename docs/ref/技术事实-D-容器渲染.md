# 技术事实 D. 容器渲染（AuraContainer）

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。
> 这里讲“怎么让容器按钮正确显示”；CDM 样式配方见 `技术事实-I-实测与判定.md` 的 I21/I22。

## D1. 按钮必须自己 `SetSize`；`updateMode` **不是**必需

- **现象**：按钮不显示。
- **真因**（2026-12-04 对照实验）：池化按钮**没有固有尺寸**，不调 `button:SetSize` 就是 0×0，截图什么都看不到。
- **不是原因**：`updateMode`。A（不传）/ B（Assignment）/ C（Update）三种都能正常填充；区别只在“有没有设尺寸”——F（不设）不可见、G（设了）可见。
- **方案**：
  ```lua
  button:SetSize(size, size)
  button:SetPoint(...)        -- slot 不参与流式布局，必须自己锚
  button:SetIcon(texture)     -- 把画布交给容器
  ```
- **证据**：2026-12-03 首次误判；2026-12-04 对照实验推翻。

## D2. `button:SetIcon(tex)` 是“把画布交给容器”

- **事实**：容器匹配到光环后，会把图标贴图写进这块纹理；不调用则永远透明。
- **代码**：`Native.lua` 的 `ApplyClientIconStyle`。

## D3. `updateMode` 是容器内部的更新标记，不是 `AddAuraGroup` 的参数

- **真相**（暴雪源码 `Blizzard_CustomAuraButton.lua`）：容器每次更新按钮时自己传入：
  - `OnAuraInstanceAssigned` → `ApplyAuraInstance(..., Assignment)`
  - `OnAuraInstanceUpdated` → `ApplyAuraInstance(..., Update)`
  - `OnAuraInstanceCleared` → `ApplyAuraInstance(nil, nil, Assignment)`
- **它影响什么**：

  | 行为 | Assignment | Update |
  |---|---|---|
  | 冷却框清零（clearIfZero） | true | false |
  | 进度条插值 | Immediate | 平滑 |
  | 光环赋值动画 | 播放 | 不播 |
  | Pandemic 动画 | 视为新一轮 | 只在翻转时切换 |

- **结论**：它不是插件可配置项；写进 `AddAuraGroup` 的 options 属于未知字段，**被静默忽略**（已从 `Native.lua` 删除）。
- **来源**：https://raw.githubusercontent.com/Gethe/wow-ui-source/ptr/Interface/AddOns/Blizzard_AuraContainer/Blizzard_CustomAuraButton.lua

## D4. `SetAuraGroupLayout` 的真实字段（已确认）

暴雪源码的校验白名单（`ValidateAuraGroupLayoutOptions`）：

| 字段 | 类型 | 作用 |
|---|---|---|
| `elementSpacing` | number | 元素间距 |
| `lineSpacing` | number | 行间距 |
| `groupSpacing` | number | 组间距 |
| `groupLineSpacing` | number | 组行间距 |
| `forceNewLine` | boolean | 强制换行 |
| `elementWidth` | number | 元素宽 |
| `elementHeight` | number | 元素高 |
| `layoutIndex` | number | 布局排序索引 |

- 旧代码传的 `spacing` / `horizontalSpacing` / `iconSize` / `isVertical` **全部不合法，被静默忽略**（那段配置一直无效）。
- 布局只管“间距/尺寸/顺序”，**不管图标大小**——图标大小仍由 `button:SetSize` 决定。
- **已落地**：`elementSpacing = 6`、`lineSpacing = 6`、`elementWidth/Height = iconSize`。
- **验证**（2026-12-04）：同组三图标，`elementSpacing = 40` 明显比默认宽 → 字段生效。

## D5. 容器按钮的四条实战约束

1. **池化按钮没有固有尺寸** → 必须 `button:SetSize`；不设，一切为 0 像素、不可见。
2. **访问限制在 `initializeFrame` 返回之后才套用** → 构造时成功不代表战斗中能用（`SetScript` 在按钮内被禁止、逐帧驱动被禁止）。
3. **slot 不参与流式布局**，必须自己锚定；**group 参与**流式布局。
4. 容器可以“代你驱动”注册过的控件：`SetIcon` / `SetDurationCooldown` / `SetDurationText` / `SetDurationBar` / `SetApplicationCount` / `SetApplicationBar` / `SetSpellName` / `AddPandemicRegion`；而**自己**对容器按钮里的 Cooldown 调 `SetCooldownFromDurationObject` 会被拒（容器内部会替你做）。

## D6. 一个容器只绑一个单位；空槽不占位

- **结论**：目标类必须每只怪一个容器（Ding 不做，target 只跟当前目标）；自身类一个容器绑 `player` 即可。
- `AddAuraGroup` + `SetAuraGroupLayout` 可用；有几个匹配就画几个按钮，**空槽不占位**（track 空的时候没有可见内容）。
- **证据**：2026-12-03/04 实测。
- **代码**：`Native.lua` 的 `CreateFixedContainer`。

## D7. 容器只画图标本身

- **事实**：边框、遮罩、层数、字体都要自己在 `initializeFrame` 里加。
- **影响**：样式全部在 `initializeFrame` 里加；配方见 `技术事实-I-实测与判定.md` 的 I21/I22。

## D8. 遮罩挂在按钮上会把倒计时数字一起裁掉（2026-12-04 实测）

- **现象**：在 `initializeFrame` 里给按钮加 `CreateMaskTexture()`（atlas `UI-HUD-CoolDownManager-Mask`）后，图标正常，但**冷却框的倒计时数字消失**；去掉遮罩立刻恢复。
- **复现**：三组对照（无装饰 / 加扫秒边缘 / 加边框遮罩）→ 只有加遮罩的那组没有数字；单独遮罩、遮罩不加纹理、遮罩挂子 frame 都同样丢数字。
- **正解**：遮罩挂在**图标纹理**上——`icon:AddMaskTexture(mask)`，只裁图标，不碰冷却框的数字。
- **边框**：`UI-HUD-CoolDownManager-IconOverlay` 放在层级更高的子 frame 上（按钮 OVERLAY 层会被图标盖住），外扩 9 像素。
- **扫秒**：用 `UI-HUD-CoolDownManager-Icon-Swipe`；`SetEdgeTexture` 会多出一圈白边，CDM 不靠它，去掉。
- **对照来源**：姓名板 debuff 图标用的是同一套配方（Mask + IconOverlay），可作样式参照。

## D9. 容器按钮拿不到自定义 formatter（2026-12-04 实测；结论已被 C4' 取代）

- **事实**：AuraContainer 按钮上的 `Cooldown` 由容器驱动，`cd:GetCountdownFormatter()` 返回 **nil**，`SetCountdownFormatter` 无效（数字会消失）。
- **两套显示的取整不同**：冷却自带数字**向上**（剩 17.5 → 18）；`SetDurationText` 文字与姓名板一致**向下**，但带单位后缀（如 `17秒`）。
- **原结论**：二者不可兼得——要么带单位后缀，要么比姓名板大 1 秒。
- **现状**：由 C4' 解决——不改 formatter，改用 `SetUseAuraDisplayTime(true)` 切换显示模式，既无单位后缀又与光环计时同步。

## D10. 鼠标提示由客户端独占：插件只能关、不能开（2026-12-14 调研）

- **来源**：提示完全由客户端 C++/私有 mixin 生成（`AuraButtonPrivateMixin:OnEnter_Intrinsic` → `ShouldShowTooltip` → `ShowTooltip` → `PopulateTooltip`，见暴雪源码 `Blizzard_AuraContainer/Blizzard_AuraButton.lua`）。按钮是 forbidden object：Lua 侧看不到这些私有方法（实测 `PopulateTooltip`/`ShowTooltip` 不存在，`GetScript("OnEnter")=nil`）。
- **插不进手**：在 `initializeFrame` 里给按钮挂 `OnEnter`/`OnLeave` 会被拒：
  `Button:SetScript(): Cannot assign script handler for 'onenter' (cannot replace a forbidden script handler)` + `Lua Taint: *** ForceTaint_Strong ***`；从外部对已创建按钮调用也是同一原文。**不要再试 SetScript。**
- **提示有无与战斗、机密级别无关**：
  - 用户实测：疾跑/闪避在战斗中与脱战都有提示；闷棍脱战也没有；
  - `C_Secrets.GetSpellAuraSecrecy` 对全部 track/target 候选法术都返回 `ContextuallySecret`（`ShouldSpellAuraBeSecret=false`），不构成差异；
  - `C_TooltipInfo.GetSpellByID` 对 1324482（闷棍）等全部候选都有内容，`GameTooltip:SetSpellByID` 在自建 Frame 上可用 → 不是“缺法术数据”。
- **当时（2026-12-14）观察到**：track 里只有普通自身 buff（疾跑 `2983/8696/11305`、闪避 `5277`）有原生提示；隐藏 helper 光环及 target 的偷袭 `1833` 都没有。当时的 main/sub（现 skill 区域）是自建 Frame（没开鼠标、没有提示脚本），**结构上就没有提示**。客户端内部判定（C++）未知，手册未暴露。2026-12-18 重构后 track 已移出肾击、target 新增肾击，提示结论未重新验证。
- **允许的接口（全部与提示相关的）**：
  - `AuraButton`：`SetTooltipAnchorPoint`（位置）、`SetHideTooltipInCombat`（只覆盖战斗内）、`SetCancelAuraButtons`（点击取消光环）；
  - 全局样式：`AuraContainerUtil.SetTooltipNineSlice / SetTooltipTextureSlice / SetTooltipBackdrop`（只改外观）；
  - `AddAuraGroup` 的合法 options（`templateNames/initializeFrame/candidateFilters/layout/maxFrameCount/sortMethod`）**没有 tooltip 开关**；官方 C API 手册也没有 AuraButton/Container 的 Lua 方法。
- **“全部不显示”的候选**：`button:EnableMouse(false)`（或 `SetMouseMotionEnabled(false)`，`EnableMouse` 收录于手册 `SimpleScriptRegionAPI`）。原理：鼠标移动事件进不来 → intrinsic `OnEnter` 不触发 → 不弹提示。
  - **验证状态**：只在临时同模板容器的 `initializeFrame` 里验证“可调用、无报错”。**悬停是否真的没提示、Ding 真实按钮上是否允许、战斗中新建批次是否被拒，均未验证**；改代码前必须先实测。
- **“全部显示”不可行**：按钮脚本不可替换；隐藏光环的身份（`auraInstanceID`/`spellId`）在受限上下文读不到（按钮 `IsShown()`/`GetPoint()` 实测返回 `<secret>`），自建 overlay 也无法定位/识别。
- **FA 参考**：`_ref/FA/ForeverAuras` 是完整的 ForeverAuras 1.4.78 源码（另有 `ForeverAurasOptions` 等子目录；游戏 `Interface\AddOns` 未安装 ForeverAuras）。FA 图标是自绘框体：`RegionTypes/Icon.lua` 用自建 `tooltipFrame` 的 `OnEnter` → `Private.ShowMouseoverTooltip` → `GenericTrigger.SetToolTip`，后者调 `GameTooltip:SetSpellByID` / `SetUnitBuffByAuraInstanceID` 等；和客户端 AuraButton 的私有 mixin 不是一套，管不到 AuraButton。
