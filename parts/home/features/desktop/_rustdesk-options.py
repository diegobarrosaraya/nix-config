"""Set keys under [options] in RustDesk2.toml, keeping every other line.

RustDesk rewrites this file itself, so home-manager cannot own it.
Usage: _rustdesk-options.py FILE key=value...   (no args: self-test)
"""
import os
import sys


def merge(text, opts):
    lines = text.splitlines()
    if "[options]" not in lines:
        lines += ["", "[options]"]
    start = lines.index("[options]") + 1
    end = next((i for i in range(start, len(lines)) if lines[i].startswith("[")), len(lines))
    todo = dict(opts)
    for i in range(start, end):
        key = lines[i].split("=", 1)[0].strip()
        if key in todo:
            lines[i] = f"{key} = '{todo.pop(key)}'"
    lines[end:end] = [f"{k} = '{v}'" for k, v in todo.items()]
    return "\n".join(lines).lstrip("\n") + "\n"


if len(sys.argv) == 1:
    assert merge("", {"a": "1"}) == "[options]\na = '1'\n"
    src = "rendezvous_server = 'x'\n\n[options]\na = '0'\nkeep = 'y'\n\n[ui]\nz = '1'\n"
    out = merge(src, {"a": "1", "b": "2"})
    assert out == "rendezvous_server = 'x'\n\n[options]\na = '1'\nkeep = 'y'\n\nb = '2'\n[ui]\nz = '1'\n", out
    assert merge(out, {"a": "1", "b": "2"}) == out  # idempotent
    print("ok")
    sys.exit()

path = sys.argv[1]
opts = dict(a.split("=", 1) for a in sys.argv[2:])
old = open(path).read() if os.path.exists(path) else ""
new = merge(old, opts)
if new != old:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write(new)
