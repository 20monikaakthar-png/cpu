# Frozen Microarchitectural Specification — `rv64gc-ada`

## Global Clocking & Reset Contract
- Clock: `clk` (rising-edge triggered)
- Reset: `rst` (active-high synchronous)
- Boot PC after reset: `64'h0000_0000_0000_1000`

## Pipeline Stages (5-Stage In-Order)
1. **IF (Instruction Fetch)**: Drives `imem_addr`, receives `imem_rdata`, handles 16/32-bit C-extension alignment.
2. **ID (Instruction Decode)**: Decodes opcode/funct3/funct7 via `rv64_decoder`, reads `rv64_regfile`, generates 64-bit immediate via `rv64_imm_gen`.
3. **EX (Execute)**: Data forwarding muxes (`MEM > WB > ID`), `rv64_alu`, `rv64_branch_unit`, `rv64_muldiv`, branch/jump flush generation.
4. **MEM (Memory Access)**: `rv64_lsu` alignment/masking/sign-extension, `rv64_amo` LR/SC & RMW, `rv64_mmu_sv39` translation, precise trap check.
5. **WB (Writeback)**: Commits destination register writeback, updates `rv64_csr`, retires instruction for differential trace.

## Core Module Port Summary
- `rv64_regfile`: `clk`, `rst`, `rs1_addr[4:0]`, `rs2_addr[4:0]`, `rs1_data[63:0]`, `rs2_data[63:0]`, `rd_we`, `rd_addr[4:0]`, `rd_data[63:0]`.
- `rv64_imm_gen`: `instr[31:0]`, `imm_type[2:0]`, `imm_out[63:0]`.
- `rv64_alu`: `op_a[63:0]`, `op_b[63:0]`, `alu_op[3:0]`, `is_word`, `result[63:0]`.
- `rv64_branch_unit`: `rs1_data[63:0]`, `rs2_data[63:0]`, `pc[63:0]`, `imm[63:0]`, `branch_op[2:0]`, `is_branch`, `is_jal`, `is_jalr`, `take_branch`, `target_pc[63:0]`.
- `rv64_decoder`: `instr[31:0]` -> packed `ctrl_t` control bundle + `illegal_instr`.
- `rv64_hazard`: ID/EX/MEM/WB register indices and valid/load/busy flags -> `fwd_a[1:0]`, `fwd_b[1:0]`, `stall_if`, `stall_id`, `flush_id`, `flush_ex`.
- `rv64_lsu`: `addr[63:0]`, `store_data[63:0]`, `mem_size[1:0]`, `mem_unsigned`, `mem_read`, `mem_write`, `rdata_raw[63:0]` -> `wdata_aligned[63:0]`, `wmask[7:0]`, `rdata_ext[63:0]`, `misaligned_load`, `misaligned_store`.
