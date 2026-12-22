#!/usr/bin/env bash
set -euo pipefail
echo "=== Yosys synthesis & latch/cell telemetry (single-threaded) ==="
for mod in rv64_regfile rv64_imm_gen rv64_alu rv64_branch_unit rv64_decoder rv64_hazard rv64_lsu rv64_muldiv rv64_amo rv64_c_decomp rv64_csr rv64_mmu_sv39 rv64_core; do
  echo "--- Synthesizing ${mod} ---"
  yosys -q -p "read_verilog -sv rtl/common/rv64_pkg.sv rtl/core/*.sv; hierarchy -check -top ${mod}; proc; opt; fsm; opt; memory; opt; techmap; opt; stat"
done
echo "[PASS] Yosys synthesis telemetry completed."
