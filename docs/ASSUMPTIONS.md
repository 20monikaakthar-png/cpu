# Engineering Assumptions Log — `rv64gc-ada`

All autonomous engineering decisions, toolchain probe results, and architectural defaults are recorded here.

## Host Environment & Toolchain Probe (2026-12-22)

| Item | Detected Value | Status / Note |
|------|----------------|---------------|
| OS | Debian GNU/Linux 12 (bookworm) | Verified |
| CPU | 2 vCPU | Local builds strictly `-j1` |
| RAM | ~3.8 GiB reported (target budget <600 MiB) | Conservative `-O1 -g0` flags |
| Disk free | 20G available | Clean intermediates if needed |
| `g++` | GCC 12.2.0-14+deb12u1 | Available |
| `make` | GNU Make 4.3 | Available |
| `python3` | Python 3.11.2 | Available |
| `git` / `gh` | Installed | Local staging on branch `arena/9c68e0d4-cpu` |
| `verilator` | NOT FOUND | Deferred to cloud CI (`scripts/lint.sh`, `.github/workflows/ci.yml`) |
| `yosys` | NOT FOUND | Deferred to cloud CI (`scripts/synth_telemetry.sh`, `.github/workflows/ci.yml`) |
| `riscv64-unknown-elf-gcc` | NOT FOUND | Deferred to cloud CI |
| `riscv64-linux-gnu-gcc` | NOT FOUND | Deferred to cloud CI |
| `spike` | NOT FOUND | Self-contained C++ golden oracle in `tb/oracle/rv64_oracle.hpp` |

## Architectural & Implementation Decisions

| Date | Module / Area | Decision | Rationale | Consequence |
|------|---------------|----------|-----------|-------------|
| 2026-12-22 | Global | Active-high synchronous reset (`rst`) on positive clock edge (`posedge clk`) | Consistent with Rocket/CVA6 hygiene rules; deterministic FPGA/ASIC synthesis | All pipeline registers, CSRs, reservation sets, and FSMs reset on `if (rst)` |
| 2026-12-22 | `rv64_regfile` | Read-during-write bypass in regfile plus explicit forwarding in `rv64_hazard` | Eliminates WB-to-ID race in same cycle and guarantees `x0 == 0` redundantly | Zero bubbles needed for WB->ID dependency |
| 2026-12-22 | `rv64_branch_unit` | Branch and JAL/JALR resolution in Execute (EX) stage | Low area, deterministic 2-cycle flush penalty (IF/ID and ID/EX cleared) | No speculative memory or register writes from wrong path |
| 2026-12-22 | `rv64_hazard` | Forwarding priority: MEM stage > WB stage; never forward `x0` | MEM stage holds younger instruction result than WB stage | Matches sequential ISA semantics |
| 2026-12-22 | `rv64_muldiv` | Iterative 64-cycle / shift-add-sub unit with exact RISC-V corner cases | Minimal area; matches Hazard3/PicoRV32 philosophy | `div/0 -> -1`, `rem/0 -> dividend`, `INT64_MIN/-1 -> INT64_MIN/0` |
| 2026-12-22 | `rv64_amo` | Single-core physical-address reservation register for LR/SC | Sufficient for single-hart RV64A Linux boot | Cleared on conflicting store, matching SC, or trap return |
| 2026-12-22 | `rv64_mmu_sv39` | Direct-mapped compact ITLB (8 entries) and DTLB (8 entries) | Low area, fast `sfence.vma` flush, exact 4 KiB / 2 MiB / 1 GiB page walks | Predictable synthesis footprint |
| 2026-12-22 | `rv64_bus` | Unmapped addresses assert `bus_err` immediately | Prevents indefinite bus hang; raises precise access fault | Deterministic exception handling |
| 2026-12-22 | `tb/oracle` | Self-contained C++20 golden RV64I/IMAC reference model | Spike is unavailable locally; needed for lockstep differential verification | Compiles and runs natively with `g++ -j1 -O1 -g0` |
