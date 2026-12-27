-- 方案管理、导入导出（编码/校验/清洗/新增方案）离线用例。

local S = NS.Schemes
local T = NS.Transfer
local C = NS.Config
local E = NS.EditMode
local UI = C.ui
local N = NS.Names

local savedNative = NATIVE_LAYOUTS

local function setNative(names)
  local list = {}
  for _, name in ipairs(names) do list[#list + 1] = { layoutName = name } end
  NATIVE_LAYOUTS = list
end

local function resetChar(areas, areaLayout, nextAreaId)
  DingCharacterDB = {
    areas = areas or {},
    areaLayout = areaLayout or {},
    nextAreaId = nextAreaId or 1,
  }
  NS.GetCharacterDB()
  E.staged = {}
  E.dirty = false
  E.savedDuringExit = false
end

local function sampleAreas()
  return {
    {
      id = "area_1", type = "skill", name = "重要",
      skills = {
        { skill = "strike", mode = "ready" },
        { skill = "ghostly_strike", mode = "ready" },
      },
    },
    {
      id = "area_2", type = "track", name = "追踪",
      skills = { { skill = "sap", mode = "selfbuff" } },
    },
  }
end

local function sampleLayout()
  return {
    test = {
      area_1 = {
        position = { point = "CENTER", x = 321.5, y = -45.25 },
        maxCount = 2, align = "center", iconSize = 44, spacing = 5, hidden = true,
      },
      area_2 = { align = "right" },
    },
    ["星"] = { area_1 = { maxCount = 1 } },
  }
end

setNative({ "test", "星" })
resetChar(sampleAreas(), sampleLayout(), 5)

-- 1. 老存档默认迁移 + 方案名/数据。
check("方案数据：老存档自动成为默认方案", DingCharacterDB.activeScheme == "默认"
  and type(DingCharacterDB.otherSchemes) == "table" and next(DingCharacterDB.otherSchemes) == nil)
check("方案数据：默认方案保留原 areas/areaLayout/nextAreaId",
  #DingCharacterDB.areas == 2 and DingCharacterDB.areaLayout.test.area_1.maxCount == 2
  and DingCharacterDB.nextAreaId == 5)
check("方案数据：默认方案名单", S.GetActiveName() == "默认"
  and #S.GetNames() == 1 and S.Count() == 1)
check("方案数据：名称校验（空白/同名）", select(1, S.ValidateName("  ")) == nil
  and select(1, S.ValidateName("默认")) == nil
  and S.ValidateName("  团本  ") == "团本")

-- 1b. 名称白名单与长度：区域名 1–5 个字符、方案名 1–20 个字符，共用同一白名单。
check("名称规则：区域名 1–5 个字符，白名单同方案名，首尾空白裁剪",
  N.ValidateAreaName("重要") == "重要"
  and N.ValidateAreaName("  重要  ") == "重要"
  and N.ValidateAreaName("一二三四五") == "一二三四五"
  and N.ValidateAreaName("追踪1") == "追踪1"
  and N.ValidateAreaName("abc") == "abc"
  and N.ValidateAreaName("A-1_b") == "A-1_b")
check("名称规则：区域名仍限 5 字符并拒绝白名单外字符",
  N.ValidateAreaName("abcdef") == nil
  and N.ValidateAreaName("一二三四五六") == nil
  and N.ValidateAreaName("abcde") == "abcde"
  and N.ValidateAreaName("abcd-") == "abcd-"
  and N.ValidateAreaName("重 要") == nil
  and N.ValidateAreaName("重要!") == nil
  and N.ValidateAreaName("重要😀") == nil
  and N.ValidateAreaName("") == nil)
check("名称规则：方案名白名单 + 20 字符上限",
  N.ValidateSchemeName("  团本  ") == "团本"
  and N.ValidateSchemeName("Raid-1_test") == "Raid-1_test"
  and N.ValidateSchemeName(string.rep("汉", 20)) == string.rep("汉", 20)
  and N.ValidateSchemeName(string.rep("A", 20)) == string.rep("A", 20))
check("名称规则：方案名超 20 字符或含非法字符拒绝",
  N.ValidateSchemeName(string.rep("汉", 21)) == nil
  and N.ValidateSchemeName("Raid 1") == nil
  and N.ValidateSchemeName("Raid.1") == nil
  and N.ValidateSchemeName("方案/1") == nil
  and N.ValidateSchemeName("方案+1") == nil
  and N.ValidateSchemeName("方案·1") == nil
  and N.ValidateSchemeName("方案😀") == nil
  and N.ValidateSchemeName("") == nil)
check("名称规则：前端过滤只保留白名单并截断",
  N.SanitizeAreaInput("重 a要1！三四五六") == "重a要1三"
  and N.SanitizeAreaInput("A-1_b6") == "A-1_b"
  and N.SanitizeSchemeInput(" 方案A-1_b.2/😀") == "方案A-1_b2"
  and N.SanitizeSchemeInput(string.rep("A", 20) .. "B") == string.rep("A", 20)
  and N.SanitizeSchemeInput("一二三四五六七八九十一二三四五六七八九十甲")
    == string.rep("一二三四五六七八九十", 2))
check("名称规则：ValidateName 同步拒绝非法/超长方案名",
  S.ValidateName(string.rep("汉", 21)) == nil
  and S.ValidateName("Raid 1") == nil
  and S.ValidateName("Raid-1") == "Raid-1")
local badAreaName, badAreaErr = NS.Areas.Create("重要!", "skill")
local blankAreaName, blankAreaErr = NS.Areas.Create("a b", "skill")
local longAreaName = NS.Areas.Create("一二三四五六", "skill")
local badRename, badRenameErr = NS.Areas.Rename("area_1", "重要!")
check("名称规则：区域 Create/Rename 拒绝非法/超长且不改数据",
  badAreaName == nil and type(badAreaErr) == "string"
  and blankAreaName == nil and type(blankAreaErr) == "string"
  and longAreaName == nil and badRename == nil and type(badRenameErr) == "string"
  and #DingCharacterDB.areas == 2 and DingCharacterDB.areas[1].name == "重要")
local allowedRename = NS.Areas.Rename("area_1", "A-1_b")
check("名称规则：区域改名接受字母/数字/-/_（仍限 5 字符）",
  allowedRename == true and NS.Areas.Find("area_1").name == "A-1_b")
NS.Areas.Rename("area_1", "重要")

-- 2. 编码解码往返（中文名、小数、布尔、数组、对象）。
local exported = assert(T.ExportScheme("默认"))
check("导入导出：导出带版本前缀", type(exported) == "string" and exported:match("^DING1:%d+:%d+:[A-Za-z0-9+/=]+$") ~= nil)
local decoded = assert(T.DecodeText(exported))
check("导入导出：解码保留方案名与 nextAreaId", decoded.name == "默认" and decoded.nextAreaId == 5)
check("导入导出：解码保留中文区域与技能数组", #decoded.areas == 2 and decoded.areas[1].name == "重要"
  and decoded.areas[1].skills[1].skill == "strike" and decoded.areas[2].type == "track")
check("导入导出：解码保留布局小数/布尔/显示字段",
  decoded.areaLayout.test.area_1.position.x == 321.5
  and decoded.areaLayout.test.area_1.position.y == -45.25
  and decoded.areaLayout.test.area_1.hidden == true
  and decoded.areaLayout.test.area_1.iconSize == 44
  and decoded.areaLayout.test.area_2.align == "right"
  and decoded.areaLayout["星"].area_1.maxCount == 1)

-- 3. 损坏/版本/校验失败。
check("导入数据：改版本被拒", select(1, T.DecodeText(exported:gsub("^DING1:", "DING2:"))) == nil)
check("导入数据：截断被拒", select(1, T.DecodeText(exported:sub(1, #exported - 8))) == nil)
local badSum = exported:gsub("^(DING1:%d+:)%d+:", "%10:", 1)
check("导入数据：校验码不符被拒", select(1, T.DecodeText(badSum)) == nil)
check("导入数据：非 Ding 文本被拒", select(1, T.DecodeText("hello")) == nil)
check("导入数据：空白被拒", select(1, T.DecodeText("   ")) == nil)

-- 4. 校验清洗：未知区域记录/空桶丢弃，未知技能保留，超范围整单拒绝。
local function rawPayload(overrides)
  local payload = {
    name = "备份",
    areas = {
      { id = "area_1", type = "skill", name = "重要",
        skills = { { skill = "unknown_skill", mode = "unknown_mode" } } },
    },
    areaLayout = {
      test = {
        area_1 = { maxCount = 3 },
        area_missing = { maxCount = 2 },
      },
      empty = { area_missing = { maxCount = 2 } },
    },
    nextAreaId = 1,
  }
  for k, v in pairs(overrides or {}) do payload[k] = v end
  return assert(T.EncodePayload(payload))
end

local cleanedPlan = assert(T.PlanImport(rawPayload()))
check("导入清洗：丢弃不存在的区域记录与空布局桶",
  cleanedPlan.payload.areaLayout.test.area_missing == nil
  and cleanedPlan.payload.areaLayout.test.area_1.maxCount == 3
  and cleanedPlan.payload.areaLayout.empty == nil)
check("导入清洗：未知技能/模式按约定保留", cleanedPlan.payload.areas[1].skills[1].skill == "unknown_skill"
  and cleanedPlan.payload.areas[1].skills[1].mode == "unknown_mode")
check("导入清洗：nextAreaId 至少为最大区域 id + 1",
  assert(T.PlanImport(rawPayload({ areas = { { id = "area_7", type = "skill", name = "甲", skills = {} } } }))).payload.nextAreaId == 8)

local badLayout = rawPayload({ areaLayout = { test = { area_1 = { iconSize = 999 } } } })
local badPlan, badErr = T.PlanImport(badLayout)
check("导入校验：字段超范围整单拒绝", badPlan == nil and tostring(badErr):find("图标尺寸") ~= nil)
local dupPlan = T.PlanImport(rawPayload({ areas = {
  { id = "area_1", type = "skill", name = "甲", skills = {} },
  { id = "area_1", type = "skill", name = "乙", skills = {} },
} }))
check("导入校验：区域 id 重复拒绝", dupPlan == nil)
local badTypePlan = T.PlanImport(rawPayload({ areas = { { id = "area_1", type = "bad", name = "甲", skills = {} } } }))
check("导入校验：未知区域类型拒绝", badTypePlan == nil)
local badPosPlan = T.PlanImport(rawPayload({ areaLayout = { test = { area_1 = { position = { point = "CENTER", x = "0", y = 0 } } } } }))
check("导入校验：非数字位置拒绝", badPosPlan == nil)

local noNamePayload = assert(T.EncodePayload({ areas = {}, areaLayout = {}, nextAreaId = 1 }))
check("导入校验：编码方案名必填且合规",
  T.PlanImport(noNamePayload) == nil
  and T.PlanImport(rawPayload({ name = "" })) == nil
  and T.PlanImport(rawPayload({ name = string.rep("汉", 21) })) == nil
  and T.PlanImport(rawPayload({ name = "备份.1" })) == nil
  and T.PlanImport(rawPayload({ name = "备份 1" })) == nil)
local function areasWithName(areaName)
  return rawPayload({ areas = { { id = "area_1", type = "skill", name = areaName, skills = {} } } })
end
local planAbc = T.PlanImport(areasWithName("abc"))
local planHan1 = T.PlanImport(areasWithName("重1"))
local planSymbols = T.PlanImport(areasWithName("A-1_b"))
check("导入校验：编码内区域名按 1–5 字符同一白名单整单校验",
  planAbc and planAbc.payload.areas[1].name == "abc"
  and planHan1 and planHan1.payload.areas[1].name == "重1"
  and planSymbols and planSymbols.payload.areas[1].name == "A-1_b"
  and T.PlanImport(areasWithName("一二三四五六")) == nil
  and T.PlanImport(areasWithName("重 要")) == nil
  and T.PlanImport(areasWithName("重要!")) == nil
  and assert(T.PlanImport(areasWithName("重要"))).payload.areas[1].name == "重要")

-- 5. 原生布局缺失：两种选择与新增方案语义。
local plan = assert(T.PlanImport(exported))
setNative({ "test" })
local planMissing = assert(T.PlanImport(exported))
check("原生布局缺失：列出缺失布局名", #planMissing.missing == 1 and planMissing.missing[1] == "星")
local beforeCount = S.Count()
local blocked, blockErr = T.ApplyImport(planMissing, "导入方案", false)
check("原生布局缺失：不忽略时拒绝且不改数据", blocked == nil and blockErr == "missing_layouts"
  and S.Count() == beforeCount and not S.Exists("导入方案"))
local ignored, ignoreErr = T.ApplyImport(planMissing, "导入方案", true)
check("原生布局缺失：忽略后新增方案、不覆盖当前", ignored == true and S.Exists("导入方案")
  and S.GetActiveName() == "默认" and S.Count() == 2)
local imported = S.GetData("导入方案")
check("原生布局缺失：只丢弃缺失布局数据，保留已有布局和区域",
  imported.areaLayout["星"] == nil and imported.areaLayout.test.area_1.maxCount == 2
  and #imported.areas == 2 and imported.nextAreaId == 5)
check("导入新增：不覆盖已有方案的数据", #DingCharacterDB.areas == 2
  and DingCharacterDB.areaLayout["星"].area_1.maxCount == 1)
check("导入新增：重名拒绝", select(1, T.ApplyImport(plan, "默认", true)) == nil)
check("导入新增：空名拒绝", select(1, T.ApplyImport(plan, " ", true)) == nil)

-- 6. 方案 CRUD/切换/复制/重命名/删除/上限。
resetChar(sampleAreas(), sampleLayout(), 5)

local okCreate = S.Create("团本")
check("方案切换：新建空白方案并切过去", okCreate == true and S.GetActiveName() == "团本"
  and #S.GetData("团本").areas == 0 and S.GetData("团本").nextAreaId == 1)
check("方案切换：旧方案原数据留在其他方案", S.Count() == 2
  and #S.GetData("默认").areas == 2 and S.GetData("默认").areaLayout.test.area_1.maxCount == 2
  and S.GetData("默认").nextAreaId == 5)
local newArea = NS.Areas.Create("团本区", "skill")
check("方案隔离：新方案独立 nextAreaId/区域", newArea and newArea.id == "area_1"
  and S.GetData("团本").nextAreaId == 2 and #S.GetData("默认").areas == 2)
check("方案切换：切回默认恢复原数据", S.Switch("默认") == true and S.GetActiveName() == "默认"
  and #DingCharacterDB.areas == 2 and S.GetData("团本").areas[1].name == "团本区")

check("方案复制：复制后选中副本且深拷贝", S.Copy("默认", "默认副本") == true
  and S.GetActiveName() == "默认副本" and S.Count() == 3)
local copyData = S.GetData("默认副本")
local sourceData = S.GetData("默认")
check("方案复制：副本独立", sourceData.areaLayout ~= copyData.areaLayout
  and sourceData.areaLayout.test ~= copyData.areaLayout.test)
copyData.areas[1].name = "改副本"
check("方案复制：改副本不影响来源", sourceData.areas[1].name == "重要"
  and DingCharacterDB.areas[1].name == "改副本")
check("方案复制：切回后恢复原方案", S.Switch("默认") == true
  and S.GetActiveName() == "默认" and DingCharacterDB.areas[1].name == "重要"
  and S.GetData("默认副本").areas[1].name == "改副本")
check("方案重命名：其他方案迁移且不丢数据", S.Rename("默认副本", "改名副本") == true
  and not S.Exists("默认副本") and S.Exists("改名副本")
  and S.GetData("改名副本").areas[1].name == "改副本")
check("方案重命名：当前方案改名", S.Rename("默认", "默认改") == true
  and S.GetActiveName() == "默认改" and S.Exists("默认改") and not S.Exists("默认"))
check("方案删除：删除非当前方案", S.Delete("团本") == true and not S.Exists("团本"))
check("方案删除：删除当前方案切到剩余方案", S.Switch("改名副本") == true
  and S.Delete("改名副本") == true
  and S.GetActiveName() == "默认改" and S.Count() == 1)
local lastOk, lastErr = S.Delete("默认改")
check("方案删除：最后一个方案禁止删除", lastOk == nil and lastErr == "至少保留一个方案。"
  and S.Exists("默认改") and S.Count() == 1)

resetChar(sampleAreas(), sampleLayout(), 5)
S.Create("第二")
S.Switch("默认")
check("方案复制：复制非当前方案后切到副本", S.Copy("第二", "第二副本") == true
  and S.GetActiveName() == "第二副本" and S.Exists("默认") and S.Exists("第二")
  and #S.GetData("第二副本").areas == 0)

resetChar({}, {}, 1)
local extraSchemeNames = { "二", "三", "四", "五", "六", "七", "八", "九", "十" }
local extraSchemesOk = true
for _, name in ipairs(extraSchemeNames) do
  if not S.Create(name) then extraSchemesOk = false end
end
check("方案上限：可达 10 个", extraSchemesOk and S.Count() == 10 and S.GetActiveName() == "十")
local overOk, overErr = S.Create("十一")
check("方案上限：第 11 个拒绝", overOk == nil and overErr == "最多 10 个方案。")
check("方案上限：满 10 个后复制/导入拒绝且当前方案不变",
  select(1, S.Copy("默认", "副本")) == nil and select(1, S.AddImported("导入", {}, {}, 1)) == nil
  and S.GetActiveName() == "十")
local realShowTransientError = C.ShowTransientError
local limitMessages = {}
C.ShowTransientError = function(message) limitMessages[#limitMessages + 1] = message end
C.OpenSchemeCreateDialog()
C.OpenSchemeCopyDialog("默认")
C.OpenSchemeImportDialog()
C.ShowTransientError = realShowTransientError
check("方案上限：满 10 个时配置窗口新建/复制/导入都提示上限且不打开弹窗",
  #limitMessages == 3 and limitMessages[1] == "最多 10 个方案。"
  and limitMessages[2] == "最多 10 个方案。" and limitMessages[3] == "最多 10 个方案。"
  and C.dialog == nil)

-- 7. 原生布局生命周期同步所有方案。
resetChar(sampleAreas(), sampleLayout(), 5)
S.Create("第二方案")
S.Switch("默认")
DingCharacterDB.otherSchemes["第二方案"].areaLayout = {
  test = { area_1 = { maxCount = 4 } },
  ["星"] = { area_1 = { maxCount = 2 } },
}
NS.LayoutData.Copy("原布局不存在", "新布局")
check("全方案布局同步：复制目标覆盖所有方案", DingCharacterDB.areaLayout["新布局"] == nil
  and DingCharacterDB.otherSchemes["第二方案"].areaLayout["新布局"] == nil)
DingCharacterDB.areaLayout["来源"] = { area_1 = { maxCount = 3 } }
DingCharacterDB.otherSchemes["第二方案"].areaLayout["来源"] = { area_1 = { maxCount = 5 } }
NS.LayoutData.Copy("来源", "复制")
check("全方案布局同步：新建复制各方案自己的来源",
  DingCharacterDB.areaLayout["复制"].area_1.maxCount == 3
  and DingCharacterDB.otherSchemes["第二方案"].areaLayout["复制"].area_1.maxCount == 5
  and DingCharacterDB.areaLayout["复制"] ~= DingCharacterDB.areaLayout["来源"])
NS.LayoutData.Rename("来源", "改名布局")
check("全方案布局同步：重命名所有方案", DingCharacterDB.areaLayout["来源"] == nil
  and DingCharacterDB.otherSchemes["第二方案"].areaLayout["来源"] == nil
  and DingCharacterDB.areaLayout["改名布局"].area_1.maxCount == 3
  and DingCharacterDB.otherSchemes["第二方案"].areaLayout["改名布局"].area_1.maxCount == 5)
NS.LayoutData.Delete("改名布局")
check("全方案布局同步：删除所有方案", DingCharacterDB.areaLayout["改名布局"] == nil
  and DingCharacterDB.otherSchemes["第二方案"].areaLayout["改名布局"] == nil)
local secondLayoutAreaBefore = DingCharacterDB.otherSchemes["第二方案"].areaLayout.test
NS.Areas.Delete("area_1")
check("区域删除：只清理当前方案，不动其他方案同 id 记录",
  DingCharacterDB.areaLayout.test.area_1 == nil
  and DingCharacterDB.otherSchemes["第二方案"].areaLayout.test == secondLayoutAreaBefore
  and secondLayoutAreaBefore.area_1 ~= nil)

-- 8. 配置窗口方案下拉/新建方案弹窗（离线桩）。
resetChar({}, {}, 1)
setNative({ "test", "星" })
C.Open()
check("配置窗口：方案下拉显示当前方案名", UI.schemeDropdown ~= nil and UI.schemeDropdown.text == "默认")
C.OpenSchemeCreateDialog()
check("配置窗口：新建方案弹窗有名称输入框", C.dialog and C.dialog.kind == "scheme_new"
  and UI.modalNameBox ~= nil and UI.modalConfirm ~= nil)
UI.modalNameBox:SetText("窗口新方案")
local clickConfirm = UI.modalConfirm:GetScript("OnClick")
if clickConfirm then clickConfirm(UI.modalConfirm) end
check("配置窗口：新建方案弹窗创建并切换", S.GetActiveName() == "窗口新方案"
  and C.dialog == nil and UI.schemeDropdown.text == "窗口新方案")

C.OpenSchemeExportDialog()
check("配置窗口：导出弹窗显示并全选当前方案编码", C.dialog and C.dialog.kind == "scheme_export"
  and UI.modalExportBox ~= nil and UI.modalExportBox.highlighted == true)
local exportedText = UI.modalExportBox and UI.modalExportBox:GetText() or ""
check("配置窗口：导出弹窗文本可解码为当前方案", type(exportedText) == "string"
  and assert(T.DecodeText(exportedText)).name == "窗口新方案")
C.Close()

-- 9. 名称输入前端过滤 + 配置窗口导入弹窗两阶段。
resetChar(sampleAreas(), sampleLayout(), 5)
setNative({ "test", "星" })
C.Open()
local function FireUserText(box, text)
  box:SetText(text)
  local onChange = box:GetScript("OnTextChanged")
  if onChange then onChange(box, true) end
  return box:GetText()
end
local function ClickModalConfirm()
  local button = UI.modalConfirm
  if button then button:GetScript("OnClick")(button) end
end
local function ClickModalCancel()
  local button = UI.modalCancel
  if button then button:GetScript("OnClick")(button) end
end
assert(UI.plusTab and UI.plusTab._customOnMouseUp)
UI.plusTab._customOnMouseUp(UI.plusTab, "LeftButton", true)
check("名称输入：区域名框仍限 5 字符，按方案白名单静默过滤超长截断",
  C.dialog and C.dialog.kind == "create"
  and UI.modalNameBox.maxLetters == 5
  and FireUserText(UI.modalNameBox, "重a要1！二三四五六") == "重a要1二")
UI.modalNameBox:SetText("abc123")
local areaOnChange = UI.modalNameBox:GetScript("OnTextChanged")
if areaOnChange then areaOnChange(UI.modalNameBox, false) end
check("名称输入：非用户输入不清洗（旧名称原样预填）", UI.modalNameBox:GetText() == "abc123")
ClickModalCancel()
check("名称输入：取消区域弹窗关闭", C.dialog == nil)

C.OpenSchemeCreateDialog()
check("名称输入：方案名框上限 20，非法字符过滤、超长截断",
  C.dialog and C.dialog.kind == "scheme_new"
  and UI.modalNameBox.maxLetters == 20
  and FireUserText(UI.modalNameBox, "方案 A-1_b.2/😀") == "方案A-1_b2"
  and FireUserText(UI.modalNameBox, string.rep("A", 20) .. "B") == string.rep("A", 20))
ClickModalCancel()
check("名称输入：取消方案弹窗关闭", C.dialog == nil)

local importText = assert(T.ExportScheme("默认"))
local importBeforeCount = S.Count()
setNative({ "test" })
C.OpenSchemeImportDialog()
check("导入弹窗：初始紧凑、只有编码框与导入按钮",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "input"
  and UI.modalImportBox ~= nil and UI.modalNameBox == nil
  and UI.modalConfirm.text == "导入" and UI.modalPanel:GetHeight() == 320)
UI.modalImportBox:SetText("not-a-code")
ClickModalConfirm()
check("导入弹窗：解析失败停在输入阶段并保留错误",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "input"
  and UI.modalNameBox == nil and UI.modalConfirm.text == "导入"
  and type(C.dialog.error) == "string" and S.Count() == importBeforeCount)
UI.modalImportBox:SetText(importText)
ClickModalConfirm()
check("导入弹窗：解析成功预填名称并改为保存，不落库",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "parsed"
  and UI.modalNameBox ~= nil and UI.modalNameBox:GetText() == "默认"
  and UI.modalNameBox.maxLetters == 20
  and UI.modalImportBox and UI.modalImportBox.enabled == false
  and UI.modalConfirm.text == "保存" and UI.modalPanel:GetHeight() == 380
  and S.Count() == importBeforeCount and not S.Exists("弹窗导入"))
ClickModalConfirm()
check("导入弹窗：保存时重名报错且停在保存阶段",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "parsed"
  and type(C.dialog.error) == "string" and UI.modalConfirm.text == "保存"
  and S.Count() == importBeforeCount)
UI.modalNameBox:SetText("   ")
ClickModalConfirm()
check("导入弹窗：保存时空名报错",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "parsed"
  and type(C.dialog.error) == "string" and S.Count() == importBeforeCount)
UI.modalNameBox:SetText("非法!名称")
ClickModalConfirm()
check("导入弹窗：保存时非法字符报错",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "parsed"
  and type(C.dialog.error) == "string" and S.Count() == importBeforeCount)
UI.modalNameBox:SetText("弹窗导入")
ClickModalConfirm()
check("导入弹窗：名称通过后缺布局进入确认，仍未落库",
  C.dialog and C.dialog.kind == "scheme_missing"
  and UI.modalConfirm and UI.modalConfirm.text == "忽略并导入"
  and UI.modalCancel and UI.modalCancel.text == "不导入"
  and S.Count() == importBeforeCount and not S.Exists("弹窗导入"))
ClickModalCancel()
check("导入弹窗：不导入返回已解析阶段并保留缓存与名称",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "parsed"
  and C.dialog.plan ~= nil and UI.modalNameBox:GetText() == "弹窗导入"
  and UI.modalImportBox.enabled == false and UI.modalConfirm.text == "保存"
  and S.Count() == importBeforeCount and not S.Exists("弹窗导入"))
ClickModalConfirm()
check("导入弹窗：再次保存重新进入缺布局确认",
  C.dialog and C.dialog.kind == "scheme_missing" and S.Count() == importBeforeCount)
ClickModalConfirm()
check("导入弹窗：忽略并导入后落库且不切换",
  C.dialog == nil and S.Exists("弹窗导入") and S.GetActiveName() == "默认"
  and S.Count() == importBeforeCount + 1
  and S.GetData("弹窗导入").areaLayout["星"] == nil)

setNative({ "test", "星" })
C.OpenSchemeImportDialog()
UI.modalImportBox:SetText(assert(T.ExportScheme("默认")))
ClickModalConfirm()
check("导入弹窗：无缺布局解析后进入保存阶段",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "parsed"
  and UI.modalNameBox ~= nil)
UI.modalNameBox:SetText("直存_1-副本")
ClickModalConfirm()
check("导入弹窗：无缺布局时保存直接落库并关闭",
  C.dialog == nil and S.Exists("直存_1-副本") and S.GetActiveName() == "默认"
  and S.Count() == importBeforeCount + 2)

C.OpenSchemeImportDialog()
check("导入弹窗：重新打开不保留上次解析",
  C.dialog and C.dialog.kind == "scheme_import" and C.dialog.phase == "input"
  and C.dialog.plan == nil and C.dialog.text == "" and UI.modalNameBox == nil)
C.Close()
check("导入弹窗：关闭配置窗口清空缓存", C.dialog == nil)

-- 9b. 旧存档里的不合规名称原样保留；要改名必须改成合规名称；旧导出按新规拒绝。
resetChar({ { id = "area_1", type = "skill", name = "旧名称abc", skills = {} } }, {}, 2)
DingCharacterDB.activeScheme = "旧方案!"
DingCharacterDB.otherSchemes = {}
NS.GetCharacterDB()
local oldExport = assert(T.ExportScheme("旧方案!"))
check("旧数据：不合规区域/方案名可读取、导出",
  S.GetActiveName() == "旧方案!" and NS.Areas.Find("area_1").name == "旧名称abc"
  and type(oldExport) == "string")
check("旧数据：含非法名称的旧导出不能再导入", T.PlanImport(oldExport) == nil)
local sameOldArea, sameOldAreaErr = NS.Areas.Rename("area_1", "旧名称abc")
check("旧数据：不改旧名重命名区域被拒且数据不变",
  sameOldArea == nil and type(sameOldAreaErr) == "string"
  and NS.Areas.Find("area_1").name == "旧名称abc")
check("旧数据：区域改成合规名成功",
  NS.Areas.Rename("area_1", "新名") == true and NS.Areas.Find("area_1").name == "新名")
local sameOldScheme, sameOldSchemeErr = S.Rename("旧方案!", "旧方案!")
check("旧数据：不改旧名重命名方案被拒且数据不变",
  sameOldScheme == nil and type(sameOldSchemeErr) == "string"
  and S.GetActiveName() == "旧方案!")
check("旧数据：方案改成合规名成功",
  S.Rename("旧方案!", "新方案") == true and S.GetActiveName() == "新方案")

-- 10. 切换方案保持左侧选中；新方案没有该区域 id 时才回退技能池。
resetChar(sampleAreas(), sampleLayout(), 5)
setNative({ "test", "星" })
C.Open()
S.Copy("默认", "副本")
S.Switch("默认")
C.view, C.selectedAreaId = "area", "area_1"
C.Refresh()
check("切换方案：切换前选中的区域是 area_1", C.view == "area" and C.selectedAreaId == "area_1"
  and UI.displayHeader ~= nil and #UI.shownTiles == 2)
C.ApplySchemeSwitch("副本")
check("切换方案：保持左侧区域选中状态且内容来自新方案",
  S.GetActiveName() == "副本" and C.view == "area" and C.selectedAreaId == "area_1"
  and UI.displayHeader ~= nil and #UI.shownTiles == 2)
table.remove(S.GetData("默认").areas, 1)
C.ApplySchemeSwitch("默认")
check("切换方案：新方案没有选中的区域 id 时回退技能池",
  S.GetActiveName() == "默认" and C.view == "pool" and C.selectedAreaId == nil)
C.Close()

NATIVE_LAYOUTS = savedNative
print("SUMMARY: " .. tostring(PASS) .. " passed, " .. tostring(FAIL) .. " failed")
return PASS, FAIL
