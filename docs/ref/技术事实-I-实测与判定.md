# 技术事实 I. 实测与判定

> 索引：`docs/ref/技术事实.md`；本文件收所有“实测/源码核对”类结论，按主题分节，编号连续。
> 每条只留：结论 → 原因 → 现在的做法/代码位置。

## 一、读取限制

### I1. `UNIT_AURA` 只能告诉我们“变了”

- **脱战**：`{ addedAuras, removedAuraInstanceIDs, isFullUpdate = false }`，可读。
- **战斗中**：`isFullUpdate = <secret>`（访问报错）；`addedAuras` / `removedAuraInstanceIDs` 仍是 table，但里面是机密数据。
- **结论**：不要解析载荷内容；事件到了就触发刷新，具体状态交给客户端容器/冷却 API。
- **证据**：游戏内实测 2026-12-03。

### I2. 等级光环没有 `baseSpellId`，必须逐级查

- `AuraData` 24 个字段里没有 base 字段；`C_Spell.GetBaseSpell` 对闷棍/凿击各等级都返回自身（1776→1776、11297→11297）。
- **结论**：一个法术的多个等级要逐个 ID 查（容器候选列表就是把各等级都列进去）。
- **证据**：实测 2026-12-04。

### I3. 两套原生倒计时格式在分钟级一致

- 同一 buff（剩 184.68 秒）：冷却框自带数字 `4m`，`SetDurationText` 文字也是 `4m`；秒级差异未复现（早期“差 1 秒”更可能是取样时间差）。
- **结论**：**用客户端自带数字**（`SetHideCountdownNumbers(false)`），不再自己挂文字；取整差异见 C4'。
- **证据**：实测 2026-12-04。

## 二、判定

### I4. 学会判定用 `IsSpellKnown`

- `IsSpellKnown` 是全局函数（手册里写 `C_SpellBook.IsSpellKnown`），返回 bool；多等级一个一个查，任意一个会就算会。
- 实测：刺击 1329283=false、1329549=true；预谋 14183=true；冷血 14177 / 毒针 1329328 在当前 spec 下 false。
- 光环/天赋类规则的学会判定要单独给 `learnedSpell`（目前只有毒药 `2842`）。
- 切天赋后重建：`SPELLS_CHANGED` / `TRAIT_CONFIG_UPDATED` / `PLAYER_TALENT_UPDATE`。
- **代码**：`Core.IsRuleLearned`、`Core.RefreshLearned`。

### I5. ready 条件的四个布尔都可靠

- `UnitAffectingCombat` / `UnitExists` / `UnitCanAttack` / `UnitIsDeadOrGhost` 都返回 bool，脱战实测正常（战斗中只用来决定“要不要显示”，不做运算）。
- 规则级 `rule.ready` 可覆盖默认：预谋/冷血 `combat="all"`，sub 三条冷却 `combat="out"`，其余默认“战斗中”。
- **代码**：`Core.AreReadyConditionsMet`。

### I6. GCD 与 `isOnGCD`（关键坑）

- GCD 期间 `C_Spell.GetSpellCooldown(id).isActive` **也是 true**，直接按它判断会把“只有 GCD”误判成“技能冷却中”。
- `SpellCooldownInfo.isOnGCD` 是三态字段（`true` 只有 GCD / `false` 真实冷却 / `nil` 无冷却），非机密；**但它只在 `SPELL_UPDATE_COOLDOWN` 处理期间有值**，事件外读一律 nil（早期探针都在事件外读，才误判“没有这个字段”）。
- 战斗中 duration 对象是 secret，`ignoreGCD` 读不了。
- **现在的做法**（同 FA 的 `UpdateSpellCooldownGCD`）：
  1. `SPELL_UPDATE_COOLDOWN` 里把 `isOnGCD` 缓存进 `ns.gcdCache[spellId]`；
  2. `IsRuleReady`：`isActive=false` → 就绪；`isActive=true` → 先看 `GetSpellCooldownDuration(id, true):IsZero()`；
  3. 读不到 → 用缓存 `isOnGCD == true`；
  4. 不用阈值、不猜时间。
- **代码**：`Core.UpdateCooldownGCD`、`Core.IsRuleReady`；参考 `_ref/FA/ForeverAuras/SpellCooldown.lua`。

### I7. 条件触发类 ready：`IsSpellUsable` 不含冷却

- `C_Spell.IsSpellUsable(id)` 返回 `isUsable, insufficientPower`，含反应条件/资源，**不含冷却**。
- 还击用 `available = { type = "spellUsable", spell = 14251 }`：先过 `available`，再走同一套冷却/GCD 判断（不是技能特判）。
- **代码**：`Core.IsRuleReady` 开头的 `available` 分支。

### I8. 冷血的 `armedAura`

- 冷血 14177 释放后先生成自身 buff，消耗后才进冷却；只查冷却会让 main 的 ready 图标按完不消失。
- 用 `C_Spell.IsSpellUsable(14177)` 判断“当前能否施放”：buff 在时 false、进冷却时 false、冷却结束 true。
- 它只回答“能不能放”，不区分 buff/冷却/沉默；冷却本身仍由 `GetSpellCooldown` 判。
- 战斗中读不到玩家光环（`GetPlayerAuraBySpellID` 受限、`GetCooldownAuraBySpellID` 返回 nil），所以不用光环检测。
- **代码**：`Core.IsRuleReady` 的 `armedAura` 分支。
- **2026-12-20 更新**：`ready` 模式默认 `usable = true` 后，`cold_blood_ready` 特判已删除；冷血就绪由通用默认 `usable` 检查一次 `C_Spell.IsSpellUsable(14177)`。

## 三、AuraContainer 实测

### I9. CDM 条目分两类：目标减益 / 自身光环

- **目标光环**（`selfAura=false`、`hasAura=true`）：割裂 `200247`、出血 `200240`，只跟**当前目标**，切换即缺失。
- **自身光环**（`selfAura=true`、`hasAura=false`）：闷棍 `200232`、凿击 `200223`，跟的是**玩家身上**的隐藏辅助 buff，切目标/没目标都不消失。
- 辅助法术不在技能书、非有害、`IsSpellKnown=false`：凿击 `1324481`、闷棍 `1324482-4`、致盲 `1324477`、肾击 `1324474/5`。
- **证据**：实测 2026-12-07。

### I10. 闷棍 = 玩家自身隐藏 buff `1324484`

- 命中后玩家身上出现 helpful 自身 buff「闷棍」`1324484`（3 级，45 秒），与目标 `11297` 的剩余逐秒一致；目标身上没有它；到期同时消失。
- CDM 的闷棍条目 `200232 isKnown=false`（CDM 用 `1324482-4` 判学会，技能书是 `11297`），所以 CDM 里配置不上——`track` 容器就是为了补这个。

### I11. 凿击 = 玩家自身隐藏 buff `1324481`

- 探针实测：命中后 CDM `200223` 的 frame `isActive=true`、`auraDataUnit=player`，约 4 秒后隐藏；中途 `target=nil` 仍显示；其他技能不触发。
- 战斗中 `auraInstanceID`、缓存 spell/duration 都是 secret，能读的只有 `auraDataUnit`、`isActive`。

### I12. 容器能显示隐藏光环

- 固定 `player` 容器 + `filter = "HELPFUL|INCLUDE_NAME_PLATE_ONLY"` + 候选 `1324484/1324481`：脱战/战斗中都能显示，破控或到期即消失，倒计时由容器自己画。
- 默认 `HELPFUL` 看不到隐藏光环，**必须带 `INCLUDE_NAME_PLATE_ONLY`**。
- 结论：不需要 CDM 配置，也不需要读秒数。
- **证据**：实测 2026-12-07。

### I13. 致盲/肾击可进容器，偷袭不行

- 致盲 `2094` → 自身 `1324477`，容器显示，倒计时 9 秒。
- 肾击 `408/8643` → 自身 `1324474/1324475`，容器显示，倒计时 2 秒（实际时长看连击点）。
- 偷袭 `1833` → 容器无图标；扫 `1324000–1325200` 没有对应 helper，只能走目标路径（见 I16）。
- 低等级 helper 未逐级验证。

### I14. 容器能显示普通自身 buff，战斗中照常

- 临时容器 `HELPFUL|INCLUDE_NAME_PLATE_ONLY` + 候选 `2983/8696/11305/5277`、绑 `player`：战斗中放疾跑，图标正常出现。
- `INCLUDE_NAME_PLATE_ONLY` 不是“只显示隐藏光环”，普通 helpful 增益同样被匹配。
- 剩余时间读不到（机密），也不需要读——这就是 track 能把隐藏光环和普通 buff 混排的原因。
- **证据**：实测 2026-12-09。

### I15. 一个容器可同时显示多个图标

- 闷棍 + 致盲（不同怪）同时出现两个图标，闷棍 + 凿击同样。
- 结论：单容器多图标成立，不需要每技能一个容器；顺序按容器默认排序。

### I16. target 容器（`HARMFUL|PLAYER`）显示偷袭

- 固定 `target` 容器、候选 `1833`：对当前目标放偷袭显示图标 + 3 秒倒计时；昏迷结束/切目标即空。
- “只认自己上的”由 `HARMFUL|PLAYER` 保证（未用第二个盗贼实测“别人上的不显示”）。
- 不做 GUID 记录、不做跨目标记忆。

### I17. 毒针 `1310703` 可进 track

- 毒针是普通 helpful 自身 buff（6 秒，毒药伤害/上毒几率加成），不是隐藏 helper；track 容器能显示，截图倒计时 5 秒。
- 不需要为它单独拆 group/filter。

## 四、CDM 绞喉与毒药

### I18. 绞喉 frame `200242` 常驻

- `200242`（BuffBar，spell `11289`，linked `703/8631/8632/8633/11289/11290`）的 item frame 在 CDM 里**一直存在**，没有绞喉时 `isActive=false`。
- 上绞喉 → `isActive=true`、`auraDataUnit=target`；切到无绞喉目标 → `false`/`nil`；切回 → `true`；结束/移除 → `false`。
- `IsShown` 在战斗中/未激活时可能是 secret 或调用报错，**不可靠**；只读 `isActive`/`auraDataUnit`。
- 把绞喉条目从 CDM 移除并保存 → frame 变 0；恢复并保存 → 回到 1；`C_CooldownViewer.SetLayoutData` 在保存时触发。
- **代码**：`Core.lua` 的 `FindGarroteFrame`（本地）/ `Core.GetCDMState`。

### I19. 涂毒事件：cast 有、装备变化没有

- 涂毒触发 `UNIT_SPELLCAST_START` / `UNIT_SPELLCAST_SUCCEEDED`，`spellID` 是毒药施放法术（`11338` 速效 IV、`11355` 致命 III）；随后才有 `BAG_UPDATE*` / `ITEM_COUNT_CHANGED`。
- **`PLAYER_EQUIPMENT_CHANGED` 不触发**，只监听装备变化会等很久。
- 施放成功早于武器附魔数据更新（曾试监听 cast + 法术名、再加 `UNIT_INVENTORY_CHANGED`，都只是增加复杂度）。
- **2026-12-23 实机探针（build 1.60.1.71619）**：主手先涂、副手后涂，各触发一次 `WEAPON_ENCHANT_CHANGED`（无载荷）；事件回调内 `C_Item.GetWeaponEnchantInfo` 已读到新值（主手 `enchantID=624`、`timeLeft=1800000`、`charges=150`；副手 `627`、`1800000`、`240`）。同一时间戳 `BAG_UPDATE_DELAYED` 也触发，`UNIT_INVENTORY_CHANGED` 的 `enchantID` 已是新值但 `timeLeft=0`；`PLAYER_EQUIPMENT_CHANGED`、`WEAPON_SLOT_CHANGED` 未触发；`UNIT_SPELLCAST_SUCCEEDED` 太早仍是旧附魔。用户 `/reload` 后确认新毒药提醒行为正常。
- **定稿（2026-12-23 更新）**：不监控涂毒施法；毒药改监听 `WEAPON_ENCHANT_CHANGED`（主副手涂毒已实机确认）；不再监听 `BAG_UPDATE_DELAYED`；保留目标变化与主副手装备变化。

### I20. 毒药读取与 `enchantID` 白名单

- `C_Item.GetWeaponEnchantInfo(slot)` 返回**一张表**（每槽 2 条：`[1]` 是 Temporary 空记录、`[2]` 才是 Imbue），字段 `hasEnchant / enchantType / timeLeft(毫秒) / charges / enchantID / enchantIconID`。
- 只认 `Imbue(3)` + 白名单，`Temporary` 不算。
- 实测样例：**623 = 速效 IV**、**624 = 速效 V**（2026-12-11 主手实测，`enchantIconID=132273`）、**626 = 致命 III**、**627 = 致命 IV**（2026-12-14 副手实测：`GetWeaponEnchantInfo` 返回表里 `[2].enchantID=627`、`enchantIconID=132290`，tooltip 为「致命毒药 IV」）。2026-12-18 起，完整 25 个附魔 ID 由 `tools/ids.py poison` 从客户端 DB2 关系链生成（见 J3），不再手工逐个补。2026-12-18 build 71542 实机涂毒验证：主手致伤毒药 II 的 `enchantID=704` 命中白名单（见 J3）。
- **武器附魔 ID ≠ 法术 ID**：`11338`/`11355` 是涂毒施放法术；`C_Spell.GetSpellInfo(624)` 返回“心灵之火”，不能反查附魔名。
- 战斗实测主副手字段可读、不是 secret；读取时仍 `pcall` + `issecretvalue` 保护。
- **代码**：`Core.UpdatePoisonState`。

## 五、样式

### I21. CDM 图标配方（自绘图标与客户端绘制图标共用）

- CDM mask/overlay 用 **atlas**：`UI-HUD-CoolDownManager-Mask` / `-IconOverlay`；直接 `SetTexture(fileID)` 只会出现顶部白条/底部黄线。
- 遮罩要挂在**图标纹理**上（`icon:AddMaskTexture`），挂按钮会把倒计时数字一起裁掉。
- 边框 overlay 放在比 host 大一圈的子 frame 上（按钮 OVERLAY 层会被图标盖住），外扩 9 像素。
- 扫秒用 `UI-HUD-CoolDownManager-Icon-Swipe`；颜色跟 CDM 常量——光环用 `ITEM_AURA_COLOR`（金）、其余用 `ITEM_COOLDOWN_COLOR`；`SetEdgeTexture` 会多一圈白边，CDM 不靠它。
- **代码**：`Native.lua` 的 `BuildIconLayers`。

### I22. 扫秒方向语义（2026-12-04 定稿）

- **光环（剩余多久）**：由亮变暗（暗 = 已过）→ `SetReverse(true)`。
- **冷却（还有多久好）**：由暗变亮（亮 = 已过）→ `SetReverse(false)`。
- 两者方向相反，不要统一。

## 六、死亡印记 / 绞喉的客户端事实（2026-12-20，build 71542）

### I23. 战斗中的连击点可读，变化事件含 `COMBO_POINTS`

- 55 级盗贼实测：战斗中 `UnitPower("player", Enum.PowerType.ComboPoints)` 始终返回**非 secret 数字**，从 0 到 5 并消耗回 0；`UnitPowerMax(..., ComboPoints)=5`。`C_Secrets.GetPowerTypeSecrecy(ComboPoints)=0`（`NeverSecret`），`ShouldUnitPowerBeSecret("player", ComboPoints)=false`。
- 同一时段能量是 secret：`GetPowerTypeSecrecy(Energy)=2`、`ShouldUnitPowerBeSecret("player", Energy)=true`；新方案不直接读能量。
- `GetComboPoints("player","target")` 会滞后：消耗后出现 `UnitPower=0` 但 `GetComboPoints=5` 的瞬间，切换目标时还会 `UnitPower=1 / GetComboPoints=0`。**连击点主数据用 `UnitPower`，不要用 `GetComboPoints`。**
- 精简观察器（120 条环形、不丢弃）记录了战斗中 0→1→3→4→5→0：每次 CP 变化都收到 `UNIT_POWER_FREQUENT` 和 `UNIT_POWER_UPDATE`，第二项载荷均为 `"COMBO_POINTS"`；两者都带新 CP 值，`GetComboPoints` 偶有滞后。**Ding 只需听 `UNIT_POWER_FREQUENT` 并过滤 `COMBO_POINTS`，无需额外注册 `UNIT_POWER_UPDATE`。** 早先“FREQUENT 可能缺事件”的现象来自旧观察器满 300 条后停止写入，不是客户端漏发。

### I24. 鬼魅免潜行后绞喉 `IsSpellUsable` 为真，可直接复用还击逻辑

- 战斗内、非潜行、目标可攻击时，施放鬼魅攻击 `14278` 前 `C_Spell.IsSpellUsable(11290)` 为 `false,false`；施放后的快照为 `true,false`（未出现 `noPower`）。随后**不潜行施放绞喉 `11290` 成功**，成功事件时仍是 `true,false`；绞喉施放后恢复 `false,false`。
- 结论：**绞喉的“当前能不能放”直接复用还击的 `usable=true` / `C_Spell.IsSpellUsable`，不需要另查鬼魅光环或 CDM 特效。** 当前 `Rules.lua` 即此实现。
- 对照：CDM 的鬼魅技能条目（`EssentialCooldownViewer`、`cooldownID=200236`、spell `14278`）战斗内 `isActive` 始终为 true，只有 `auraDataUnit` 在 `nil→player→nil` 短暂变化，**不是可靠的特效存在信号**；没有查到 `1329326` 的 CDM frame。战斗内直接查 `GetPlayerAuraBySpellID(14278/1329326)` 为 nil、`GetUnitAuras("player", ...)` 报 `ForceTaint_Strong`，**不能把 nil/报错当作光环不存在**。这两条备选未采用。

### I25. Essential/Utility 技能 frame 也能监控目标 debuff

- 70425 源码：`CooldownViewerCooldownItemMixin:RefreshData()` 同样调用 `RefreshAuraInstance()`；`CheckCacheCooldownValuesFromAura()` 在 `GetAuraDataCached()` 非空时用光环 duration 显示冷却刷/倒计时。没有光环时图标仍保留，只是不显示光环冷却刷。因此玩家可以把绞喉/割裂放在 Essential/Utility 里监控目标 debuff。
- 四类 item 的 `RefreshData()` 都会调用 `RefreshAuraInstance()`：共用 `GetAuraData()` 只取当前活跃且关联匹配的光环，找到就设置 `auraDataUnit` 为 `"player"` 或 `"target"`，找不到就清成 `nil`。所以对匹配到的绞喉/割裂 frame，**统一用 `auraDataUnit == "target"` 判定目标 debuff，不分 viewer**。
- `isActive` 的语义不同：Essential/Utility 走基类 `ShouldBeActive()`（`cooldownID ~= nil`，只说明条目已配置）；BuffIcon/BuffBar 的 `ShouldBeActive()` 才检查被跟踪光环是否还在。统一判目标 debuff 不读 `isActive`。
- 战斗中 `auraDataUnit` 可读、不是 secret：I11 记录 CDM frame 战斗中 `auraDataUnit`、`isActive` 可读，而 `auraInstanceID`、缓存 spell/duration 是 secret；I24 更直接在 `EssentialCooldownViewer` 的 `200236` 上战斗内观察到 `auraDataUnit` 的 `nil→player→nil` 变化。Utility 与 Essential 共用 `CooldownViewerCooldownItemMixin`。
- 代码：`Core.lua` 的 `ReadCDMActive(frame, expectedUnit)` 只读 `auraDataUnit`（绞喉/割裂 expectedUnit 为 `"target"`，切割为 `"player"`）；`FindDebuffFrame` 仍只返回 frame，缓存不记 viewer。离线用例覆盖四类 viewer：`isActive=true` 且 `auraDataUnit=nil` 不算，`auraDataUnit="target"` 才算（含 BuffBar isActive=false 的反向用例）。2026-12-22 用户实机验收通过：实战中绞喉/割裂的 CDM 缺失提醒显示正常，四类 viewer 与切目标场景的 `auraDataUnit == "target"` 判据均通过，`isActive` 不参与判定。

### I26. 靴中剑天赋等级读取（DB2 + 71542 非战斗实机）

- 客户端 DB2（1.60.1.71542）：潜行者职业树 `1111`；靴中剑 `TraitNode` `105750` → `TraitNodeXTraitNodeEntry` `127946`（`TraitNodeEntryID=130479`）→ `TraitNodeEntry` `130479`（`TraitDefinitionID=135280`、`MaxRanks=5`）；`TraitDefinition 135280` 的 `SpellID=1329286`。
- **71542 非战斗实机**：`C_Traits.GetConfigIDByTreeID(1111)` 返回 **nil**，不能用于取当前配置；`C_ClassTalents.GetActiveConfigID()` 返回 `1240266`（number，非 secret），`C_Traits.GetConfigInfo(1240266).treeIDs={1111}`；`C_Traits.GetNodeInfo(1240266, 105750)` 可读，`ranksPurchased=5`、`maxRanks=5`、`activeRank=5`、`currentRank=5`，均非 secret。当前角色靴中剑 5/5。
- `C_Traits.GetNodeInfo` 以错误 configID 调用会报 `bad argument #1 ... Usage: local nodeInfo = C_Traits.GetNodeInfo(configID, nodeID)`。
- **后续验收（2026-12-24 用户实机确认）**：战斗内读取以及 `TRAIT_CONFIG_UPDATED` / `PLAYER_TALENT_UPDATE` 投递已随刺击验收通过。代码优先用 `C_ClassTalents.GetActiveConfigID()`，`C_Traits.GetConfigIDByTreeID` 只作后备。

### I27. 切割（Slice and Dice）CDM 条目与自身光环（71542 只读实机）

- 工坊只读实机（2026-12-22，build 1.60.1.71542）：用 `C_CooldownViewer.GetCooldownViewerCategorySet` 扫描非负类别，找到两条切割 CDM 条目：`200249`（category 0 Essential）与 `200248`（category 2 TrackedBuff）；`spellID` 都是 `6774`，`linkedSpellIDs` 都同时包含 `5171`、`6774`（顺序略有不同），技能名均为「切割」，`selfAura=true`、`hasAura=false`、`isActive` 当前不可靠，未发现仅命中 `5171` 的其他条目。
- 客户端 DB2（1.60.1.71542）：`SkillLineAbility` 中潜行者（ClassMask 8、SkillLine 253）的切割只有 `5171`（等级 1）和 `6774`（等级 2，`SupercedesSpell=5171`）；`6434` 同名但没有 SkillLineAbility，不能加入技能池。两个强效等级都把攻击速度光环施加给施法者自身（`EffectAura=319`，`ImplicitTarget_0=1`），是自身增益，不是目标减益。
- 结论：切割监控的 CDM 状态读 `auraDataUnit == "player"`，不能用 `"target"`；`Core.lua` 的 `SLICE_AND_DICE`（`cooldownID=200249`，同时按 `spellID/linkedSpellIDs` 匹配，兜底命中 `200248`）独立缓存/重试。`isActive` 不参与判定；实机只读时 `hasAura=false`；相关显示验收已于 2026-12-24 通过用户实机验收。

### I28. 肾击 targetdebuff 实战验收（2026-12-22）

- 用户实战：对目标施放肾击后，目标区域的「肾击 · 目标」显示；效果结束/被驱散后消失；切到没有肾击的目标隐藏，切回仍有肾击的目标重新显示。
- 结论：`Rules.lua` 的肾击 `targetdebuff` 用 `auraIDs = { 408, 8643 }` 可用，原「待实测后修正」注释已删除。I13 记录的 `1324474/1324475` 是当时自身隐藏 helper 路径的观察；当前目标区域直接用施放法术 ID `408/8643` 已被实战验证。

### I29. 潜行者天赋分支、点数与切换事件实测（71542，2026-12-22）

- **不能用常规专精/英雄天赋 API 区分三块**：`C_SpecializationInfo.GetSpecialization()` 返回 `1`，`C_SpecializationInfo.GetSpecializationInfo(1)` 返回 `specId=1488`、`name=潜行者`；索引 `2–4` 返回 `specId=0`、`name=nil`；全局 `GetSpecialization` / `GetSpecializationInfo` 为 `nil`。`C_ClassTalents.GetActiveHeroTalentSpec()` 返回 `nil`，`GetHeroTalentSpecsForClassSpec(1240266, 1488)` 无返回值；天赋树 `1111` 的 54 个节点中没有 `SubTreeSelection`（type 3），也没有非空 `subTreeID` / `subTreeActive`。
- **当前角色配置**：`C_ClassTalents.GetActiveConfigID()` 返回非 secret 的 `1240266`；`C_Traits.GetConfigInfo(1240266)` 为 `name=潜行者`、`type=4`（CamelotCombat）、`treeIDs={1111}`。另有 `7336920`（同样 name=潜行者）与 `1240457`（Generic，空 name）。`C_ClassTalents.GetConfigIDsBySpecID(1488)` 返回空表，与 `C_Traits.GetConfigsByType` 列出的配置不一致，不可靠。
- **三块节点**：树 `1111` 的 54 个节点都是单 entry，`ranksPurchased` 可读且非 secret。按 `posX` 明确分成三块（块内 4 列、x 间隔 600；跨块跳跃约 2200）：左块 `x=1020–2820` 17 个节点（冷血、毒针、毁伤、强化毒药等）对应 `skillGroups` 的 **奇袭**；中块 `x=5020–6820` 19 个节点（还击、剑刃乱舞、冲动、双武器专精等）对应 **战斗**；右块 `x=9080–10880` 18 个节点（预谋、鬼魅攻击、死亡印记、靴中剑、伺机待发等）对应 **敏锐**。当时节点 ID 清单登记在 `Rules.lua` 的 `ROGUE.skillGroups[*].talentNodeIDs`（17/19/18，共 54 个不重复），该静态清单已随 2026-12-23 的动态分组改造删除（见 I30）。
- **当次点数**：逐节点读取 `C_Traits.GetNodeInfo(1240266, nodeID).ranksPurchased` 求和，奇袭 0、战斗 16、敏锐 31，总计 47 点（21 个节点已点）。因此按“投入点数倒序、同分按左→中→右”得到 **通用 → 敏锐 → 战斗 → 奇袭**；用户真机验收确认顺序和切换天赋重排正常。
- **读取耗时（只读基准 20 次）**：遍历树 `1111` 的节点，每次 `pcall(C_Traits.GetNodeInfo, 1240266, nodeID)` 并累加 `ranksPurchased`：平均 `0.6342 ms`、中位 `0.6126 ms`、范围 `0.4714–0.9622 ms`，首次预热 `1.1384 ms`；累加始终 47，无 error、无 secret。顺序重算只在 `ADDON_LOADED` / `PLAYER_LOGIN` 和天赋事件后发生，结果进内存缓存；`C.Open()`、`Refresh()`、`BuildSkillPool` 不再读这些节点。
- **一次切换天赋的只读事件探针（同一时间戳 `GetTime()=51018.081`）**：`PLAYER_TALENT_UPDATE`、`ACTIVE_COMBAT_CONFIG_CHANGED`、`PLAYER_SPECIALIZATION_CHANGED`、`SPELLS_CHANGED` 各 1 次；`TRAIT_CONFIG_UPDATED`、`TRAIT_NODE_CHANGED`、`TRAIT_NODE_CHANGED_PARTIAL`、`TRAIT_TREE_CHANGED`、`TRAIT_CONFIG_LIST_UPDATED`、`ACTIVE_PLAYER_SPECIALIZATION_CHANGED`、`TRAIT_CONFIG_CREATED`、`TRAIT_CONFIG_DELETED` 均为 0。据此顺序重算只监听 `ACTIVE_COMBAT_CONFIG_CHANGED`（切换已存天赋配置）和 `TRAIT_CONFIG_UPDATED`（同配置内改点保留；本轮切换未触发，改点场景已于后续用户实机验收通过（2026-12-24））；同一帧多事件用 `C_Timer.After(0)` 队列合并成一次计算。`PLAYER_TALENT_UPDATE` / `SPELLS_CHANGED` 只用于原有已学会状态刷新，不重算顺序。

### I30. 天赋组信息与节点归属 API（71619 实测，2026-12-23）

- **组信息可以直接取到**：`C_Traits.GetGroupDisplayInfoByTreeID(1111)` 返回 3 条普通表，字段恰好为 `groupID / treeID / skillLineID / orderIndex / displayName / icon`，值为 `11580 奇袭 orderIndex=0 skillLineID=253 icon=132292`、`11573 战斗 orderIndex=1 skillLineID=38 icon=132090`、`11572 敏锐 orderIndex=2 skillLineID=39 icon=132320`。`displayName` 是普通非 secret 字符串；其余字段也都是非 secret number。`C_ClassTalents.GetActiveConfigID()` 返回 `1240266`（非 secret number）；`C_Traits.GetConfigInfo(1240266)` 的 `name=潜行者`、`type=4`、`treeIDs={1111}`。`C_Traits.GetTreeInfo(1240266, 1111)` 此次 `titleText` 和 `rootNodeID` 都是 nil（不能从树信息取三系名称）。
- **节点归属按展示 groupID 取，不要把 `groupIDs` 整体当成三个分支**：`C_Traits.GetTreeNodes(1111)` 返回 54 个升序节点；全部 `type=0`（Single）、`subTreeID=nil`、`subTreeActive=nil`。每个节点的 `groupIDs` 有 2–6 个元素，全树共出现 36 个不同 groupID（其中只有 11580/11573/11572 是展示组）；每个节点恰好包含这三个展示组 ID 中的一个，另 33 个内部小 group 的成员从不跨块。按展示 groupID 分：奇袭 17 个（x=1020–2820）、战斗 19 个（x=5020–6820）、敏锐 18 个（x=9080–10880），与 `posX` 分块完全一致。因此不用手写节点 ID，也不用 `posX` 猜归属：取 `GetGroupDisplayInfoByTreeID` 的 `groupID` 集合，匹配 `GetNodeInfo(configID, nodeID).groupIDs` 即可。
- **点数读取**：54 个节点的 `ranksPurchased` 均为普通 number 且 `issecretvalue=false`，可正常累加；本次合计 47（奇袭 0 / 战斗 16 / 敏锐 31）。`posX`、`groupIDs` 元素也非 secret。
- **实现**：`Config.lua` 的 `ReadTalentGroups` / `ComputeSkillGroupOrder` 按上述 API 现场计算（只读、不改静态 `Rules.lua`、不落盘），返回 `id/label/points/order` 的派生列表（通用固定第一，其余点数倒序，同分按 API `orderIndex`）；`Rules.lua` 已删除 `skillGroups` 与全部 `talentNodeIDs`，技能 `group` 直接写 `"general"` 或天赋组 ID。只有 `PLAYER_ENTERING_WORLD` 与 `PLAYER_TALENT_UPDATE` 触发 `C.RefreshTalentGroupOrder()`（`C_Timer.After(0)` 合帧）；`ADDON_LOADED` / `PLAYER_LOGIN` / `TRAIT_CONFIG_UPDATED` / `ACTIVE_COMBAT_CONFIG_CHANGED` / `SPELLS_CHANGED` 不触发。读取不完整时保留上次排序。
- **切换配置事件（71619 只读 trace，2026-12-23 约 17:52:40–17:54:40）**：用户切换一次已保存天赋配置并切回，窗口内记录到两簇事件，相隔 6.516 秒。每簇都是 `PLAYER_TALENT_UPDATE`（无参数）、`ACTIVE_COMBAT_CONFIG_CHANGED`（configID 依次为 7336920、1240266）、`PLAYER_SPECIALIZATION_CHANGED`（`"player"`）、`SPELLS_CHANGED`（无参数）各一次；`TRAIT_CONFIG_UPDATED`、`TRAIT_NODE_CHANGED`、`TRAIT_NODE_CHANGED_PARTIAL`、`TRAIT_TREE_CHANGED`、`TRAIT_CONFIG_LIST_UPDATED`、`TRAIT_CONFIG_CREATED/DELETED`、`SELECTED_LOADOUT_CHANGED`、`PLAYER_LEVEL_UP` 等均 0 次。结论：本版本切换已保存天赋配置会触发 `PLAYER_TALENT_UPDATE`，不会触发 `TRAIT_CONFIG_UPDATED`；顺序重算只接 `PLAYER_TALENT_UPDATE`（以及进入世界）与实测一致。**学习/改点天赋**事件投递已于 2026-12-24 通过用户实机验收（见 `测试方法.md`）；`forever_sim` 的 C_Traits/事件均为测试桩，只能验证 Ding 的处理逻辑，不能证明真实客户端的投递。

### I31. 被动天赋的 IsSpellKnown 与 C_Traits（71619 实测，2026-12-25）

- DB2（1.60.1.71542）天赋链：靴中剑 `TraitNode 105750`（TraitTree `1111`）→ `TraitNodeXTraitNodeEntry 127946` → `TraitNodeEntry 130479` → `TraitDefinition 135280` → `SpellID 1329286`（Boot Knife，MaxRanks 5）；夜幕 `TraitNode 105914`（TraitTree `1116`）→ `128111` → `TraitNodeEntry 130644` → `TraitDefinition 135445` → `SpellID 18094`（Nightfall，MaxRanks 2）。
- 71619 盗贼实机：`C_ClassTalents.GetActiveConfigID()` 返回 `1240266`，`C_Traits.GetNodeInfo(1240266, 105750)` 的 `ranksPurchased=5`；全局 `IsSpellKnown(1329286)` 返回 **false**（旧 `Blizzard_DeprecatedSpellBook` 包装），而 `C_SpellBook.IsSpellKnown(1329286)` 返回 **true**；`C_SpellBook.IsSpellInSpellBook` 为 false、`C_SpellBook.IsSpellKnownOrInSpellBook` 为 true。不能拿全局 `IsSpellKnown` 判断被动天赋。
- 实现：技能的 `learnedTalent` 指向职业 `talents` 的 `{treeID, nodeID, maxRank}`；`ns.IsSkillLearned` 有该字段时用 `GetTalentRank(talent)` 的 `ranksPurchased >= 1`，否则仍走 `learnedSpell` / `spells`。术士技能 `shadow_trance`（名称「暗影冥思」）由夜幕天赋 `18094`（被动）解锁，实际追踪的触发增益是暗影冥思 `17941`（Shadow Trance）。
- 毒针（2026-12-26，查询的是 DB2 build `1.60.1.71619`，不是游戏内实测）：`TraitNode 105712`（TraitTree `1111`）→ `TraitNodeXTraitNodeEntry 127908` → `TraitNodeEntry 130441`（`MaxRanks = 1`）→ `TraitDefinition 135242` → `SpellID 1329328`（`SpellName` 英文 Venom，中文「毒针」）；`IsSpellKnown(1329328)=false` 的记录见 `技术事实-J-ID获取.md`。插件最终不把 `1329328` 写入技能的 `spells`：已学会只看天赋节点；技能只保留 `selfbuff` 光环 `1310703`，删掉 `spells` 后 `GetSkillTexture` 回退到该光环。DB2 中 `1329328` 与 `1310703` 的 `SpellIconFileDataID` 同为 `135341`；回退路径由离线 `C_Spell.GetSpellTexture` 桩验证，删除后的客户端图标仍待真机确认。
