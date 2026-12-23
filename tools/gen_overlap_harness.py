#!/usr/bin/env python3
"""Genera las copias de los constructores (TrackBuilder, Scenery, BoatBuilder) que usa
tests/luau/run-overlap-tests.luau.

Cada copia es el script real de src/ con una línea al principio que sustituye las globales de Roblox
(Instance, Vector3, CFrame, game, workspace, require...) por el simulador de tests/luau/roblox-mock.luau.
El código de src/ no se modifica: solo cambia de dónde salen esas globales.

Uso: python3 tools/gen_overlap_harness.py   (escribe en build/overlap-harness/)
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "overlap-harness"
BUILDERS = {
    "TrackBuilder": ROOT / "src" / "ReplicatedStorage" / "Shared" / "TrackBuilder" / "init.luau",
    "Scenery": ROOT / "src" / "ReplicatedStorage" / "Shared" / "Scenery" / "init.luau",
    "BoatBuilder": ROOT / "src" / "ServerScriptService" / "BoatBuilder" / "init.luau",
}

GLOBALS = [
    "game", "workspace", "Instance", "Vector3", "CFrame", "Color3", "Enum", "Random",
    "PhysicalProperties", "UDim2", "UDim", "Vector2", "require",
]


def prefix() -> str:
    names = ", ".join(GLOBALS)
    values = ", ".join(f"__M.{n}" for n in GLOBALS)
    # Una sola línea: los números de línea de los errores solo se desplazan en uno.
    return f'local __M = require("../../tests/luau/roblox-mock"); local {names} = {values}\n'


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, source_path in BUILDERS.items():
        source = source_path.read_text(encoding="utf-8")
        (OUT / f"{name}.luau").write_text(prefix() + source, encoding="utf-8")
    print(f"Generated {len(BUILDERS)} harness script(s) in {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
