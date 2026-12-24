#!/usr/bin/env python3
"""Ding 的 forever_sim 无头场景运行器（开发期，不进入插件）。

用法（在仓库根目录）：
    python tools\run-sim.py --setup        # 首次准备 _sim/upstream 与 _sim/cache71542（需联网）
    python tools\run-sim.py                # 跑 _sim/scenarios/*_scenario.lua 全部场景
    python tools\run-sim.py --only=editmode

用 Python 的 lupa（LuaJIT）执行，不要求系统安装 luajit。固定使用上游 forever-core
最新 main（9380389）的 forever_sim，并在测试侧把 UI pin 覆写为当前客户端
1.60.1.71542（上游包原来固定 70425）；下载后由 _apply_build_pin 同步三处版本常量。
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import pathlib
import re
import sys
import tarfile
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
SIM_ROOT = ROOT / "_sim"
UPSTREAM = SIM_ROOT / "upstream"
CACHE = SIM_ROOT / "cache71542"
UI = CACHE / "wow-ui-source"
SIM_LUA = UPSTREAM / "tools" / "forever_sim" / "sim.lua"
FETCH_PY = UPSTREAM / "tools" / "forever_sim" / "fetch.py"
SCENARIOS = SIM_ROOT / "scenarios"

BUILD = "1.60.1.71542"
UI_REVISION = "d3c9f5a2632e742b0314bd01ac547abf30d4b8f5"
# 固定到本包验证过的 forever-core main commit；下载后由 _apply_build_pin 改成 71542 pin，不要跟分支漂移。
UPSTREAM_URL = "https://codeload.github.com/cjber/forever-core/tar.gz/9380389a2d2082f75f50c45fa3cb6d810a7acfb2"
UPSTREAM_SIM_PREFIX = ".agents/skills/wow-forever-addon/tooling/forever_sim/"
UI_URL = f"https://codeload.github.com/Gethe/wow-ui-source/tar.gz/{UI_REVISION}"


def _download(url: str, dest: pathlib.Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_name(dest.name + ".part")
    request = urllib.request.Request(url, headers={"User-Agent": "Ding-forever-sim"})
    with urllib.request.urlopen(request, timeout=300) as response, tmp.open("wb") as handle:
        while True:
            chunk = response.read(1 << 20)
            if not chunk:
                break
            handle.write(chunk)
    os.replace(tmp, dest)


def _extract(tgz: pathlib.Path, target: pathlib.Path, keep) -> None:
    with tarfile.open(tgz, "r:gz") as archive:
        members = archive.getmembers()
        prefix = members[0].name.split("/", 1)[0] + "/"
        for member in members:
            name = member.name
            if not name.startswith(prefix):
                continue
            rel = name[len(prefix):]
            dest = keep(rel)
            if not dest or member.isdir():
                continue
            out = target / dest
            out.parent.mkdir(parents=True, exist_ok=True)
            source = archive.extractfile(member)
            if source is not None:
                out.write_bytes(source.read())


def _apply_build_pin() -> None:
    """Upstream 仍 pin 70425；测试侧把同一份 sim 的版本常量与客户端元数据覆写到 BUILD/UI_REVISION。"""
    sim_dir = UPSTREAM / "tools" / "forever_sim"
    build_number = BUILD.rsplit(".", 1)[-1]
    edits = [
        (sim_dir / "fetch.py", r'(?m)^UI_REVISION = "[^"]+"$', f'UI_REVISION = "{UI_REVISION}"'),
        (sim_dir / "fetch.py", r'(?m)^BUILD = "[^"]+"$', f'BUILD = "{BUILD}"'),
        (sim_dir / "sim.lua", r'(?m)^(\s*sim\.build = )"[^"]+"$', rf'\g<1>"{BUILD}"'),
        (sim_dir / "loader.lua", r'(?m)^(\s*build = )"[^"]+",$', rf'\g<1>"{build_number}",'),
    ]
    for path, pattern, replacement in edits:
        text = path.read_text(encoding="utf-8")
        updated, count = re.subn(pattern, replacement, text, count=1)
        if count != 1:
            raise SystemExit(f"forever_sim pin: 找不到唯一版本常量：{path.name} / {pattern}")
        if updated != text:
            path.write_text(updated, encoding="utf-8")


def ensure_upstream() -> None:
    if not (SIM_LUA.exists() and FETCH_PY.exists()):
        print("forever_sim: 下载上游 forever_sim ...")
        tgz = SIM_ROOT / "forever_sim-upstream.tar.gz"
        _download(UPSTREAM_URL, tgz)
        _extract(
            tgz,
            UPSTREAM,
            lambda rel: rel[len(UPSTREAM_SIM_PREFIX):] if rel.startswith(UPSTREAM_SIM_PREFIX) else None,
        )
        if not SIM_LUA.exists():
            raise SystemExit("forever_sim 下载后仍找不到 sim.lua")
    _apply_build_pin()


def _cache_ready() -> bool:
    needed = [
        UI / "Interface",
        CACHE / "data" / BUILD / "api-calls.lua",
        CACHE / "data" / BUILD / "globalstrings-enUS.lua",
        CACHE / "data" / BUILD / "atlas.lua",
        CACHE / "data" / BUILD / "items-enUS.lua",
    ]
    return all(path.exists() for path in needed)


def ensure_cache() -> None:
    if _cache_ready():
        return
    print(f"forever_sim: 下载/构建 {BUILD} UI 源码与数据缓存（首次需要一分钟左右）...")
    if not (UI / "Interface").exists():
        tgz = CACHE / "wow-ui-source.tgz"
        if not tgz.exists():
            _download(UI_URL, tgz)
            _extract(tgz, UI, lambda rel: rel)
    os.environ.setdefault("FOREVER_SIM_CACHE", str(CACHE))
    spec = importlib.util.spec_from_file_location("ding_forever_sim_fetch", FETCH_PY)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    module.build_undocumented(CACHE, UI)
    module.build_data(CACHE, ["enUS"], False)
    if not _cache_ready():
        raise SystemExit("forever_sim 缓存仍不完整，检查网络后重试")


def _lua_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def _runner_code(
    files: list[pathlib.Path],
    only: str | None,
    verbose: bool,
    addon_dir: str,
    trace_file: str | None,
) -> str:
    # Lua 相对当前工作目录（ROOT）；路径里不要出现中文/绝对盘符。
    file_list = ", ".join(_lua_string(path.resolve().relative_to(ROOT).as_posix()) for path in files)
    cache = _lua_string(CACHE.relative_to(ROOT).as_posix())
    ui = _lua_string(UI.relative_to(ROOT).as_posix())
    filter_lua = _lua_string(only) if only else "nil"
    addon_lua = _lua_string(addon_dir)
    trace_lua = _lua_string(trace_file) if trace_file else "nil"
    return f"""
local Sim = dofile("_sim/upstream/tools/forever_sim/sim.lua")
local rawSimNew = Sim.new
-- 模拟器缺的两个 Forever 客户端函数：只在测试侧补，不改插件；包装 Sim.new 让 sim:reload() 建出的新客户端也带上。
local function prepareSim(sim)
  sim.G.GetGlobalEnvironment = function() return sim.G end
  sim.impl["C_UnitAurasPrivate.GetPrivateAuraAnchors"] = function() return {{}} end
  return sim
end
Sim.new = function(opts) return prepareSim(rawSimNew(opts)) end
local files = {{ {file_list} }}
local cache, ui = {cache}, {ui}
local only, verbose = {filter_lua}, {str(verbose).lower()}
local ADDON_DIR, TRACE_FILE = {addon_lua}, {trace_lua}
local scenarios = {{}}
local function declare(name, options, fn)
  if type(options) == "function" then options, fn = {{}}, options end
  scenarios[#scenarios + 1] = {{ name = name, options = options or {{}}, fn = fn }}
end
for _, file in ipairs(files) do
  local chunk = assert(loadfile(file))
  setfenv(chunk, setmetatable({{
    scenario = declare, Sim = Sim, ADDON = "Ding",
    ADDON_DIR = ADDON_DIR, TRACE_FILE = TRACE_FILE,
  }}, {{ __index = _G }}))
  chunk()
end
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {{}}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end
local passed, failed = 0, 0
for _, sc in ipairs(scenarios) do
  if not only or sc.name:find(only, 1, true) then
    local sim
    local t0 = os.clock()
    local ok, err = xpcall(function()
      local opts = sc.options
      sim = Sim.new({{ cache = cache, ui = ui, verbose = verbose }})
      for _, name in ipairs(opts.blizzardBeforeLogin or {{}}) do
        sim:loadBlizzard(name)
      end
      for name, stubOptions in pairs(opts.stubs or {{}}) do
        sim:stub(name, stubOptions)
      end
      sim:addon(ADDON_DIR, "Ding")
      for _, extra in ipairs(opts.addons or {{}}) do
        sim:addon(extra[1], extra[2])
      end
      sc.fn(sim)
      if not opts.allowErrors then sim:expectNoErrors("Ding") end
      if not opts.allowGamepadTaint and sim.expectNoGamepadTaint then
        sim:expectNoGamepadTaint("Ding")
      end
      if not opts.allowStrandedWaits then sim:expectNoStrandedWaits("Ding") end
      -- 故意不调用 upstream 的 expectNoDisallowedHooks：
      -- 它执行的是上游 WFA-38（禁止 hook 暴雪 Lua 表）的仓库策略，Ding/LibEditMode
      -- 按现有设计 hook EditModeManagerFrame/C_EditMode；这不是客户端运行错误。
    end, debug.traceback)
    local elapsed = os.clock() - t0
    if ok then
      passed = passed + 1
      print(string.format("ok   %-62s %5.1fs", sc.name, elapsed))
    else
      failed = failed + 1
      print(string.format("FAIL %-62s %5.1fs", sc.name, elapsed))
      print("     " .. tostring(err):gsub("\\n", "\\n     "))
      if sim then
        if sim.G and sim.G.DingDB and sim.G.DingDB.errorLog then
          for _, entry in ipairs(sim.G.DingDB.errorLog) do
            print("     Ding log: " .. tostring(entry.kind) .. "/" .. tostring(entry.rule) .. ": " .. tostring(entry.msg))
          end
        end
        print("     client errors:")
        print("     " .. Sim.describe(sim.errors):gsub("\\n", "\\n     "))
      end
    end
  end
end
print(string.format("\\n%d passed, %d failed", passed, failed))
FAILED_COUNT = failed
"""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Ding forever_sim 无头场景运行器")
    parser.add_argument("--setup", action="store_true", help="只准备 _sim/upstream 与 cache，不跑场景")
    parser.add_argument("--only", help="只跑场景名包含该子串的场景")
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--addon-dir", default="addon/Ding", help="被测 Ding 目录（默认 addon/Ding；可指向 _sim/baseline/Ding）")
    parser.add_argument("--trace", help="把场景通过 TRACE_FILE 写出的对比轨迹放到这个路径（可选）")
    parser.add_argument("files", nargs="*", help="可选：显式场景文件路径（默认 _sim/scenarios/*_scenario.lua）")
    args = parser.parse_args(argv)

    ensure_upstream()
    ensure_cache()
    if args.setup:
        print("forever_sim setup: ok")
        return 0
    try:
        import lupa.luajit21 as lua
    except ImportError:
        try:
            import lupa.lua51 as lua
        except ImportError:
            print("需要 lupa：python -m pip install lupa", file=sys.stderr)
            return 2
    files = [pathlib.Path(value) for value in args.files] if args.files else sorted(SCENARIOS.glob("*_scenario.lua"))
    if not files:
        print(f"没有场景文件：{SCENARIOS}", file=sys.stderr)
        return 2
    for path in files:
        if not path.exists():
            print(f"场景文件不存在：{path}", file=sys.stderr)
            return 2
    os.chdir(ROOT)
    runtime = lua.LuaRuntime(unpack_returned_tuples=True)
    addon_dir = (ROOT / args.addon_dir).resolve()
    if not addon_dir.is_dir():
        print(f"被测 Ding 目录不存在：{addon_dir}", file=sys.stderr)
        return 2
    try:
        addon_rel = addon_dir.relative_to(ROOT).as_posix()
    except ValueError:
        print("被测 Ding 目录必须在仓库内（forever_sim 以相对路径加载）", file=sys.stderr)
        return 2
    trace_file = None
    if args.trace:
        trace_path = pathlib.Path(args.trace)
        if not trace_path.is_absolute():
            trace_path = ROOT / trace_path
        trace_path = trace_path.resolve()
        trace_path.parent.mkdir(parents=True, exist_ok=True)
        try:
            trace_file = trace_path.relative_to(ROOT).as_posix()
        except ValueError:
            trace_file = trace_path.as_posix()
    script = _runner_code(files, args.only, args.verbose, addon_rel, trace_file)
    try:
        runtime.execute(script)
    except Exception as exc:  # noqa: BLE001
        print(f"forever_sim 运行器错误：{exc}", file=sys.stderr)
        return 2
    failed = runtime.eval("FAILED_COUNT or 0")
    return 0 if int(failed) == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
