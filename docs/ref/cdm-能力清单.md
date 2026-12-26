# 暴雪原生 CDM（Cooldown Manager）能力清单

> 基于官方 API 手册 + ForeverAuras `CooldownViewer*.lua / CDM*.lua` 核对；实测客户端 **1.60.1.71346**，版本更新时复核。
> 结论先行：CDM 是「按法术清单列出的冷却/光环图标与进度条」，**没有任何条件逻辑**，这正是我们的补全空间。

---

## 一、四个原生视图（frame）

| 全局 frame | 内容 | 我们的用途 |
|---|---|---|
| `EssentialCooldownViewer` | 主要技能冷却 | 只读：扫 `itemFramePool` 找绞喉 frame |
| `UtilityCooldownViewer` | 功能性技能冷却 | 同上（扫池） |
| `BuffIconCooldownViewer` | 被跟踪光环（图标） | 同上（扫池） |
| `BuffBarCooldownViewer` | 被跟踪光环（进度条） | 绞喉条目 `200242` 属于这类 |

- **注意 `isActive` 语义**：Essential/Utility 的技能冷却项同样能显示目标 debuff 的冷却刷/倒计时，四类 item 都会写 `auraDataUnit`；匹配到的绞喉/割裂 frame 统一以 `auraDataUnit == "target"` 判目标 debuff。`isActive` 在 Essential/Utility 只表示条目已配置，在 BuffIcon/BuffBar 才表示被跟踪光环活跃状态，不参与统一判据。详见 `docs/ref/技术事实-I-实测与判定.md` I25。

- 总开关 CVar：`cooldownViewerEnabled`
- 编辑模式 system：`Enum.EditModeSystem.CooldownViewer`（**固定枚举，插件不能新增 system**）
- 布局持久化：`C_CooldownViewer.GetLayoutData()` / `SetLayoutData(blob)`（一个不透明字符串，Myslot 用它做布局导入导出）

## 二、API 面

### 函数

| 函数 | 签名 | 说明 |
|---|---|---|
| `GetLayoutData` | `()` → `string` | 取整个 CDM 布局 |
| `SetLayoutData` | `(string)` | 写回布局（会触发 Blizzard 重载） |
| `GetCooldownViewerCategorySet` | `(category, allowUnlearned)` → `table<cooldownID>` | 按类别取条目 |
| `GetCooldownViewerCooldownInfo` | `(cooldownID)` → `CooldownViewerCooldown` | 取单条信息，**可能返回 nil** |
| `GetGroupBuffItems` | `()` → `table<GroupBuffItem>` | 团队 buff 列表 |

### 事件

| 事件 | 时机 |
|---|---|
| `COOLDOWN_VIEWER_DATA_LOADED` | CDM 数据就绪（登录/切专精后） |
| `COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED` | 法术被覆盖（如天赋替换） |
| `COOLDOWN_VIEWER_TABLE_HOTFIXED` | 热修表更新 |

### 结构：`CooldownViewerCooldown`

```
cooldownID, spellID, spellCategoryID, overrideSpellID, overrideTooltipSpellID,
equipSlot, buffSlot, linkedSpellIDs[], selfAura, hasAura, charges, isKnown,
isInvisible, flags(CooldownSetSpellFlags), category(CooldownViewerCategory)
```

### 类别枚举 `CooldownViewerCategory`

```
Essential=0, Utility=1, TrackedBuff=2, TrackedBar=3, GroupBuff=4,
SpecAgnosticEssential=5, SpecAgnosticTracked=6, EquipSlotEssential=7, EquipSlotTracked=8
```

## 三、CDM 自己会做的事

- 按「法术清单」显示冷却、充能、剩余时间、光环剩余
- 编辑模式里自由拖拽、缩放、改行列/间距/图标大小
- 追踪 buff / debuff 图标或进度条（TrackedBuff / TrackedBar）
- 团队 buff 聚合（GroupBuff，含 `C_UnitAuras.SetGroupBuffVisualAlerts` 一类视觉提醒）
- 法术覆盖（天赋把 A 换成 B 时自动换图标）
- 装备槽位型冷却（EquipSlot*）
- 关闭设置窗口自动保存（`OnHide` → `CheckSaveCurrentLayout` → `SaveCurrentLayout`）：有实际布局改动（`HasPendingChanges` 且 `isVerboseChange`）时，调用 `UIErrorsFrame:AddExternalWarningMessage(COOLDOWN_VIEWER_SETTINGS_LAYOUT_SAVED_MESSAGE)` 显示黄色系统提示「冷却管理器布局已保存」；纯切换布局时 `isVerboseChange=false`，不提示。这不是确认弹窗；`UIErrorsFrame:AddExternalWarningMessage` 是普通 Lua 方法，可用同一方式从插件调用。依据：客户端 1.60.1.71037 UI 索引与 Gethe `forever` 分支 `734f065` 的 `CooldownViewerSettings.lua`、`UIErrorsFrame.lua`。

## 四、CDM 不做的事（= 我们的补全空间）

| 缺口 | 说明 | 盗贼场景 |
|---|---|---|
| **没有任何条件逻辑** | 不能"只在缺 buff 时显示""只在层数≥N 时高亮" | 毒药没涂 / 切割剩余 <3s |
| **不支持条件逻辑，但支持目标减益** | 12.0 起 CDM 可以跟踪**当前目标**身上的减益（已施加 / 缺失 / 即将过期 / pandemic），但它只做状态显示，不能配阈值或条件；实测见技术事实 I9 | 割裂 / 出血 |
| **没有阈值提醒** | 不能设置"剩余 ≤5 秒变红/发声" | 冲动冷却好了、切割要断 |
| **不做跨技能逻辑** | 不能"两个技能都好了才亮" | 爆发窗口 |
| **排序/分组能力有限** | 只能按它给的布局排 | 我想把"该按的"排最前 |
| **不显示"缺失"状态** | 光环不存在时它不显示任何东西 | 没涂毒就看不见提示 |
| **没有声音/文字** | —— | 低血量/技能就绪提示 |
| **可能被别的插件接管** | 如 EllesmereUI 的 Cooldown Manager 会隐藏原生 viewer、自绘 | 风险：真要兼容得加检测/降级（未做） |

## 五、限制与风险

1. **不能新增"原生"编辑模式 system**：`EditModeSystem` 是固定枚举（ActionBar…CooldownViewer…GamepadMainActionBar），插件无法往枚举里加值。
   **但可以套 LibEditMode 接入编辑模式**：给目标 frame 套 `EditModeSystemSelectionTemplate`（暴雪自己的选中高亮模板），自己维护"当前布局名 → 坐标"的映射；玩家的体验就是"编辑模式里多了一个可拖拽的面板"。做法与取舍见 `docs/ref/编辑模式.md` 一、二。（作者 p3lim，许可宽松：可自由使用/修改/分发。）
2. **taint 风险**：从插件代码调用编辑模式的设置类函数会污染暴雪的光环刷新路径（FA 的 `CDMBackground.lua` 注释明确写了这一点）。我们**只读布局、只挂靠锚点**，不写任何 Edit Mode 设置。
3. **机密值**：`C_Secrets.ShouldCooldownsBeSecret()` 为真时，冷却信息可能不可读；`GetCooldownViewerCooldownInfo` 带 `SecretArguments=AllowedWhenUntainted` 标注。
4. **布局是黑盒字符串**：`GetLayoutData` 返回的内容没有公开 schema，不要解析，只做整体保存/恢复（如需要）。

---

## 六、这条边界在盗贼场景下的落地

目标减益 vs 自身光环、闷棍/凿击/致盲/肾击/偷袭/毒针/绞喉的实测结论见 `技术事实-I-实测与判定.md` 三、四节；实现路线见 `docs/功能说明.md`「三、技能判定」「六、毒药与 CDM」。本文只留 CDM 自身的能力与缺口。
