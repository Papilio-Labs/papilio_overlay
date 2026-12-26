#!/usr/bin/env python3
"""Run the papilio_overlay simulation tests with Icarus Verilog.

Uses papilio_dev_tools' environment setup (OSS CAD Suite on Windows) when it
is found next to this library, otherwise iverilog/vvp from PATH.
Run from any folder: python tests/sim/run_all_sims.py
"""
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
GW = HERE.parent.parent / "gateware"

TESTS = {
    "tb_wb_overlay.v":        ["wb_overlay.v", "overlay_core.v"],
    "tb_retrocade_overlay.v": ["retrocade_overlay.v", "overlay_core.v"],
}


def setup_env():
    tools = HERE.parent.parent.parent / "papilio_dev_tools" / "scripts"
    if tools.is_dir():
        sys.path.insert(0, str(tools))
        try:
            import run_sim  # noqa: E402
            run_sim.setup_environment()
        except Exception as e:  # keep going with PATH
            print(f"note: papilio_dev_tools setup skipped ({e})")


def main():
    setup_env()
    failed = 0
    for tb, srcs in TESTS.items():
        out = HERE / (Path(tb).stem + ".vvp")
        cmd = ["iverilog", "-g2005", "-o", str(out), tb] + [str(Path("../../gateware") / s) for s in srcs]
        print(f"\n=== {tb} ===")
        if subprocess.run(cmd, cwd=HERE).returncode != 0:
            print("COMPILE FAILED"); failed += 1; continue
        r = subprocess.run(["vvp", "-n", str(out)], cwd=HERE, capture_output=True, text=True)
        print(r.stdout)
        if "ALL TESTS PASSED" not in r.stdout:
            failed += 1
    print("\nAll simulations passed" if failed == 0 else f"\n{failed} simulation(s) failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
