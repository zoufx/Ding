# 技术事实 A. 安全与机密值（secret）

> 索引：`docs/ref/技术事实.md`；本文件只含这一类。

### A1. 受限状态会让数据变成 `<secret>`

- **现象**：战斗中读取光环/冷却，返回 `<secret>`；用它运算、比较、当表键都会抛 Lua 错。
- **原因**：12.0 引入的机密值机制；限制类型 `Combat / Encounter / ChallengeMode / PvPMatch / Map / Chat`。
- **方案**：
  - 一切读取用 `pcall`；
  - 机密值只能**原样传给接受它的 API**（文档里 `SecretArguments = AllowedWhenTainted` 的）；
  - 自己不能算。
- **证据**：官方手册 `topic=secret`；游戏内实测。
- **代码**：所有读取点 `pcall` + `issecretvalue`（`Core.IsRuleReady`、`Core.GetCDMState`、`Core.UpdatePoisonState`、`Core.AnyUnitAuraPresent`；光环读取前另查 `C_Secrets.ShouldAurasBeSecret()`，为真时按未知）。

### A2. 冷却 API 的机密边界

- **现象**：`C_Spell.GetSpellCooldown` 的 `startTime/duration` 在战斗中变机密；`isActive`、`isEnabled` 是**非机密布尔**。
- **原因**：`SecretWhenCooldownsRestricted`。
- **方案**：判断“是否就绪”用 `isActive`；判断“剩多久”不要自己算。
- **证据**：手册字段说明 + 游戏内实测（战斗中 `isActive=false/true` 可读）。
- **代码**：`Core.IsRuleReady`。

### A3. 插件不能自己造 duration 对象

- **现象**：`C_DurationUtil.CreateDuration()` 能创建，但 `duration:SetTimeFromStart(机密值)` 报错：
  “Secret values are only allowed during untainted execution”。
- **原因**：`SecretArguments = AllowedWhenUntainted` —— 只允许暴雪自己的代码传机密。
- **方案**：用客户端**已经造好**的 duration 对象（见 C 组）。
- **证据**：游戏内 `run` 实测（2026-12-03）。

### A4. 官方对冷却框的明确限制

- **事实**：`SetCooldown` / `SetCooldownFromExpirationTime` / `SetCooldownDuration` / `SetCooldownUNIX` 对污染代码禁用机密值；**`SetCooldownFromDurationObject` 是唯一允许用机密值配置冷却框的方法**。
- **证据**：暴雪蓝贴（2026-03），Wowhead / warcraft.wiki.gg 转述；手册 flag `AllowedWhenUntainted` 一致。
- **方案**：冷却显示一律走 duration 对象。

### A5. 受保护框体的几何与子控件状态也是机密值（2026-12-05 实测）

- **现象**：对 AuraContainer 框体调 `GetPoint` 拿到的 y 是机密值，做 `y + 0.5`、`math.floor` 之类运算报
  “attempt to perform arithmetic on a secret number value（ForceTaint_Strong）”；
  遍历容器子按钮时 `button:IsShown()` 返回机密布尔，`if` 判断同样报错。
- **原因**：AuraContainer 及其池化按钮属于“插件不可读”的受保护对象（forbidden object）。
- **影响**：**不能靠读坐标/子控件状态来验证布局**；行距、遮挡这类问题只能截图（`snap`）比对。
- **证据**：2026-12-05 游戏内 `run`/`inspect` 实测（两个工具都撞到机密值）。
- **备注**：`inspect` 读这类框体会报 `probe: 'for' limit must be a number`。

### A6. `CopyToClipboard` 对插件受限（2026-12-22 实测）

- **现象**：插件代码直接调用 `CopyToClipboard` 后弹出“Ding已被禁用，因为该功能只对暴雪的UI开放……”的警告，甚至可能禁用插件。
- **证据**：游戏内实际触发；本地 API 文档（`docs/ref/api/apidocs.json`）中 `CopyToClipboard` 标为 `HasRestrictions: true`、`SecretArguments: AllowedWhenUntainted`。原生 CDM 能直接复制，是因为它在暴雪安全 UI 内执行。
- **现在怎么做**：Ding 不再调用 `CopyToClipboard`；「导出」打开弹窗，在 `InputScrollFrameTemplate` 的文本框中显示并全选编码，由玩家按 Ctrl+C 手动复制。
- **不要**试图用 `securecall`、hook 或包装原生 CDM 绕过。

### A7. `C_UnitAuras.AddAuraSound` 带 `HasRestrictions`，插件可调用、战斗内也可用（2026-12-25，build 71619 实测）

- **API**（工坊 API 手册基于 1.60.1.71037；71619 运行时已确认函数存在并实测）：
  - `C_UnitAuras.AddAuraSound(trigger: UnitAuraSoundTrigger, sound: UnitAuraSoundInfo) → auraSoundID?: number`
  - `Enum.UnitAuraSoundTrigger`：`Added=0`、`ApplicationsIncreased=1`、`Removed=2`。
  - `UnitAuraSoundInfo`：`unitToken`（string，必填）、`spellID`（number，必填）、`soundFileName`（string）、`soundFileID`（number）、`outputChannel`（string）、`throttleSeconds`（number，0–5 秒）。手册："Registers a sound for an aura event. The sound is stopped after five seconds of playback. The throttleSeconds value must be between 0 and 5 seconds, inclusive."
  - `C_UnitAuras.RemoveAuraSound(auraSoundID)` 成对撤销（无 `HasRestrictions`）。
  - 手册标 `HasRestrictions: true`、`SecretArguments: AllowedWhenUntainted`；两者均无 `Protected` 标记。
- **实测**（经工坊 `run`；参数 `soundFileName="Interface\\AddOns\\Ding\\Media\\Audio\\01_ding.ogg"`、`outputChannel="Master"`、`throttleSeconds=1`、`Enum.UnitAuraSoundTrigger.Added`）：
  - 脱战，`unitToken="player"`、`spellID=1786`（潜行）：返回数字 `auraSoundID`；退出并重新进入潜行后用户听到 `01_ding`；`RemoveAuraSound` 调用无报错。
  - 战斗内（`UnitAffectingCombat=true`、`InCombatLockdown=true`）：同样的调用成功返回 `auraSoundID`，紧接着 `RemoveAuraSound` 成功，无 ERR。
  - `unitToken="target"`：脱战时给死亡印记的 4 个候选 `1316709/1325756/1325757/1325758` 都注册，战斗中给目标上死亡印记后用户听到 `01_ding`（没有分别验证是哪一个候选 ID 触发）。
  - 测试用注册（id 1–7）全部通过 `RemoveAuraSound` 撤销，无 ERR。
- **补充实测（同日，同 build）**：
  - `/reload` 后旧注册不再触发：重载前听得到，`/reload` 后退出并重新进入潜行听不到；重载后重新 `AddAuraSound`（换 `05_sale_chime.ogg`）又能听到。→ 重载会清掉已注册的音效，需要加载/对账后重新注册。（另有一次重载后注册未听到、随后换音效重新注册正常，原因未知。）
  - 死亡印记 4 个候选分别用 4 种音效注册（`throttleSeconds=1`）后，给目标上死亡印记只听到 `03_bell_ring`（对应 `1325757`）。其余候选很可能是其他等级（未验证），不能据此判定无效；实现要注册技能的全部 `auraIDs`。
  - 给目标上死亡印记后，切到其他目标再切回仍带着死印的原目标，不再响 → `Added` 只在光环新出现时触发，不因切换目标重读已有光环。
  - 一次注册在脱战（进潜行）和战斗内（死亡印记）都能触发。
- **未实测**：`throttleSeconds` 的实际节流、`ApplicationsIncreased`/`Removed`、`soundFileID` 与其他 `outputChannel`、重登（非 `/reload`）后注册是否保留、重复注册的行为；同一技能多个 auraID 同时出现会不会连响也未验证。`UnitAuraSoundInfo` 只有 `unitToken` + `spellID`，没有容器/区域字段，不感知 `maxCount` 或图标显隐。
- **现状**：已按上述实测接入 Ding（2026-12-25）；行为与边界见 `docs/功能说明.md`「区域配置入口」的音效两条。

---
