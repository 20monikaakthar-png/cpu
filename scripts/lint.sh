#!/usr/bin/env bash
set -euo pipefail
echo "=== Verilator strict lint (single-threaded) ==="
verilator --lint-only -Wall --timing -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
  rtl/common/rv64_pkg.sv \
  rtl/core/*.sv \
  rtl/soc/*.sv \
  --top-module rv64_soc
echo "[PASS] Verilator lint clean."
