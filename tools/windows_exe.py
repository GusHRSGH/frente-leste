"""Builds the Windows game with its own icon and name.

    python tools/windows_exe.py GODOT.exe [build/Ostfront.exe]

Godot writes icon and version into the program only with an outside tool (rcedit). Windows can do it by itself, so the
export template is copied to build/template/, gets our icon and our name, and the export starts from that copy
(export_presets.cfg, custom_template/release). It is done on the template and not on the finished game because the game's
data hangs on the end of the program and rewriting its resources would cut it off.
"""
import ctypes
import os
import re
import shutil
import struct
import subprocess
import sys
from ctypes import wintypes as w
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RELEASE = ROOT / "build" / "template" / "windows_release.exe"
NAME = "Under Orders: Ostfront"
US = 0x0409


def version():
    return re.search(r'VERSION := "v([\d.]+)"', (ROOT / "scripts/ui/main_menu.gd").read_text(encoding="utf-8"))[1]


def block(key, value=b"", kids=b"", text=False):
    """One node of a VERSIONINFO tree."""
    pad = lambda b: b + b"\0" * (-len(b) % 4)
    head = pad(struct.pack("<HHH", 0, len(value) // 2 if text else len(value), int(text)) + (key + "\0").encode("utf-16-le"))
    out = pad(head + value) + kids if kids else head + value
    return struct.pack("<H", len(out)) + out[2:]


def version_info(ver):
    n = ([int(x) for x in ver.split(".")] + [0, 0, 0])[:4]
    hi, lo = n[0] << 16 | n[1], n[2] << 16 | n[3]
    fixed = struct.pack("<13I", 0xFEEF04BD, 0x10000, hi, lo, hi, lo, 0x3F, 0, 0x40004, 1, 0, 0, 0)
    words = {"FileDescription": NAME, "ProductName": NAME, "FileVersion": ver, "ProductVersion": ver, "InternalName": "Ostfront",
             "OriginalFilename": "Ostfront.exe", "CompanyName": "Ostfront", "LegalCopyright": "Ostfront. Made with Godot Engine (MIT)"}
    pad = lambda b: b + b"\0" * (-len(b) % 4)
    strings = b"".join(pad(block(k, (v + "\0").encode("utf-16-le"), text=True)) for k, v in words.items())
    table = block("StringFileInfo", kids=block("040904b0", kids=strings, text=True), text=True)
    var = block("VarFileInfo", kids=block("Translation", struct.pack("<HH", US, 1200)), text=True)
    return block("VS_VERSION_INFO", fixed, pad(table) + var)


def dress(exe, ico, ver):
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.BeginUpdateResourceW.restype = w.HANDLE
    k.BeginUpdateResourceW.argtypes = [w.LPCWSTR, w.BOOL]
    k.UpdateResourceW.argtypes = [w.HANDLE, ctypes.c_void_p, ctypes.c_void_p, w.WORD, ctypes.c_char_p, w.DWORD]
    k.EndUpdateResourceW.argtypes = [w.HANDLE, w.BOOL]
    k.LoadLibraryExW.restype = w.HMODULE
    k.LoadLibraryExW.argtypes = [w.LPCWSTR, w.HANDLE, w.DWORD]
    k.FreeLibrary.argtypes = [w.HMODULE]
    k.EnumResourceNamesW.argtypes = [w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
    k.EnumResourceLanguagesW.argtypes = [w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
    # what is there already goes: the engine's robot and its name
    old, lib = [], k.LoadLibraryExW(str(exe), None, 2)
    each_lang = ctypes.WINFUNCTYPE(w.BOOL, w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, w.WORD, ctypes.c_void_p)
    each_name = ctypes.WINFUNCTYPE(w.BOOL, w.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)

    def on_name(mod, kind, name, _):
        key = name if name < 65536 else ctypes.wstring_at(name)
        k.EnumResourceLanguagesW(mod, kind, name, ctypes.cast(each(kind, key), ctypes.c_void_p), None)
        return True

    keep = []

    def each(kind, key):
        cb = each_lang(lambda m, t, nm, lang, p: (old.append((kind, key, lang)), True)[1])
        keep.append(cb)
        return cb

    cb = each_name(on_name)
    for kind in (3, 14, 16):  # icon, icon group, version
        k.EnumResourceNamesW(lib, kind, ctypes.cast(cb, ctypes.c_void_p), None)
    k.FreeLibrary(lib)

    def check(ok):
        if not ok:
            raise ctypes.WinError(ctypes.get_last_error())

    h = k.BeginUpdateResourceW(str(exe), False)
    check(h)
    texts = []

    def put(kind, key, lang, data):
        if isinstance(key, str):
            texts.append(ctypes.create_unicode_buffer(key))
            key = ctypes.addressof(texts[-1])
        check(k.UpdateResourceW(h, kind, key, lang, data, len(data) if data else 0))

    for kind, key, lang in old:
        put(kind, key, lang, None)
    raw = Path(ico).read_bytes()
    count = struct.unpack_from("<H", raw, 4)[0]
    group = struct.pack("<HHH", 0, 1, count)
    for i in range(count):
        wd, ht, col, zero, planes, bits, size, at = struct.unpack_from("<BBBBHHII", raw, 6 + 16 * i)
        put(3, i + 1, US, raw[at:at + size])
        group += struct.pack("<BBBBHHIH", wd, ht, col, zero, planes, bits, size, i + 1)
    put(14, 1, US, group)
    put(16, 1, US, version_info(ver))
    check(k.EndUpdateResourceW(h, False))
    return len(old)


def main():
    godot, out = Path(sys.argv[1]), Path(sys.argv[2] if len(sys.argv) > 2 else ROOT / "build/Ostfront.exe").absolute()
    # Refresh Godot's generated global class registry before compiling the release.
    from run_tests import validate
    imported = subprocess.run([str(godot), "--headless", "--path", str(ROOT), "--import"],
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              encoding="utf-8", errors="replace", timeout=600)
    validate(imported.returncode, imported.stdout)
    stock = Path(os.environ["APPDATA"]) / "Godot/export_templates/4.3.stable/windows_release_x86_64.exe"
    RELEASE.parent.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    shutil.copyfile(stock, RELEASE)
    gone = dress(RELEASE, ROOT / "assets/branding/ostfront.ico", version())
    print(f"template: {gone} old resources out, icon and version {version()} in")
    try:
        result = subprocess.run([str(godot), "--headless", "--path", str(ROOT), "--export-release", "Windows Desktop", str(out)],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                encoding="utf-8", errors="replace")
        validate(result.returncode, result.stdout)
    finally:
        shutil.rmtree(RELEASE.parent)
    print(f"Exported {out} ({out.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
