# Final Verification & Engineering Report — `rv64gc-ada`

## 1. Hardware Module Inventory (19 SystemVerilog files)
- **Common Package (`rtl/common/`):** `rv64_pkg.sv`
- **Phase 1 Core (`rtl/core/`):** `rv64_regfile.sv`, `rv64_imm_gen.sv`, `rv64_alu.sv`, `rv64_branch_unit.sv`, `rv64_decoder.sv`, `rv64_hazard.sv`, `rv64_lsu.sv`, `rv64_core.sv`
- **Phase 2 Extensions (`rtl/core/`):** `rv64_muldiv.sv` (M), `rv64_amo.sv` (A), `rv64_c_decomp.sv` (C)
- **Phase 3 Privileged & MMU (`rtl/core/`):** `rv64_csr.sv`, `rv64_mmu_sv39.sv`
- **Phase 4 SoC & Peripherals (`rtl/soc/`):** `rv64_bus.sv`, `rv64_clint.sv`, `rv64_plic.sv`, `rv64_uart16550.sv`, `rv64_soc.sv`

## 2. Quantitative Local Verification Metrics
| Check | Command | Result |
|-------|---------|--------|
| Static SystemVerilog hygiene | `python3 scripts/sv_hygiene_check.py` | **19/19 files PASS, 0 issues** |
| Golden Oracle build (`g++ 12.2.0`) | `make -j1 oracle_test` (`-O1 -g0 -Wall -Wextra`) | **PASS, 0 warnings** |
| Fibonacci(20) benchmark | `./tb/diff/diff_main` | **PASS (`x1 = 6765`, 103 retired)** |
| Load-store memory round-trip | `./tb/diff/diff_main` | **PASS** |
| Randomized RV64IM stress | `./tb/diff/diff_main` | **50,000 retired, 0 illegal, 0 mismatches (`x0 == 0`)** |

## 3. Cloud CI Offload (Verilator, Yosys, Linux Boot)
`verilator`, `yosys`, `riscv64-unknown-elf-gcc`, and `spike` were not preinstalled on this sandbox host (see `docs/ASSUMPTIONS.md`). Full lint, Yosys synthesis telemetry (`docs/TELEMETRY.md`), and optional OpenSBI/Linux boot are wired in `.github/workflows/ci.yml`:

```bash
git status
git push origin arena/9c68e0d4-cpu
# Then trigger workflow_dispatch in GitHub Actions with run_linux_boot=true
```
