# 技术事实 J. ID 获取

> 索引：`docs/ref/技术事实.md`；本文件只记 ID 来源、关系链与限制。
> 2026-12-18 调研；毒药关系链与 25 个附魔 ID 为数据表离线实测；同日稍后 build 71542 实机只读实测见 J1 末与 J5 的 CDM 条。

## J1. 客户端 Lua API 能做什么、不能做什么

以下为 API 手册（`docs/ref/api/apidocs.json`）与源码检索结论，不是本轮真机实测：

- 能按 ID 查：`C_Spell.DoesSpellExist` / `GetSpellInfo` / `GetSpellName` / `GetSpellDescription`；
- 能按名称取单个：`C_Spell.GetSpellIDForSpellIdentifier("闷棍")`；
- 能枚举法术书已学会的法术：`C_SpellBook.GetNumSpellBookSkillLines` / `GetSpellBookSkillLineInfo` / `GetSpellBookItemInfo`；
- 能取某等级的法术：`C_SpellBook.GetCurrentLevelSpells(level)`；
- 当前武器附魔：`C_Item.GetWeaponEnchantInfo(slot)`，只返回**当前**附魔的 `enchantID`。

**没有**找到这样的公开函数：按名称枚举全部 spellID、枚举全部 aura ID、查询/枚举 `SpellItemEnchantment` 表、或者查询“一个施放法术会产生哪些光环 ID”。因此“只靠客户端 Lua API，一个实机样例扩全隐藏 aura/附魔 ID”不成立；需要客户端数据表（J2）。

本轮派工坊子代理只读探测时，游戏插件列表里 `!WuxianWorkshop` 与 `WoWBridge` 被禁用，`run` 无回包；J1 的 API 边界按手册与静态检索记录，不冒充真机实测。

**同日稍后实机只读实测（build 71542，潜行者 55 级“夜幕降临”，脱战）**：

- 法术书逐槽（slot 1..61，Player bank）有效 61 条，全部 `itemType=Spell`；用 `FindSpellBookSlotForSpell(id, true, true, true, true)` 与默认参数对 13 组 23 个候选 ID 结果完全一致：**11 个查到 slot**，`name/subName/spellID` 与规则一致（例如 1329549→刺击/等级2、8643→肾击/等级2、11297→闷棍/等级3、11285→凿击/等级4、8696→疾跑/等级2）。
- 另外 **12 个当前 not known / not in spellbook**：`DoesSpellExist=true`、`GetSpellInfo.name` 正确，`IsSpellKnown=false`、`IsSpellKnownOrInSpellBook=false`、`IsSpellInSpellBook=false`（如 1329328 毒针：存在、`IsSpellPassive=true`，但未学会）。**不能把“查不到 slot”当成 ID 错**；是角色没学/被最高等级替代未暴露，`includeFutureSpells` 等全 true 也一样。
- API 形状怪：`GetNumSpellBookSkillLines()` 返回 4，但 `GetSpellBookSkillLineInfo(1..10)` 都有内容（11 起 nil）；**`GetCurrentLevelSpells(1..60)` 只有 1 级返回 6 个 ID，其余等级全空** → 不能拿它枚举职业等级链。
- `C_Item.GetWeaponEnchantInfo`：主手/副手返回表都含 `[1]`、`[2]` 两个子表（两层），六字段 `hasEnchant/enchantType/timeLeft/charges/enchantID/enchantIconID` 均为普通值。本次角色两手 `hasEnchant=false`、`enchantID=0`，**毒药白名单的真实附魔此时还没做涂毒验证**（同日稍后已实机涂毒验证，见 J3）。
- `C_Spell.GetSpellInfo(1324484)` = `闷棍`（icon 132310），`DoesSpellExist=true`；`C_Spell.GetSpellInfo(627)` = `精神控制`（不是 Deadly Poison IV）——实测确认附魔 ID 与法术 ID 是不同命名空间。
- 当前玩家 helpful 光环 3 条（1287704 威权、1328826 蓄势待发、22888 屠龙者的咆哮），与已配置 auraIDs 命中 0；当时无目标，target HARMFUL 光环无法测。

## J2. 数据源：wago.tools 的客户端 DB2 导出

- 地址模板：`https://wago.tools/db2/{表名}/csv?build={客户端build}`（默认 enUS；可加 `&locale=zhCN` 取本地化列）。
- 已实际下载：**1.60.1.71427** 与 **1.60.1.71542** 均有 `audit` 需要的表（`SkillLineAbility`、`SpellName`、`SpellEffect`、`Spell`、`SpellMisc`、`ItemXItemEffect`、`ItemEffect`、`SpellItemEnchantment`）。数据是社区镜像，不是官方 API。
- 表结构以实际 CSV 列名为准；补丁后若表头/行缺失，采集工具须失败，不能静默当空结果。
- 采集工具缓存位置：`_id_cache/ids/<build>/`（开发期临时数据，不属于插件）。
- **无限图鉴的边界（2026-12-18 图鉴子代理实测，build 71427）**：`/data/spellbook.json` 只有职业技能/排位，没有 `EffectAura`、`EffectMiscValue`、附魔 ID；MCP 没有 `SpellItemEnchantment` / `SpellEffect` / `SkillLineAbility` 原始行查询（`fetch spellitemenchantment:623` 返回 unsupported）；`fetch spell:1324484` 能查到隐藏法术名“闷棍”和说明，但不返回光环类型/目标数值。**不能用 `spell:<数字>` 反查附魔 ID**——同号异义（例如 spell:7651 是术士“吸取生命”，不是 Occult Poison II）。图鉴只适合名称/说明/排位交叉参考，ID 关系链以 wago.tools DB2 为主。

## J3. 毒药附魔 ID：确定的关系链，可从样例扩全

**关系链（已对 71427 数据表实际跑通）：**

```text
SkillLineAbility(SkillLine = 40，Poisons)
  → Spell（配方法术）
  → SpellEffect(Effect = 24，EffectItemType = 产出物品)
  → ItemXItemEffect → ItemEffect(SpellID = 物品使用法术)
  → SpellEffect(Effect = 360 或 54，EffectMiscValue_0)
  → SpellItemEnchantment(ID)
```

- 旧毒药最后一步的 `Effect = 360`，1.60 新加的毒药是 `Effect = 54`；只查一种会漏掉 7254/7255/7256/7542/7651。
- 不能按名称匹配：表里有 `Mind Numbing Poison` 与 `Mind-numbing Poison`、`Mind-Numbing Poison III` 等大小写/连字符差异（按原样比较会漏 35/643）。
- 1.60.1.71427 由关系链得到的毒药附魔 ID 共 **25** 个：

```text
7, 8, 22, 23, 35, 323, 324, 325, 603, 623, 624, 625,
626, 627, 643, 703, 704, 705, 706, 2630,
7254, 7255, 7256, 7542, 7651
```

- 1.60.1.71542 上重跑 `tools/ids.py poison` 也为同一组 25 个 ID。
- 其中 623 / 624 / 626 / 627 为之前手工样品的实测值；其余是同一关系链的完整结果。**附魔 ID ≠ 法术 ID**：例如 `C_Spell.GetSpellInfo(624)` 是另一个法术“心灵之火”，不能拿它反查附魔名。
- **2026-12-18 build 71542 实机涂毒验证（新白名单）**：主手 `GetWeaponEnchantInfo` 的 `[2]` 为 `hasEnchant=true, enchantType=3(Imbue), enchantID=704, enchantIconID=134197, charges=115, timeLeft=1719668ms`（读取时 ~28.7 分钟）；副手无附魔；各字段 `issecretvalue=false`。704 = Wound Poison II（致伤毒药 II），**不在旧 4 个（623/624/626/627）里，但在 25 个新 ID 中** → 新白名单的真实涂毒检测通过。`C_Item.GetTemporaryEnchantmentInfo` 此客户端为 nil。
- 生成命令：`python tools\ids.py poison --build <当前build>`。

## J4. 光环 ID：从已配置 auraIDs 扩全

核对用的规则在 `tools/ids.py` 的 `derive_aura_ids`（由 `audit` 调用）：

1. 以 `Rules.lua` 该技能该 mode 的 `auraIDs` 为 seed，取 `SpellName.Name_lang`（小写、只留字母数字）同名法术；
2. 只看 `SpellEffect.EffectAura` 非 0 的；
3. 方向：`selfbuff` 要求任一光环效果 `ImplicitTarget_0 == 1`；`targetdebuff` 要求任一目标不是 `1`/`0`；
4. 排除被动法术（`SpellMisc.Attributes_0` 的 `0x40`），除非它本身是 seed；
5. 保留：seed 本身，或本职业 `ClassMask` 的 SkillLineAbility，或 `Spell.Description_lang` / `AuraDescription_lang` 引用已知 seed/施放等级（`$@spelldesc`、`$@spellaura`、`$?s`、`$<id>...`）。

- **实测（2026-12-18）**：在 71427 与 71542 上，从现有 8 组 seed 推出的结果与 `Rules.lua` 的 auraIDs **全部一致（0 差异）**。
- 描述串引用把隐藏 helper 带回来：Sap 1324482/83/84、Gouge 1324481、Blind 1324477、Kidney Shot 1324474/75 都引用玩家施放等级；而 Ghostly Strike 1329326（同名但描述无关）、Blind 1303286/1305855（同名但“失明”是另一个效果）、Sprint 26542/26543（NPC）会被排除。
- 关键反例：仅按同名会多出 27615、26542、26543、12540、13579 等；`poison_needle` 的同名被动 1329328 需要被被动位过滤。这一层过滤后才与现有规则严丝合缝。
- `tools/ids.py aura --build <build> --sample <光环ID>` 仍是宽松的“同名 + EffectAura”诊断工具；核对/扩全用 `audit`。
- 本轮没有改任何 `Rules.lua` 的 `auraIDs`。

## J5. 已配置 ID 的自动核对（audit）

`python tools\ids.py audit --build <build>` 用 lupa 加载真实 `Rules.lua`（同 run-tests 依赖），读取技能配置和职业表里的毒药/CDM 种子，以已配置 ID 为种子逐类核对、扩全：

| 类别 | 种子来源 | DB2 规则 | 71427 / 71542 结果 |
|---|---|---|---|
| 施放/冷却 `spells` | 各技能 `spells` | 同 SkillLine 同名 + `SupercedesSpell` 链 | 13 组，全部一致 |
| `auraIDs` | 各 mode 的 `auraIDs` | J4 | 8 组，全部一致 |
| `learnedSpell` / `texture` | 技能字段 | SpellName 存在；`SpellMisc.SpellIconFileDataID`（2842 → 136242） | 1/1 一致 |
| `garrote` CDM IDs | `Rules.lua` 的 `ROGUE.cdmAuras.garrote.ids` | 同 `spells` 等级链（SkillLine 253，Garrote 共 6 级） | 6/6 一致 |
| 毒药附魔 IDs | `Rules.lua` 的 `ROGUE.poison.enchantIDs` | J3 的毒药关系链 | 25/25 一致 |

- 一致时输出 `mismatches = 0`，有差异时列出 `only derived` / `only configured` 并以退出码 1 结束；只打印差异和数量，`--json` 给完整报告。
- **CDM 的 `cooldownID = 200242` 不在 DB2 里**（下载/缓存的表都搜不到），是运行时数据：2026-12-18 build 71542 实机用 `C_CooldownViewer.GetCooldownViewerCategorySet` 枚举 53（allowUnlearned=true）/38（false）个 cooldown，并按 `spellID`/`linkedSpellIDs` 反查到 **两个**绞喉条目：
  - `200242`：`spellID=11290`、`linkedSpellIDs={703,8631,8632,8633,11289,11290}`、`category=2 TrackedBuff`、`isKnown=true`、`isInvisible=false`、`flags=6`、`overrideSpellID=11290`、`buffSlot=1`、`hasAura=true`；
  - `200461`：同样 `spellID=11290`、同样 linked 集合、`category=0 Essential`，其余字段同上。
  - 现有匹配对 `cid==200242` 直接命中；200461 会通过 `cooldownInfo.spellID=11290` 命中。`FindDebuffFrame` 先遇到哪条 frame 并不固定，因此判定不依赖 `isActive` 是否一致，统一只认 `auraDataUnit == "target"`（绞喉/割裂）；2026-12-22 用户实战验收通过（见 I25）。
  - 还发现运行时 `Enum.CooldownViewerCategory` 有 `HiddenActive=-1`、`HiddenPassive=-2`，传入 `GetCooldownViewerCategorySet` 会报参数错误（不要传它们）。
- 原 `Core.lua` 的 `cold_blood_ready` 已移除（2026-12-20 改走 ready 默认 `usable`）；`14177` 仍是 `Rules.lua` 的冷血 seed，不是新 ID。
- 所有 `audit` 结果来自客户端数据表离线关系核对；真实客户端行为（特别是 `auraIDs` 新隐藏变体是否真的会出现）已由 2026-12-22 用户实机监控验收确认（见 J7）。

## J6. 其他职业技能的 `suggest`

`python tools\ids.py suggest --build <build> --sample <样例法术ID> [--class MAGE]`
也支持 `--name <SpellName enUS>`。样例可以是施放等级，也可以是隐藏光环：

- 从 `SpellName` 取英文名；`SkillLineAbility` 同名且 `ClassMask` 命中 → 推职业（唯一时；否则用 `--class`）；
- `spells` = 同职业同名 `SkillLineAbility` 的 `SupercedesSpell` 等级链（J5 的施放链）；
- `self_target_auraIDs` / `other_target_auraIDs` = J4 的过滤结果，分别供 `selfbuff` / `targetdebuff` 取用；`other-target` 只是目标方向，使用前要确认是敌对减益（例如真言术：盾 17 会进 other-target，但它是友方增益，不应配 `targetdebuff`）；
- `texture` = 首个 rank 的 `SpellMisc.SpellIconFileDataID`；另给 `sample_texture`；
- `learnedSpell`、复杂跨名关联不在自动推荐里，按实际需要手填/用样例再查。

已验证样例（71542）：

- `--sample 11297`（Sap）：spells `{2070, 6770, 11297}`，self-target `{1324482, 1324483, 1324484}`，other-target `{2070, 6770, 11297}`；
- `--sample 642`（Paladin Divine Shield）：spells `{642, 1020}`，self-target `{642, 1020}`；
- `--sample 2139`（Mage Counterspell）：spells `{2139}`，无 aura；
- 战士 Charge `100` 同名跨职业时需 `--class WARRIOR`，得到 spells `{100, 6178, 11578}`。

这覆盖了“按现有实现配置其他职业技能”的大部分查询：给一个实机/已知法术 ID 或英文名，就能拿到施放等级、两个方向的 aura 候选、图标；职业、模式与条件仍按 Ding 现有规则手写。

### 圣骑士样例（2026-12-25）

- `--name "Blessing of Kings" --class PALADIN`（build 1.60.1.71542）→ `spells = {20217}`、光环 ID `20217`、图标 `135995`；`other-target` 里的 `20217` 是**友方增益**，不能当 `targetdebuff` 使用。强效王者祝福 `--name "Greater Blessing of Kings"` → `spells = {25898}`、光环 ID `25898`、图标 `135993`。
- 王者祝福的 CDM 条目不能从 DB2 取得。2026-12-25 用户朋友的圣骑士实机全量枚举输出中确认 `2 200273 2 20217 王者祝福`：`cooldownID = 200273`、`category = 2`（TrackedBuff，对应 `BuffIconCooldownViewer`）、`spellID = 20217`；该段输出里没有 `20217` 的 category 3 条目。同一输出还能辨认出自由祝福 `1044 → 200272`、牺牲祝福 `20729 → 200277`、保护祝福 `10278 → 200275`、力量祝福 `19838 → 200215`、智慧祝福 `19854 → 200299`、圣盾术 `1020 → 200283`、圣殿骑士壁垒 `1311015 → 200295`、专注光环 `19746 → 200280` 等圣骑士 CDM 条目。
- 圣骑士技能池天赋分组：WarcraftMaps 的 1.60.1.71427 天赋数据给出 左 神圣 `11486`、中 防护 `11541`、右 惩戒 `11559`（同一来源里盗贼正是游戏内 API 的 `11580 / 11573 / 11572`）；尚未用圣骑士实机 `C_Traits.GetGroupDisplayInfoByTreeID(1100)` 复核。5 个新增就绪技能的 `spells` 已用 build 1.60.1.71542 的 `ids.py audit` 核对，0 mismatch。
- 正义之怒：无限图鉴（1.60.1.71619）和客户端 DB2（1.60.1.71542）都是 `spells = {25780}`；朋友实机 CDM 输出为 `2 200289 2 25780 正义之怒`（cooldownID `200289`、category 2、`unit = "player"`）。`ids.py` 的同名等级推导会把 `407627` 也算进来；它是同名但效果不同的另一法术（无限图鉴不收录），不能当作 25780 的等级，因此 `audit` 在 `PALADIN/righteous_fury` 上的 `only derived = [407627]` 是已知工具误报，不是规则数据差异。
- 祝福组合监控（2026-12-25）：`spells` 是力量/王者/智慧三种祝福普通版+强效版的全部 19 个等级 ID（19740, 19742, 19834, 19835, 19836, 19837, 19838, 19850, 19852, 19853, 19854, 20217, 25290, 25291, 25782, 25894, 25898, 25916, 25918）；`ids.py audit` 的等级链推导与它完全一致。图标显式指定王者祝福 `135995`，而 `audit` 的 texture 检查按 `spells[0]=19740` 推导 `135906`，所以会报该条 texture mismatch；这是显式图标覆盖的已知工具误报。
- 圣印组合监控（2026-12-26）：通用「圣印」是 CDM 占位法术 `1323522`（Seals，图标 `1030100`），其说明里引用的可用圣印为正义/十字军/光明/智慧/愤怒/公正/命令 7 种；`ids.py` 重新拉取 1.60.1.71619 的 DB2 并与 71542 对比，按圣骑士技能线（184/267/594）里 `Seal of…` 枚举均为相同的 37 个法术 ID（正义 9、愤怒 7、十字军 6、命令 5、光明 4、智慧 3、殉难 2、公正 1），作为 `PALADIN_SEAL_IDS`。`Seal of the Dawn` 等不在圣骑士技能线的同名条目是纳克萨玛斯套装效果，未列入。此前朋友实机 CDM 枚举记录：`category 2`（BuffIconCooldownViewer）`cooldownID = 200340`，同法术 `category 0` 还有 `200339`；`cdmAuras.seals` 声明 `200340`、`ids = {1323522}`、`unit = "player"`。`texture = 1030100` 是通用圣印图标显式覆盖，audit 按 `spells[0] = 20154` 推导 `132325`，因此多一条 texture 已知误报。圣印 CDM 条目的 `auraDataUnit` 随挂/卸圣印的实际变化尚未实机核对。

## J7. 工具与验收

- 开发期工具：[`tools/ids.py`](../../tools/ids.py)，不进入插件运行时，不联网、不读内存。命令与边界见 `docs/工具接入.md`。
- 已做（2026-12-18 build 71542 实机）：C_SpellBook 枚举/FindSpellBookSlotForSpell 核对 23 个候选；GetWeaponEnchantInfo 字段结构；**主手涂 Wound Poison II 后读得 `enchantID=704` 在白名单内，新白名单真实涂毒通过**；CDM 200242/200461 反查。
- 现有 `auraIDs`（包括疾跑/闪避）来自之前已有的实机监控结论；2026-12-22 用户实机验收确认 `auraIDs` 自动推导方法本身可用，原可选验证项关闭。`Rules.lua` 的 `auraIDs` 未改；`isActive` 是否一致不再影响判定（统一只看 `auraDataUnit`）。
- **2026-12-22 用户实机验收**：后续新增技能（死亡印记、绞喉、割裂、切割等）实战监控正常，DB2 推导出的施法法术 ID 与 CDM 读取在实战中可用，推导方式通过样本外验证。绞喉/割裂的 CDM 缺失提醒实战显示正常，四类 CDM viewer 的 `auraDataUnit == "target"` 判据通过（`isActive` 不参与判定）；原待办「ID 采集后续」两项（`auraIDs` 自动推导方法验证、四类 CDM viewer 的 `auraDataUnit` 实机复核）全部验证通过。肾击 `targetdebuff` 的 `auraIDs = { 408, 8643 }` 也由用户实战确认（施放显示、结束/驱散消失、切目标正确，见 I28）。
