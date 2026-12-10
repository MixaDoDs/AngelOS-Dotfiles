"""Switch saved profiles using the real selector and KDL validator in a temporary home."""
import json
import os
from pathlib import Path
import subprocess
import tempfile


SHELL = Path(__file__).resolve().parents[2]

with tempfile.TemporaryDirectory(prefix="aos-desktop10-keys-") as tmp:
    home = Path(tmp)
    env = dict(os.environ, HOME=tmp)
    env.pop("NIRI_SOCKET", None)
    cfg = home / ".config/niri/cfg"
    cfg.mkdir(parents=True)
    (cfg.parent / "config.kdl").write_text('include "cfg/keybinds.kdl"\n')
    settings = home / ".config/angelos/settings.json"
    settings.parent.mkdir()
    selector = cfg / "keybinds.kdl"
    user_block = '\nbinds {\n    Mod+F10 { spawn "custom-app"; }\n}\n'
    selector.write_text('include "keybinds-common.kdl"\ninclude "keybinds-pixel.kdl"\n' + user_block)

    def run(script, *args):
        result = subprocess.run(["python3", str(SHELL / "scripts" / script), *args], env=env,
                                capture_output=True, text=True)
        return result.returncode, json.loads(result.stdout)

    for index, (skin, profile) in enumerate([("desktop10", "desktop10"), ("classic", "pixel"), ("desktop10", "desktop10")]):
        settings.write_text(json.dumps({"settingsUi": {"skin": skin}}))
        code, result = run("keyprofile.py", "sync")
        assert code == 0 and result["profile"] == profile and result["changed"], result
        assert selector.read_text().endswith(user_block)
        code, shown = run("keybinds.py")
        assert code == 0 and shown["profile"] == profile, shown
        assert Path(shown["file"]).name == f"keybinds-{profile}.kdl", shown
        if index == 0:
            assert {"Mod+Ctrl+D", "Mod+Ctrl+F4"}.issubset({b["key"] for b in shown["binds"]}), shown
            ops = [{"op": "add", "key": "Mod+F11", "action": 'spawn "custom-launcher"'}]
            code, result = run("keybinds.py", json.dumps(ops))
            assert code == 0 and result["ok"], result
        else:
            assert any(b["key"] == "Mod+F11" for b in shown["binds"]) == (skin == "desktop10")

    valid_selector = selector.read_text()
    invalid_selector = valid_selector + "unexpected-kdl-node;\n"
    selector.write_text(invalid_selector)
    code, result = run("keyprofile.py", "sync")
    assert code == 1 and result["error"] and selector.read_text() == invalid_selector, result
    selector.write_text(valid_selector)

    settings.write_text('{"settingsUi":{"skin":"classic"}}')
    assert run("keyprofile.py", "sync")[0] == 0
    before = selector.read_text()
    (cfg / "keybinds-desktop10.kdl").write_text('unexpected-kdl-node;\n')
    code, result = run("keyprofile.py", "apply", "desktop10")
    assert code == 1 and result["error"] and result["profile"] == "pixel", result
    assert selector.read_text() == before
    code, result = run("keyprofile.py", "apply", "../desktop10")
    assert code == 1 and result["profile"] == "pixel" and selector.read_text() == before, result

print("TEST desktop10-keyprofile PASS")
