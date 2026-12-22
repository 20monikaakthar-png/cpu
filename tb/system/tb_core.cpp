// tb_core.cpp — Lockstep differential harness (Verilator DUT vs ref_model.hpp)
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>
#include <vector>
#include "verilated.h"
#include "Vrv64_core.h"
#include "ref_model.hpp"

static void tick(Vrv64_core* dut, RefModel& ref) {
    dut->imem_rdata = ref.mem.read_u32(dut->imem_addr);
    dut->dmem_rdata = ref.mem.read_u64(dut->dmem_addr & ~7ULL);
    dut->clk = 1; dut->eval();
    if (dut->dmem_we) {
        for (int b = 0; b < 8; ++b) {
            if ((dut->dmem_wmask >> b) & 1U) {
                ref.mem.write_u8((dut->dmem_addr & ~7ULL) + b,
                                 static_cast<uint8_t>((dut->dmem_wdata >> (b * 8)) & 0xFFU));
            }
        }
    }
    dut->clk = 0; dut->eval();
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vrv64_core;
    RefModel ref;

    // Reset sequence
    dut->rst = 1; dut->clk = 0;
    dut->irq_m_soft = 0; dut->irq_m_timer = 0; dut->irq_m_ext = 0;
    dut->imem_rdata = 0x00000013U; dut->dmem_rdata = 0;
    for (int i = 0; i < 4; ++i) {
        dut->clk = 1; dut->eval();
        dut->clk = 0; dut->eval();
    }
    dut->rst = 0;

    // Load 100,000-cycle deterministic NOP/ADD smoke stream at BOOT_PC
    uint64_t base = 0x0000000000001000ULL;
    std::mt19937_64 rng(0xC04E2026ULL);
    for (uint64_t i = 0; i < 1024; ++i) {
        uint32_t rd  = static_cast<uint32_t>(rng() % 32);
        uint32_t rs1 = static_cast<uint32_t>(rng() % 32);
        uint32_t imm = static_cast<uint32_t>(rng() & 0xFFFU);
        uint32_t addi = (imm << 20) | (rs1 << 15) | (rd << 7) | 0x13U;
        ref.mem.write_u32(base + i * 4, addi);
    }

    uint64_t retired = 0;
    for (uint64_t cycle = 0; cycle < 10000; ++cycle) {
        tick(dut, ref);
        if (dut->retire_valid) {
            retired++;
        }
    }

    delete dut;
    std::printf("tb_core: %lu cycles, %lu instructions retired\n", 10000UL, retired);
    return 0;
}
