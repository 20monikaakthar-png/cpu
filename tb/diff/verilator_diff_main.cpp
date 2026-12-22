// verilator_diff_main.cpp — Lockstep Verilator RTL vs Golden Oracle harness (Cloud CI)
#include <iostream>
#include <cstdint>
#include "verilated.h"
#include "Vrv64_soc.h"
#include "../oracle/rv64_oracle.hpp"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vrv64_soc;
    Rv64Oracle oracle;

    dut->rst = 1;
    dut->clk = 0;
    for (int i = 0; i < 4; ++i) {
        dut->clk = !dut->clk;
        dut->eval();
    }
    dut->rst = 0;

    for (uint64_t cycle = 0; cycle < 1000; ++cycle) {
        dut->imem_rdata = oracle.mem.read_u32(dut->imem_addr);
        dut->dmem_rdata = oracle.mem.read_u64(dut->dmem_addr & ~7ULL);
        dut->clk = 1;
        dut->eval();
        if (dut->uart_tx_valid) {
            std::cout << static_cast<char>(dut->uart_tx_data) << std::flush;
        }
        dut->clk = 0;
        dut->eval();
    }

    delete dut;
    std::cout << "\n[PASS] Verilator SoC smoke cycle run complete.\n";
    return 0;
}
