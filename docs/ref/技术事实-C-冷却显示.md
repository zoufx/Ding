# 技术事实 C. 冷却显示

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。

### C1. 唯一合法路径：duration 对象

```lua
local d = C_Spell.GetSpellCooldownDuration(spellId, true)  -- 客户端造，可能含机密
cooldown:SetCooldownFromDurationObject(d)                   -- 交给原生框，插件不读
```

- **证据**：手册（`GetSpellCooldownDuration` 标 `AllowedWhenTainted`）+ 游戏内实测（战斗中 `set=true`）。
- **代码**：`Native.lua` 的 `CreateCustomIcon` / `DrawAreas`（自绘图标）；客户端绘制图标由 `ApplyClientIconStyle(clientIcon, ...)` 建。

### C2. 就绪判断用 `isActive`

- **事实**：`isActive` 非机密，语义是“界面是否需要显示冷却”；`false` 即就绪。
- **证据**：手册 + 实测（闪避就绪 false、疾跑冷却 true）。
- **代码**：`Core.IsRuleReady`。

### C3. 按钮上两套数字会叠在一起

- **现象**：同时 `SetDurationCooldown(cd)` 与 `SetDurationText(fs)` → 两个倒计时数字重叠。
- **原因**：冷却框自己会画数字，我们又挂了一套。
- **方案**：二选一。现在用**客户端自带数字**（`cd:SetHideCountdownNumbers(false)`），少一套对象。
- **补充**：两套格式在分钟级一致（见 I3）；秒级取整差异用 `SetUseAuraDisplayTime` 解决（见 C4'）。
- **证据**：游戏内截图（2026-12-04）。

### C4'. 光环与冷却的取整不同：`SetUseAuraDisplayTime`（2026-12-05 结案）

- **现象**：同一个 debuff，姓名板图标显示 41，Ding 图标显示 42（差 1 秒）。
- **原因**：`Cooldown` 控件的数字默认按**冷却语义**取整（向上，剩 41.7 显示 42）；光环计时是**另一套取整**（向下，41.7 显示 41）。
- **方案**：

  ```lua
  cd:SetUseAuraDisplayTime(true)   -- 官方说明：adjust the display logic to stay in sync with aura timers
  ```

- **证据**：
  - 姓名板那个光环图标的冷却框 `GetUseAuraDisplayTime()` 实测为 **true**；
  - 同一个测试冷却框，剩 41.7：`false` → **42**，`true` → **41**；剩 41.0 → 41（稳定向下）；
  - 给 Ding 的光环按钮加上后，同一瞬间与姓名板对比：**35/35**，隔几秒再比：**17/17**。
- **代码**：`Native.BuildIconLayers`（`opts.auraDisplayTime`）、`ApplyClientIconStyle`。
- **注意**：必须在 `initializeFrame` 期间设置（按钮访问限制在它返回后才套用）。
- **补充**：此条推翻 D9 里“取整不可调”的结论——不是调 formatter，而是切换显示模式。

---
