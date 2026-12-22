// tb_hazard_unit.cpp — Verilator unit testbench for rtl/core/hazard_unit.sv
#include <cstdint>
#include <cstdio>
#include "verilated.h"
#include "Vhazard_unit.h"

static void reset_inputs(Vhazard_unit* d) {
    d->id_rs1 = 0; d->id_rs2 = 0;
    d->ex_valid = 0; d->ex_rs1 = 0; d->ex_rs2 = 0; d->ex_rd = 0;
    d->ex_mem_read = 0; d->ex_take_branch = 0; d->ex_busy = 0;
    d->mem_valid = 0; d->mem_rd = 0; d->mem_rd_we = 0; d->mem_busy = 0;
    d->wb_valid = 0; d->wb_rd = 0; d->wb_rd_we = 0;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vhazard_unit;
    uint64_t checks = 0;

    // 1. EX/MEM priority over MEM/WB forwarding
    reset_inputs(dut);
    dut->ex_rs1 = 5;
    dut->mem_valid = 1; dut->mem_rd = 5; dut->mem_rd_we = 1;
    dut->wb_valid  = 1; dut->wb_rd  = 5; dut->wb_rd_we  = 1;
    dut->eval();
    if (dut->fwd_a != 1) return 1; checks++;

    // 2. Never forward x0
    reset_inputs(dut);
    dut->ex_rs1 = 0; dut->mem_valid = 1; dut->mem_rd = 0; dut->mem_rd_we = 1;
    dut->eval();
    if (dut->fwd_a != 0) return 1; checks++;

    // 3. Load-use stall inserts EX bubble
    reset_inputs(dut);
    dut->ex_valid = 1; dut->ex_mem_read = 1; dut->ex_rd = 7;
    dut->id_rs1 = 7;
    dut->eval();
    if (!dut->stall_if || !dut->stall_id || !dut->flush_ex) return 1; checks++;

    // 4. Branch taken flushes IF/ID and ID/EX
    reset_inputs(dut);
    dut->ex_take_branch = 1;
    dut->eval();
    if (!dut->flush_id || !dut->flush_ex) return 1; checks++;

    // 5. Multi-cycle busy stalls upstream
    reset_inputs(dut);
    dut->ex_busy = 1;
    dut->eval();
    if (!dut->stall_if || !dut->stall_id || !dut->stall_ex) return 1; checks++;

    delete dut;
    std::printf("tb_hazard_unit: %lu checks passed, 0 failures\n", checks);
    return 0;
}
