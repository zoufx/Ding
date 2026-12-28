# 技术事实 K. 自动测试（forever_sim）

> 索引：`docs/ref/技术事实.md`；本文只记工具边界、实测与用法。运行方式另见 `工具接入.md`，回归步骤见 `测试方法.md`。
> 2026-12-18 接入，开发期目录 `_sim/`（不进入插件），入口 `tools/run-sim.py`。

## K1. 是什么、用什么版本

- `forever_sim` 来自 [cjber/forever-core](https://github.com/cjber/forever-core) 的 `.agents/skills/wow-forever-addon/tooling/forever_sim`（最初由 shortest-path-forever vendored 接入）。它用 LuaJIT 加载真实暴雪 UI 源码（Gethe/wow-ui-source，按 build pin）和 API 文档生成的 `C_*`/枚举/控件方法，并模拟事件、计时器、动画、安全输入、taint、战斗机密值。
- 本仓库 2026-12-24 从旧 vendored 副本升级到 upstream `forever-core` main commit `9380389a2d2082f75f50c45fa3cb6d810a7acfb2` 的 `forever_sim`，放在 `_sim/upstream/tools/forever_sim`。默认 UI pin 已于同日切到当前客户端的 **71542**（Gethe commit `d3c9f5a2632e742b0314bd01ac547abf30d4b8f5`，build `1.60.1.71542`），数据/UI 缓存为 `_sim/cache71542/`；旧的 `_sim/cache70425/` 保留作对照，不再是默认。上游包的三处 70425 版本常量由 `tools/run-sim.py` 的 `_apply_build_pin` 在测试侧覆写（K13），上游源码其余不动。
- **71542 升级状态**：早期旧版 sim 试过 Gethe `forever` 分支 `d3c9f5a2632e742b0314bd01ac547abf30d4b8f5`（`1.60.1 (71542)`），当时遇到 7+ 个 `Blizzard_GamepadSmartNavigation` 的 `import()` 模块加载错误、Ding 数据未加载完成。升级到最新版 sim 后先在隔离 pin 上试通（K12），随后按确认切为默认 pin（K13）。上游最新 fetch.py 本身仍只固定 70425，所以 71542 是**本仓库测试侧 pin**，不是上游已声明验证的版本；同步上游时仍要重新核对并应用本地 pin。
- 本机没有 `luajit.exe`；`tools/run-sim.py` 用 Python 的 `lupa.luajit21`（LuaJIT 2.1）直接跑，选择器/夹具由 Python 传入，绕开上游 `run.lua` 的 POSIX `find`/`ls`/`os.exit`。入口首个命令是 `python tools\run-sim.py`，不需要另装 LuaJIT。

## K2. 已验证能做什么

- 默认 pin 71542 + 两个测试侧补丁（`sim.G.GetGlobalEnvironment = function() return sim.G end`、`sim.impl["C_UnitAurasPrivate.GetPrivateAuraAnchors"] = function() return {} end`）之后，Ding 正常载入：
  - `sim:expectNoErrors("Ding")` 通过；
  - `expectNoGamepadTaint("Ding")` 通过；
  - `expectNoStrandedWaits("Ding")` 通过；
  - `DingEdit_area_1..4` 代理框创建；`DingDB.errorLog` 仅有 1 条已知边界（见 K3 AuraContainer）。
- 场景可以 `sim:loadBlizzard("Blizzard_ActionBar")`；它带来一些 Blizzard 自己的错误（如 `GetNumShapeshiftForms`/`GetMinRenderScale` 缺失及 taint），但不归到 Ding；加载后真实 `EditModeManagerFrame:UpdateLayoutInfo(...)` 可以跑通，真实的 `MakeNewLayout` 也可以调用（需要场景侧的 `C_EditMode` 状态模型，见 K3）。
- 首个真实场景：普通新建布局（非导入）从 `test` 新建 `Testing` 时，真实的 `MakeNewLayout`/LibEditMode 回调/Ding 钩子跑通并断言：原生布局列表 +1、活动布局变成 `Testing`、`DingCharacterDB.areaLayout.Testing` 与 `test` 深拷贝且不共享引用、位置/maxCount/对齐复制正确。截至 2026-12-18 两个场景都通过（`2 passed, 0 failed`，约 7s）；12-19 新增第三场景与基线差分，见 K6。
- **注意**：上游的 `sim:expectNoDisallowedHooks("Ding")` 会失败——上游的 WFA-38 仓库策略禁止 hook 暴雪 Lua 表，报出 Ding/LibEditMode 对 `EditModeManagerFrame.*` 等 7 处 object-form `hooksecurefunc` 以及 3 处 `C_EditMode` 状态未知的 receiver。这是**上游策略约束，不是客户端运行错误**；本仓库运行器**故意不执行**这项检查，Ding/LibEditMode 现状不改。若以后要追上游 WFA-38 全绿，需要重做钩子架构，是另一项评估。
- 2026-12-24 升级 sim 后现有 7 个场景直接通过。运行器把两个 Forever 缺口补丁包在 `Sim.new` 外层，`sim:reload()` 建出的新客户端也自动带补丁；具体用到的新接口见 K11。

## K3. 作用边界 / 未建模（必须知道）

- **AuraContainer 自定义控件类型缺失**：`CreateFrame("AuraContainer")` 报 `Unknown frame type 'AuraContainer'`。Ding 的 track/target 实际容器不会创建，`DingDB.errorLog` 会记一条渲染错误（sim.errors 不记，因为是插件 pcall 住的）。因此**不能**用它验证客户端容器里的图标绘制、排序、尺寸、扫秒、鼠标提示；这部分仍需真机或补测试侧控件建模。
- **`C_EditMode` 的 C++ 行为是空桩**：默认 `GetLayouts` 返回空表，`SaveLayouts`/`OnLayoutAdded` 无状态变化，`IsValidLayoutName` 返回 nil。场景需自己回填一小层状态模型（`02_editmode_new_layout_scenario.lua` 已做新建部分）。模型错了测试结论也会错；重命名/删除/导入/未保存提示/退出重登还没自动化。
- **缺的 Forever 函数/数据需测试侧补**：`GetGlobalEnvironment`、`C_UnitAurasPrivate.GetPrivateAuraAnchors`；`C_Spell`、`C_Item.GetWeaponEnchantInfo` 等游戏 API 默认不返回真实数据，只能看 `sim.world` 场景数据或用 `sim.impl[...]` 答；所以毒药/光环/技能判定只能测逻辑，不能证明真实客户端数据。`sim.world` 是场景数据，不是游戏数据库。
- **不是完整客户端**：FrameXML 的 action bars/unit frames/chat 默认不 boot（`Blizzard_ActionBar` 可加载但是有基线错误）；没有真实字体测量、clamp、hit testing、渲染像素；`sim:rect` 只是锚点求解器。
- **Build 边界**：2026-12-24 起默认 sim 使用 71542 UI 源码（与当前客户端同版本），但 C++ 引擎、世界数据和部分 API 返回仍是模拟值，不能把 sim 结果当作真实 71542 客户端已全部通过；旧 70425 的结论只保留为历史对照。
- 运行时有噪声：stderr 可能打印 `'ls' is not recognized...`（上游某处 `io.popen ls`）与 Blizzard_ActionBar 的基线错误，不是 Ding 失败；`DingDB.errorLog` 的 AuraContainer 一项是边界，不要当回归失败。

## K4. 当前场景与最方便用法

命令（在仓库根目录）：

```powershell
python tools\run-sim.py --setup        # 首次准备 _sim/upstream 与 _sim/cache71542（需联网），之后可跳过
python tools\run-sim.py                # 跑 _sim/scenarios/*_scenario.lua 全部场景
python tools\run-sim.py --only editmode
python tools\run-sim.py _sim\scenarios\01_smoke_scenario.lua
```

- 当前场景：
  - `_sim/scenarios/01_smoke_scenario.lua`：用 `_sim/fixtures/areas.lua` 的 4 区域存档登录，断言角色数据、4 个编辑模式代理、已知边界。
  - `_sim/scenarios/02_editmode_new_layout_scenario.lua`：真实 `MakeNewLayout` 普通新建复制 Ding 数据（C_EditMode 状态由场景回填）。
  - `_sim/scenarios/03_editmode_undo_equivalence_scenario.lua`：编辑模式撤销按钮/暂存/保存/撤销/重进等价轨迹（2026-12-19 新增，见 K6）。
  - `_sim/scenarios/04_skill_conditions_scenario.lua`：死亡印记/绞喉条件、可见列表和连击点事件过滤（2026-12-20 新增，见 K9）。
  - `_sim/scenarios/05_scheme_switch_scenario.lua`：方案新建/切换后代理注销重建、预览、默认位置隔离，退出未保存回滚；2026-12-24 起用 `sim:savedState()` + `sim:reload()` 验证切到第二方案后真实重载只恢复该方案的区域/代理。
  - `_sim/scenarios/06_scheme_ui_scenario.lua`：2026-12-24 起通过 `sim:slashCommands("Ding")` / `sim:slash("/ding")` 验证实际命令入口打开配置，用 `sim:pressEscape()` 验证关闭；检查方案下拉、导出弹窗、编码文本、EditBox 宽度 > 0 与 `HasFocus`。
  - `_sim/scenarios/07_skill_pool_order_scenario.lua`：天赋组点数排序与事件触发（2026-12-23 新增，C_Traits 与事件为测试桩）。
  - `_sim/scenarios/08_sound_scenario.lua`：用 `PlaySoundFile` 测试桩验证技能区域音效只在 Watcher 从假变真时播一次、被 `maxCount` 截掉仍响、连续为真/重新对账不重复。
  - `_sim/scenarios/09_aura_sound_scenario.lua`：用 `C_UnitAuras.AddAuraSound` / `RemoveAuraSound` 测试桩验证追踪/目标区域音效注册：可见区域按全部 `auraIDs` 注册（player/target、Added、Master、throttleSeconds=1）、重复对账不增删、隐藏撤销/恢复重注册、配置预览遮挡撤销/退出重注册；不是客户端 API 行为验证（客户端证据见 `技术事实-A` A7）。
- 加新场景：放 `_sim/scenarios/<名字>_scenario.lua`，用全局 `scenario("名字", { 选项 }, function(sim) ... end)`；运行器自动加两个 Forever 补丁（含 `sim:reload()` 客户端）、注册 `addon/Ding`、结束后跑 `expectNoErrors("Ding")` / GamepadTaint / StrandedWaits。需要 ActionBar 用选项 `blizzardBeforeLogin = { "Blizzard_ActionBar" }`。夹具 `savedVariables = "_sim/fixtures/areas.lua"` 必须**返回** `{ DingDB=..., DingCharacterDB=... }` 的表。
- 为什么这样最方便：一条 Python 命令覆盖“下载/缓存 UI+数据 → 启动真实暴雪 UI → 载入 Ding + LibEditMode → 跑场景 → 清理”的流程；场景是普通 Lua 文件；不需要开游戏、不需要按键模拟、不占用户状态。首次装好后单次场景约 2-9s。
- 产物/缓存都在 `_sim/` 与 `_id_cache/`，不是插件内容；清理它们不影响游戏内 Ding。

## K5. 下一步（按价值排序）

1. 在 `C_EditMode` 状态模型上补重命名/删除/导入/未保存切换场景（继续覆盖现有布局生命周期）；
2. 给 `AuraContainer` 做最小测试侧控件适配（只适配项目用到的 AddAuraGroup/SetUnit/SetAuraGroup...），让 track/target 容器路径能跑到 Ding 和客户端模板的边界；
3. 在 `C_EditMode` 状态模型补全后扩展 `sim:reload()` / `savedState()` 的布局往返场景，以及真实客户端只读冒烟。

## K6. 2026-12-19：编辑模式撤销按钮的无头验证（改造前基线）

- **现状修正**：本次直接跑 `python tools\run-sim.py` 时，原有两个场景在未改插件前就失败。`smoke` 的根因是 sim 默认玩家是战士（`WARRIOR`），而夹具 `_sim/fixtures/areas.lua` 是潜行者技能，查不到技能池导致预览读取 `skill.id` 报错（`taint.lua` 栈）；在两个旧场景登录前设 `sim.world.player` 为 `ROGUE`（`classID=4`）后，两个旧场景恢复通过。**这是场景夹具问题，不是插件回归。**
- **基线快照**：`_sim/baseline/Ding/` 是改造前 `addon/Ding/` 的只读副本（25 个文件，逐文件哈希一致）；仅测试侧使用，不打包、不部署。之后产品代码改动不碰它，供差分对比。
- **新增开发期工具（都在 `_sim/` / `tools/`，不进插件）**：
  - `tools/run-sim.py` 新增 `--addon-dir <dir>`（默认 `addon/Ding`，可指向 `_sim/baseline/Ding`）和 `--trace <file>`（把 `TRACE_FILE` 传给场景）。
  - `_sim/helpers/editmode.lua`：编辑模式无头驱动。登录后回填最小的 `C_EditMode` 状态（单布局 `test`、`GetLayouts` / `SaveLayouts` / `IsValidLayoutName`），经 `EMF:UpdateLayoutInfo` + `EDIT_MODE_LAYOUTS_UPDATED` 让真实 UI 与 LibEditMode 看到首份布局；按名字找到 Ding 的 `ns`（从 LibEditMode 已注册回调的 upvalue 取，只用于读状态）；提供进入/退出、选中、键盘、近似拖动、改设置、点原生保存/撤销、读快照等函数。
  - `_sim/scenarios/03_editmode_undo_equivalence_scenario.lua`：33 步可观察状态轨迹（选区域、方向键、Shift、近似拖动、改四项设置、撤销变更、重置位置、原生保存、原生撤销所有变更、切区域、退出未保存、重进保存设置）。
  - `tools/sim-compare.py`：一条命令先后跑基线快照与当前 `addon/Ding` 的同一场景，逐行比较 `TRACE_FILE` 轨迹；一致输出 `IDENTICAL`，不一致打印 unified diff 并退出码 1。K6 当时（未改插件）`baseline.trace` / `candidate.trace` 各 33 步完全一致；升级后复跑仍一致，见 K7。
- **进入/退出的 sim 边界**：`sim:showPanel(EMF)` 会走原生 `EnterEditMode` → 依赖 ActionBar 之外未加载的 UI（`QueueStatusFrame`、`DurabilityFrame` 等），产生不归 Ding 的模拟器噪声/错误。驱动改为直接调用 LibEditMode 挂在 `EditModeManagerFrame` 上的 `OnShow` / `OnHide` hook（即库真正驱动 Ding `OnEnter` / `OnExit` 的入口），并手动同步 `EMF.editModeActive` 与 `shown`；**原生 EditModeManagerFrame:EnterEditMode / AccountSettings 设置面板流程不在该场景覆盖内**。
- **拖动的 sim 边界**：`_sim/upstream/.../widgets.lua` 的 `Frame.StartMoving` / `StopMovingOrSizing` 是空操作。`H.drag` 真实派发库的 `OnDragStart` / `OnDragStop`，中间用 `proxy:SetPoint` 模拟“光标把框带到新坐标”，由库自己在停止时 `normalizePosition` + 触发回调并写暂存；不是真实光标/命中测试，也不能验证吸附像素效果。
- **仍存在的边界**：不改上游 sim；继续是 70425 UI（非当前 71542）；`AuraContainer` 未建模（Ding 自己的 `errorLog` 仍会有这一条已知边界）；`Blizzard_ActionBar` 的加载噪声仍存在（`expectNoErrors("Ding")` 只拦归因到 Ding 的错误）；状态模型只覆盖单布局、保存，不覆盖重命名/删除/导入/切布局/未保存提示。
- **等价轨迹的取舍**：轨迹里只放改造后必须保持不变的可观察结果（`editing/currentLayout/dirty/staged/saved/dialogShown/selected/buttons/proxies/nativeActive/nativeSaveEnabled/nativeRevertEnabled`），不放版本号、内部函数表、窗口结构。20 版有意变化的吸附、坐标取整、Alt 步长不进入该等价轨迹，须另写显式断言。
- **K6 当时回归**：`python tools\run-sim.py` → `3 passed, 0 failed`（smoke、原生新建布局、undo equivalence）；`python tools\sim-compare.py` → 基线 vs 当前 33 步 `IDENTICAL`。旧离线测试/`check` 本轮未动插件，不需重跑。

## K7. 2026-12-19：LibEditMode 19→20 换入与撤销按钮同步回归

- **换入**：官方 `p3lim-wow/LibEditMode` tag `20` 源码下载到测试侧 `_sim/upstream/_dl/LibEditMode-20`（不进插件）；14 个运行时文件（`LibEditMode.lua`、`pools.lua`、`widgets/*.lua`、`embed.xml`、`LICENSE.txt`）逐个 git-blob 哈希对上 tag 20 文件树，然后整份复制到 `addon/Ding/Libs/LibEditMode/`；`embed.xml`、`LICENSE.txt` 内容与 20 原本相同，实际变化 12 个 Lua 文件，`MINOR = 20`。
- **换库后、改 Ding 前**：`python tools\run-tests.py` → 446 通过 / 0 失败（测试用的是 LibEditMode 桩，所以通过不代表真实库兼容）；`python tools\run-sim.py` → 2 passed, 1 failed；`undo equivalence` 失败在第一步方向键移动后「撤销变更」按钮仍是灰的（应为亮）——复现了 `dialog:UpdatePosition` 绕过 `dialog.Update` 导致旧刷新钩子不触发的判断。
- **撤销按钮同步收敛（只改 EditMode.lua）**：`StageField` 写入暂存后调用唯一的 `SyncUndoButton`；`HookDialog` 在库 `dialog.Update` 返回后也调用它。`SyncUndoButton` 以 `staged[id] ~= nil` 为唯一判定，直接在 `dialog.Buttons` 子项里按按钮文字「撤销变更」定位并 `SetEnabled`（不再经 `internal:GetFrameButtons` 序号中转）；`StageAreaSetting` 的单独刷新调用已删。`HookDialog` 保留（v20 重建对话框仍会把自定义按钮 `SetEnabled(true)`）。离线桩 `tests/harness.lua` 的对话框按钮补上了真实模板有的 `Text` FontString，便于按文字读取。
- **最终回归**：`python tools\run-tests.py` → 446 通过 / 0 失败；`python tools\run-sim.py` → `3 passed, 0 failed`；`python tools\sim-compare.py` → 基线 vs 改造后 33 步 `IDENTICAL`；工坊静态 `check Ding`（子代理，游戏未运行）→ `ok: true`、21 个文件、errors 0 / warnings 0 / notes 2（仅 `Native.lua:84 CooldownViewerConstants`、`EditMode.lua:119 EditModeManagerFrame` 两条已知 `blizzard-ui` 提示）。
- **有意变化（不进入等价轨迹）**：v20 默认 `precision=0` → 移动坐标取整；键盘 `Alt+方向` 被抬到 1（Shift 仍 10），0.1 不保留；拖动吸附/参考线为 v20 自带、基于原生 `EditModeMagnetismManager` 的行为，本无头场景未验证其像素效果。真机验证见 K8。

## K8. 2026-12-19：真机回归与 LibEditMode 20 设置对话框本地补丁

- **真机（build 71542，已进世界、Ding 已加载）**：部署后重载，`LibStub("LibEditMode").hookVersion=20`；重载后 logs 的 ERR/WARN/BLOCKED 均为 0（仅一条无关的 WuxianKit INFO 级 handle 失败）；原生吸附 `EditModeManagerFrame:IsSnapEnabled()=true`。玩家确认拖动吸附/参考线“效果非常好，和原生一致”，其他升级回归无问题。
- **设置对话框问题实测**：玩家当前 0.65 UI 缩放下 dialog 高 321.5（离 600 上限很远）、`Settings` 与 `SettingsScroll` 均高 182，但 `GetVerticalScrollRange()=6`，`ScrollBar:IsShown()=true`（`GetVisibleExtentPercentage()=0.9681`）。根因是 v20 新 `ScrollFrame` 在缩放取整下多出的余量，且滚动范围的更新发生在 `Layout()` 返回之后。原生 `EditModeSystemSettingsDialog` 的 `Buttons` 距 `Settings` 底部是 12。
- **本地补丁（目前已确认的唯一内嵌 LibEditMode 源码改动，文件 `widgets/dialog.lua`；升级库先看 `docs/ref/编辑模式.md` 十一）**：`fitScrollToRange` 在未超高度上限时读取 `GetVerticalScrollRange()` 余量并补进滚动区域高度；`Layout()` 立即调一次，`OnScrollRangeChanged` 在范围稍后更新时再调一次（`_dingFittingScroll` 防重入）；补到全部覆盖即 `ScrollBar:Hide()` 防选中时闪一帧。删除 `Settings` 末尾高 16 的 `Divider` 占位（连同 2 间距，共去掉 18），让设置区结束到「撤销变更」为原生 12；每次吸高多少就同步上移 `dialog.Buttons` 顶部锚点多少（`_dingScrollExtra` 累计，`Layout()` 开头归零），所以吸高不再把按钮推下去。玩家反馈删掉 `Divider` 后横线也没了，于是重新创建同款 `UI-FriendsFrame-OnlineDivider` 纹理（330×16、挂在 dialog、`ignoreInLayout=true`），锚在 `dialog.Buttons` TOP 往上 6（12 间距正中），不占布局；随按钮保持居中。
- **补丁后本地回归**：`run-tests.py` 446/0；`run-sim.py` 3 passed；`sim-compare.py` 33 步 `IDENTICAL`；静态 `check Ding` 21 文件 errors 0 / warnings 0 / notes 2（两条已知 `blizzard-ui`；补回分隔线后复查同样通过）。部署后重载日志 ERR/WARN/BLOCKED 均 0。玩家已确认滚动条不闪、间距 12 正常；补回分隔线后重载，玩家确认效果无问题（2026-12-19）。

## K9. 2026-12-20：死亡印记 / 绞喉 / 割裂的 sim 场景与边界

- 新增 `_sim/scenarios/04_skill_conditions_scenario.lua`，用测试桩提供连击点、`UNIT_POWER_FREQUENT`、`C_Spell.IsSpellUsable`、冷却、CDM 绞喉/割裂 frame 与目标分类/队伍状态；用 `UnitAffectingCombat` 桩表达 Ding 看到的战斗状态。验证：死亡印记 0–3/4–5、secret、战斗/目标条件；绞喉 usable/noPower、有/无绞喉、战斗外、CDM 缺条目隐藏、连击点 0–3 显示/4–5 隐藏（与预谋一致）及连击点事件驱动显隐、鬼魅攻击在 5 连击点仍就绪（不共用门槛）；割裂 CDM 缺失隐藏；2026-12-22 起用目标分类/队伍状态桩断言它们不再影响显示（已删除场景门槛）；`COMBO_POINTS`/`ENERGY`/非 player 的事件过滤和可见列表。
- **模拟器限制**：`forever_sim` 不给 `C_Spell` 真实数据，而且 `sim.inCombat` 时会把冷却 API 的整个返回表包成 secret（当前客户端是部分字段可读）；这一限制在项目默认 pin 从 70425 切到 71542 后仍存在。所以场景保持 `sim.inCombat=false`，用 `UnitAffectingCombat` 桩表达战斗状态，避免测试桩自身的粗粒度包装干扰 Ding 逻辑。它验证的是 Ding 的分支，不是真实客户端的返回值、事件载荷或机密性。
- **回归（2026-12-21，精简悬停文案与设置选项页说明后）**：`python tools\run-tests.py` → 541 通过 / 0 失败；`check Ding` 工作区副本 → 21 文件、errors 0 / warnings 0 / notes 2（两条既有 `blizzard-ui`）；`python tools\run-sim.py` → 4 passed, 0 failed；`python tools\sim-compare.py` → 33 步 `IDENTICAL`；`python tools\ids.py audit --build 1.60.1.71542 --offline` → 16 组 spells / 9 组 auraIDs，`mismatches = 0`。
- 场景还覆盖：ready 统一默认 `usable=true`（显式 `usable=false` 可关闭）、`noPower=true` 隐藏、死亡印记同时受连击点、默认 usable、目标双流血约束、死亡印记没有冷却模式、冷却模式不受默认 usable 影响、割裂的连击点/CDM；离线另断言冷血每次判定只调用一次 `C_Spell.IsSpellUsable`，以及旧存档迁移直接清理 `death_mark:cooldown` 并保留其他关联；四类 CDM viewer 的匹配 frame 统一以 `auraDataUnit` 判目标 debuff，不再看 `isActive`；提示文案使用逐技能写死的静态 `description` 条件短语（冷却状态最后，不写 usable，句尾用「时显示」，释放动作类用「后显示」），`note` 单独存句尾黄色补充条件（CDM 依赖或额外条件）并用「；」接续；不再按判定字段动态生成，无通用 mode 作用、`MODE_ROLE` 或缺省回退；技能池为标题后按支持的区域/模式逐行显示「在「区域标签」区域配置「模式标签」：条件短语与尾注」，区域页可用时显示标题 + 同一份文案，不可用旧关联仍只显示红字提示；设置选项 Ding 页覆盖 README 同款简介、区域管理四段、区域与技能、位置与图标、两个入口按钮、快捷键提示和 580×600 页高；追踪区域、追踪模式与总概念统一为“自身或目标追踪的特殊光环”。
- **真机只读已确认（2026-12-20）**：战斗中 `UnitPower` 连击点非 secret 且每次变化都有 `UNIT_POWER_FREQUENT` / `COMBO_POINTS`；鬼魅免潜行时 `C_Spell.IsSpellUsable(11290)` 变为 `true,false`，随后非潜行绞喉施放成功。实测见 `docs/ref/技术事实-I-实测与判定.md` I23/I24；部署后的显示验收已于 2026-12-24 通过用户实机验收。

## K10. 2026-12-22：刺击 / 靴中剑 5/5 条件的 sim 与离线边界

- `tests/cases.lua` 增加刺击就绪断言：靴中剑 `ranksPurchased == 5` 时连击点 0–3 显示、4–5 隐藏；4/5 与 0 级不增加条件；连击点 secret/报错隐藏；靴中剑等级读取报错按未点满处理；`PLAYER_TALENT_UPDATE` / `TRAIT_CONFIG_UPDATED` 后动态切换。
- `_sim/scenarios/04_skill_conditions_scenario.lua` 增加 `C_ClassTalents.GetActiveConfigID()`（返回 1）、`C_Traits.GetNodeInfo(configID, 105750)` 测试桩，并让 `GetConfigIDByTreeID` 返回 nil（与 71542 实测一致）以走活跃配置路径；验证的是 Ding 分支，**不证明 71542 实机上 `C_Traits.GetNodeInfo` 的可读性或切天赋事件投递**；非战斗实机读取已见 `docs/ref/技术事实-I-实测与判定.md` I26；战斗内读取与切天赋事件已随 2026-12-24 用户实机验收通过。

## K11. 2026-12-24：forever_sim 升到 forever-core 最新 main

- **版本**：内嵌副本从旧 vendored 版本（MANIFEST revision `1e50149`）升到 forever-core main `9380389a2d2082f75f50c45fa3cb6d810a7acfb2`。`tools/run-sim.py` 的下载源改为 forever-core 的该 commit 源码包，并映射内嵌目录到 `_sim/upstream/tools/forever_sim`。`shortest-path-forever` 当天 main 仍 vendored 旧 sim（MANIFEST `e451376`），不是最新来源。上游 fetch.py 仍 pin `70425`，升级回归时没有尝试 71542；隔离的 71542 试验见 K12。
- **实际新增/修正**：对照新旧代码，主要是客户端 flavor 与 TOC 加载、模板继承属性顺序修正、`StartSizing` 的尺寸边界及聊天窗口等桩。新版 README 列出的 `sim:reload()`、`savedState()`、`sim:enterCombat()`、`sim:slash()`、`pressEscape()` 等大部分旧 vendored 代码本来已有，只是旧 README 没写全，不能把 README 增量当成代码新增。本轮只接与 Ding 场景相关的能力，没有为了用而用加无关测试。
- **本轮接入**：`01_smoke` 断言 `sim.flavor == "forever"`；`05_scheme_switch` 用 `sim:savedState()` 取得 `/reload` 会保存的状态，再用 `sim:reload()` 重建新客户端，断言当前方案/区域/代理只恢复第二方案，并对新客户端跑 `expectNoErrors("Ding")` / `expectNoGamepadTaint("Ding")` / `expectNoStrandedWaits("Ding")`；`06_scheme_ui` 改走 `sim:slashCommands("Ding")` → `sim:slash("/ding")` 打开配置、`sim:pressEscape()` 关闭。`_sim/scenarios/04` 保留自定义战斗状态桩：新版仍会在 `sim:enterCombat()` 时把冷却返回整表加密，不能保真验证可控的字段组合。
- **测试侧补丁**：`GetGlobalEnvironment` 与 `C_UnitAurasPrivate.GetPrivateAuraAnchors` 仍由 `tools/run-sim.py` 补；运行器改为包装 `Sim.new`，因此 `sim:reload()` 建出的新客户端也自动带补丁。`reload` 后 ActionBar 的既有基线错误仍存在，但 Ding 归因错误为 0。
- **边界**：上游 `sim:reload()` 当前只复制 `world.player.level`（以及 chat window 状态），不保留测试改出的 ROGUE 职业；`05` 在重载后、方案断言前重新设为 ROGUE。该场景只验证方案存档和代理重建，不把重载后的职业相关运行路径算作覆盖。`AuraContainer` 仍未建模，`C_EditMode` 仍靠场景回填；`expectNoDisallowedHooks` 仍按 K2 故意不跑。
- **回归**：离线 `python tools\run-tests.py` → 863 通过 / 0 失败；`python tools\run-sim.py` → 7 passed / 0 failed；`python tools\sim-compare.py` → 33 步 `IDENTICAL`。本轮不改插件代码，未重跑 `check Ding`、未部署。

## K12. 2026-12-24：最新版 sim 隔离试跑 71542 UI

- **隔离准备**：从最新版 sim 复制到 `_sim/eval71542/forever_sim`，只在这份评估副本把 pin 改为 `BUILD = "1.60.1.71542"`、`UI_REVISION = "d3c9f5a2632e742b0314bd01ac547abf30d4b8f5"`（并同步 `sim.lua` 的 build 与 loader 的 build）。71542 的 Gethe UI 源码下载到独立 `_sim/cache71542/wow-ui-source`（约 34.7 MB、4507 文件），由评估副本的上游 `fetch.py` 生成独立数据缓存。试跑时默认 `_sim/upstream`、`_sim/cache70425`、`tools/run-sim.py` 的默认 pin 均未改；随后同日的默认切换见 K13。
- **实际结果**：独立运行器 `_sim/eval-run-71542.py` 的探针实际报告 `sim.build=1.60.1.71542`、`GetBuildInfo=1.60.1/71542/Oct 16 2026/16001`（flavor `forever`）；现有 7 个场景全部通过（`7 passed, 0 failed`，单场约 2–16 秒）；baseline 与 candidate 的编辑模式撤销轨迹均为 33 步（文件 34 行，含标题）、逐行完全一致。旧版 sim 的 Gamepad `import()` 报错在最新版 + 71542 上没有复现。
- **边界**：通过的是 Ding 现有 7 个场景的同一测试范围；C_Spell/CDM/C_Traits 等仍是测试桩，`AuraContainer` 仍未建模，`C_EditMode` 仍靠场景回填，不能据此声称真实 71542 客户端的所有行为均已验证。试跑时 `01_smoke_scenario.lua` 的标题仍写“70425 UI”，默认切换时已改为“71542 UI”。
- **试跑阶段未做**：当时没有把默认 pin 从 70425 切到 71542，也没有改插件代码或部署；默认切换、标题/文档同步与实际复跑结果见 K13。

## K13. 2026-12-24：默认 UI pin 从 70425 切到 71542

- **运行器**：`tools/run-sim.py` 的 `CACHE` 改为 `_sim/cache71542`，`BUILD = "1.60.1.71542"`，`UI_REVISION = "d3c9f5a2632e742b0314bd01ac547abf30d4b8f5"`，`--setup` 下载 71542 UI/数据。上游 forever_sim 代码仍来自 forever-core `9380389`；下载/已存在后都由 `_apply_build_pin` 把 `fetch.py`（`BUILD`/`UI_REVISION`）、`sim.lua` 的 `sim.build`、`loader.lua` 的 Forever flavor `build` 三处改成 71542。上游 `MANIFEST.json` 不伪造本地修改后的哈希，这 3 个文件的本地覆写属于已知测试侧 pin，同步上游后要重新应用并核对（可重复执行）。
- **测试/文档**：`01_smoke_scenario.lua` 标题改为“Ding 在 71542 UI 上加载”；`04`/`07` 的测试边界输出由 70425 改为 71542，并保留“API/事件/连击点/C_Traits 由测试桩提供”的说明。工具接入、测试方法、待办同步；旧 `_sim/cache70425` 仅留作对照，不再参与默认命令。
- **切换后回归**：离线 `python tools\run-tests.py` → 863 通过 / 0 失败；默认 `python tools\run-sim.py` 输出 7 个场景全部通过（smoke 标题为 71542，`7 passed, 0 failed`）；默认运行器执行 build 探针得到 `sim.build=1.60.1.71542`、`GetBuildInfo=1.60.1/71542/Oct 16 2026/16001`、flavor `forever`；默认 `python tools\sim-compare.py` 为基线与当前版本各 33 步轨迹、`IDENTICAL`。本轮不改插件，未重跑 `check Ding`、未部署。
