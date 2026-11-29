#!/usr/bin/env python3
"""Compare duplicate pointer work in two Input revisions in Lua mocks."""
import argparse
import os
from pathlib import Path
import statistics
import subprocess

from lupa.lua54 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
BASELINE = "b8011bd0d9b9ea02c1b9a299a30682378fc5b21f"

script = '''
local app, ui, uis, controller = setup()
local snapCalls, scaleCalls = 0, 0
local snap, scale = Geometry.snap, Geometry.scale
function Geometry.snap(...) snapCalls = snapCalls + 1; return snap(...) end
function Geometry.scale(...) scaleCalls = scaleCalls + 1; return scale(...) end
local align = {}
for i = 1, 64 do align[i] = {x = (i * 29) % 955, y = (i * 17) % 429, w = 30 + i % 80, h = 36 + i % 70} end
function app.discovery:alignmentRects() return align end
local gestures, samples = 32, 80
local function reset()
    app.rects.a = {x = 0, y = 0, w = 100, h = 100}
end
local start = os.clock()
for _ = 1, gestures do
    reset()
    local first = pointer('touch', 10, 10)
    ui.canvas.InputBegan:Fire(first)
    for sample = 1, samples do
        first.Position = {X = 25 + sample, Y = 30 + sample / 4}
        uis.InputChanged:Fire(first)
        uis.InputChanged:Fire(first)
    end
    uis.InputEnded:Fire(first)
end
local dragMs = (os.clock() - start) * 1000 / (gestures * samples * 2)
start = os.clock()
for _ = 1, gestures do
    reset()
    local first, second = pointer('touch', 10, 50), pointer('touch', 90, 50)
    ui.canvas.InputBegan:Fire(first)
    ui.canvas.InputBegan:Fire(second)
    for sample = 1, samples do
        local spread = (sample % 19) - 8
        first.Position, second.Position = {X = 10 + spread, Y = 50}, {X = 90 - spread, Y = 50}
        uis.InputChanged:Fire(first)
        uis.InputChanged:Fire(second)
    end
    uis.InputEnded:Fire(first)
    uis.InputEnded:Fire(second)
end
controller:destroy()
return dragMs, (os.clock() - start) * 1000 / (gestures * samples * 2), snapCalls, scaleCalls
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", default=BASELINE, help="Git revision to compare with the working source")
    args = parser.parse_args()
    os.chdir(ROOT)
    revision = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", args.baseline + "^{commit}"], text=True
    ).strip()
    original = subprocess.check_output(["git", "show", revision + ":src/Input.lua"], text=True)
    current = Path("src/Input.lua").read_text(encoding="utf-8")
    tests = Path("tests/input.lua").read_text(encoding="utf-8")
    fixture, separator, _ = tests.partition("local app, ui, uis, controller = setup()")
    if not separator:
        raise RuntimeError("The input fixture changed. Update the benchmark entry before using its results.")
    for label, source in [(revision[:7], original), ("working source", current)]:
        repeats = []
        for _ in range(3):
            lua = LuaRuntime(unpack_returned_tuples=True)
            lua.execute("package.path='./src/?.lua;./tests/?.lua;' .. package.path")
            lua.execute("package.preload.Input = assert(load(..., '@benchmark-input'))", source)
            repeats.append(lua.execute(fixture + script))
        drag, pinch, aligns, scales = (statistics.median(column) for column in zip(*repeats))
        print(f"{label}: drag {drag:.3f} ms/event, pinch {pinch:.4f} ms/event; "
              f"{aligns:g} alignment passes, {scales:g} scale passes")
    print("Medians of three Lua 5.4 mock runs, 5,120 events per gesture type. Native Roblox frame time is unmeasured.")


if __name__ == "__main__":
    main()
