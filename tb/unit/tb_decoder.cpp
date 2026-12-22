// tb_decoder.cpp — Verilator unit testbench for rtl/core/decoder.sv
#include <cstdint>
#include <cstdio>
#include "verilated.h"
#include "Vdecoder.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vdecoder;
    uint64_t checks = 0;

    // Spot-check canonical RV64I encodings
    struct Case { uint32_t instr; const char* name; };
    const Case valid[] = {
        {0x00000013U, "ADDI x0,x0,0"},
        {0x0010811BU, "ADDIW x2,x1,1"},
        {0x002081B3U, "ADD x3,x1,x2"},
        {0x402081B3U, "SUB x3,x1,x2"},
        {0x0000006FU, "JAL"},
        {0x00008067U, "JALR"},
        {0x00000063U, "BEQ"},
        {0x00003103U, "LD"},
        {0x00006103U, "LWU"},
        {0x0020B023U, "SD"},
        {0x0000000FU, "FENCE"},
        {0x00000073U, "ECALL"},
        {0x00100073U, "EBREAK"},
        {0x30200073U, "MRET"},
        {0x10200073U, "SRET"}
    };

    for (const auto& c : valid) {
        dut->instr = c.instr;
        dut->eval();
        // illegal bit is LSB of packed ctrl_t
        if (dut->ctrl & 1ULL) {
            std::fprintf(stderr, "[FAIL] %s flagged illegal (0x%08x)\n", c.name, c.instr);
            return 1;
        }
        checks++;
    }

    // Invalid opcode must flag illegal
    dut->instr = 0xFFFFFFFFU;
    dut->eval();
    if ((dut->ctrl & 1ULL) == 0) {
        std::fprintf(stderr, "[FAIL] 0xFFFFFFFF not flagged illegal\n");
        return 1;
    }
    checks++;

    delete dut;
    std::printf("tb_decoder: %lu checks passed, 0 failures\n", checks);
    return 0;
}
