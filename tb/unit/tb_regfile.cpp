// tb_regfile.cpp — Verilator unit testbench for rtl/core/regfile.sv
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>
#include "verilated.h"
#include "Vregfile.h"

static void tick(Vregfile* dut) {
    dut->clk = 1; dut->eval();
    dut->clk = 0; dut->eval();
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vregfile;
    uint64_t ref[32] = {};
    uint64_t checks = 0;

    // Reset
    dut->rst = 1; dut->rd_we = 0; dut->rd_addr = 0; dut->rd_data = 0;
    dut->rs1_addr = 0; dut->rs2_addr = 0;
    tick(dut);
    dut->rst = 0;

    // Verify all zero after reset
    for (int i = 0; i < 32; ++i) {
        dut->rs1_addr = i; dut->rs2_addr = i; dut->eval();
        if (dut->rs1_data != 0 || dut->rs2_data != 0) {
            std::fprintf(stderr, "[FAIL] reset reg %d not zero\n", i);
            return 1;
        }
        checks++;
    }

    // Attempt write to x0
    dut->rd_we = 1; dut->rd_addr = 0; dut->rd_data = 0xDEADBEEFCAFEBABEULL;
    dut->rs1_addr = 0; dut->rs2_addr = 0; dut->eval();
    if (dut->rs1_data != 0 || dut->rs2_data != 0) {
        std::fprintf(stderr, "[FAIL] x0 bypass leaked non-zero\n");
        return 1;
    }
    tick(dut);
    dut->rd_we = 0; dut->eval();
    if (dut->rs1_data != 0) {
        std::fprintf(stderr, "[FAIL] x0 modified on clock edge\n");
        return 1;
    }
    checks++;

    // Same-cycle WB->ID bypass + randomized R/W
    std::mt19937_64 rng(0xBEEF2026ULL);
    for (int iter = 0; iter < 5000; ++iter) {
        uint8_t wr = static_cast<uint8_t>(rng() % 32);
        uint8_t r1 = static_cast<uint8_t>(rng() % 32);
        uint8_t r2 = static_cast<uint8_t>(rng() % 32);
        uint64_t val = rng();
        bool we = (rng() & 1) != 0;

        dut->rd_we = we; dut->rd_addr = wr; dut->rd_data = val;
        dut->rs1_addr = r1; dut->rs2_addr = r2;
        dut->eval();

        uint64_t exp1 = (r1 == 0) ? 0 : ((we && wr == r1) ? val : ref[r1]);
        uint64_t exp2 = (r2 == 0) ? 0 : ((we && wr == r2) ? val : ref[r2]);
        if (dut->rs1_data != exp1 || dut->rs2_data != exp2) {
            std::fprintf(stderr, "[FAIL] iter %d r1=%u r2=%u wr=%u\n", iter, r1, r2, wr);
            return 1;
        }
        tick(dut);
        if (we && wr != 0) ref[wr] = val;
        checks++;
    }

    delete dut;
    std::printf("tb_regfile: %lu checks passed, 0 failures\n", checks);
    return 0;
}
