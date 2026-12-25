# 技术事实 B. 光环读取

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。

### B1. 战斗中读不到光环

- **现象**：`Combat=true` 时：
  - `C_UnitAuras.GetUnitAuraBySpellID` **返回 nil（不报错）**；
  - `C_UnitAuras.GetAuraDataByIndex` **抛异常**。
- **原因**：`SecretWhenUnitAuraRestricted`。
- **方案**：
  - 只用 `GetUnitAuraBySpellID`（按 ID 精确取），不要遍历；
  - “读不到”**不能当成“没有”**，要区分 `absent`（确定没有，脱战才可判定）与 `restricted`（读不到）。
- **证据**：游戏内实测（2026-12-03，25 个战斗采样全部读取失败）。
- **现在的做法**：不自己读战斗中的光环，交给 `AuraContainer` 原生渲染（track/target），我们只做固定容器与样式。
- **2026-12-25 补充**：通用 `conditions.auras` 条件只在技能 `combat = "out"`（非战斗）时用 `C_UnitAuras.GetUnitAuraBySpellID(unit, id)` 主动读 player/target 光环；先查 `C_Secrets.ShouldAurasBeSecret()`，API 缺失、读取报错、secret 或受限都按未知，不当作没有。战斗中仍不进入该条件求值，追踪/目标继续交给 `AuraContainer`。

### B2. 插件读不到战斗日志

- **现象**：`CombatLogGetCurrentEventInfo` 不在客户端；`C_CombatLogInternal/Secure.GetCurrentEventInfo` NotInClient；`COMBAT_LOG_EVENT_UNFILTERED` 标 `HasRestrictions`。
- **原因**：客户端去掉了战斗日志给插件的路径。
- **影响**：无法用日志检测“提前结束/破控”；显示交给客户端容器，破控后图标由容器自己消失，我们不需要知道原因。
- **证据**：手册（Interface 16001）。

### B3. 计时本身是准的

- **现象**：早期“倒计时差 1 秒”。
- **原因**：显示四舍五入（25.58 → 26），不是数据不准（实测插件记录 25.58s 与光环 25.58s 一致）。
- **结论**：数据是准的，问题只在显示取整；现在用客户端数字，不再自己画字（见 C3、C4'）。
- **证据**：真机 `run` 采样（2026-12-03）。

### B4. 法术 ID 已验证，不要再怀疑

- **事实**：图鉴/手册的 `spellbook`/`fetch` 与游戏内 `C_Spell.GetSpellIDForSpellIdentifier` 结果一致；施放事件上报的 ID 也在规则列表内。
- **例**：凿击 11285、闷棍 11297、割裂 11273。
- **结论**：出问题先查**战斗限制 / 读取方式 / 绑定渲染**，不要先怀疑 ID。

---
