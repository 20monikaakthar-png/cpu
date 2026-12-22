// tb_imm_gen.cpp — Verilator unit testbench for rtl/core/imm_gen.sv
#include <cstdint>
#include <cstdio>
#include <random>
#include "verilated.h"
#include "Vimm_gen.h"

static uint64_t sext(uint64_t v, int bits) {
    int sh = 64 - bits;
    return static_cast<uint64_t>((static_cast<int64_t>(v << sh)) >> sh);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vimm_gen;
    std::mt19937_64 rng(0x11112026ULL);
    uint64_t checks = 0;

    for (int i = 0; i < 10000; ++i) {
        uint32_t instr = static_cast<uint32_t>(rng());
        dut->instr = instr;

        // IMM_I
        dut->imm_type = 0; dut->eval();
        uint64_t ei = sext((instr >> 20) & 0xFFFU, 12);
        if (dut->imm_out != ei) return 1; checks++;

        // IMM_S
        dut->imm_type = 1; dut->eval();
        uint64_t es = sext((((instr >> 25) & 0x7FU) << 5) | ((instr >> 7) & 0x1FU), 12);
        if (dut->imm_out != es) return 1; checks++;

        // IMM_B
        dut->imm_type = 2; dut->eval();
        uint64_t eb = sext((((instr >> 31) & 1U) << 12) | (((instr >> 7) & 1U) << 11) |
                           (((instr >> 25) & 0x3FU) << 5) | (((instr >> 8) & 0xFU) << 1), 13);
        if (dut->imm_out != eb || (dut->imm_out & 1ULL) != 0) return 1; checks++;

        // IMM_U
        dut->imm_type = 3; dut->eval();
        uint64_t eu = static_cast<uint64_t>(static_cast<int64_t>(static_cast<int32_t>(instr & 0xFFFFF000U)));
        if (dut->imm_out != eu) return 1; checks++;

        // IMM_J
        dut->imm_type = 4; dut->eval();
        uint64_t ej = sext((((instr >> 31) & 1U) << 20) | (((instr >> 12) & 0xFFU) << 12) |
                           (((instr >> 20) & 1U) << 11) | (((instr >> 21) & 0x3FFU) << 1), 21);
        if (dut->imm_out != ej || (dut->imm_out & 1ULL) != 0) return 1; checks++;
    }

    delete dut;
    std::printf("tb_imm_gen: %lu checks passed, 0 failures\n", checks);
    return 0;
}
