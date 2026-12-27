"""离线测试运行器：用 lupa 内嵌的 Lua 5.1（LuaJIT）跑 harness + 插件代码 + cases。

用法：
    python tools/run-tests.py

不接触游戏，只加载我们自己的 Lua 代码。
"""
import sys
import pathlib
import xml.etree.ElementTree as ET

try:
    import lupa.luajit21 as lua
except ImportError:
    try:
        import lupa.lua51 as lua
    except ImportError:
        print("缺少 lupa：python -m pip install lupa")
        sys.exit(2)

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON_FILES = ["Data.lua", "Names.lua", "Rules.lua", "Core.lua", "Sound.lua", "Runtime.lua", "Areas.lua", "Schemes.lua", "Native.lua", "EditMode.lua", "Transfer.lua", "Config.lua", "Minimap.lua"]


def read(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


def load_addon(rt, prelude=""):
    rt.execute(read(ROOT / "tests" / "harness.lua"))
    if prelude:
        rt.execute(prelude)
    ns = rt.eval("NS")
    for name in ADDON_FILES:
        src = read(ROOT / "addon" / "Ding" / name)
        rt.execute("__chunk = function(...)\n" + src + "\nend")
        fn = rt.globals().__chunk
        try:
            fn("Ding", ns)
        except Exception as exc:  # noqa: BLE001
            print(f"加载 {name} 失败：{exc}")
            raise
    return ns


def validate_bindings() -> None:
    addon_dir = ROOT / "addon" / "Ding"
    root = ET.parse(addon_dir / "Bindings.xml").getroot()
    assert root.tag == "Bindings"
    bindings = root.findall("Binding")
    assert len(bindings) == 1
    binding = bindings[0]
    assert binding.attrib == {
        "name": "DING_OPEN_CONFIG",
        "category": "BINDING_HEADER_DING",
    }
    body = "".join(binding.itertext()).strip()
    assert "Ding_OpenConfigFromBinding()" in body
    toc = (addon_dir / "Ding.toc").read_text(encoding="utf-8")
    assert "Bindings.xml" not in toc


def main() -> int:
    validate_bindings()
    rt = lua.LuaRuntime(unpack_returned_tuples=True)
    load_addon(rt)

    try:
        rt.execute(read(ROOT / "tests" / "cases.lua"))
        rt.execute(read(ROOT / "tests" / "config_cases.lua"))
        rt.execute(read(ROOT / "tests" / "transfer_cases.lua"))
        rt.execute(read(ROOT / "tests" / "runtime_cases.lua"))
        rt.execute(read(ROOT / "tests" / "sound_cases.lua"))
        rt.execute(read(ROOT / "tests" / "minimap_cases.lua"))
    except Exception:
        print(rt.eval("table.concat(LOG, '\\n')"))
        raise

    print(rt.eval("table.concat(LOG, '\\n')"))
    passed = rt.eval("PASS")
    failed = rt.eval("FAIL")

    # 新 Lua 运行时 + 预置角色存档：模拟 /reload 后从 SavedVariables 重新加载。
    reload_rt = lua.LuaRuntime(unpack_returned_tuples=True)
    fixture = read(ROOT / "tests" / "reload_fixture.lua")
    load_addon(reload_rt, fixture)
    reload_rt.execute(read(ROOT / "tests" / "reload_cases.lua"))
    print(reload_rt.eval("table.concat(LOG, '\\n')"))
    passed += reload_rt.eval("PASS")
    failed += reload_rt.eval("FAIL")

    print(f"\n结果：{passed} 通过，{failed} 失败")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
