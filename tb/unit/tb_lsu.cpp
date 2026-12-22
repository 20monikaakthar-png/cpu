// tb_lsu.cpp — Verilator unit testbench for rtl/core/lsu.sv
#include <cstdint>
#include <cstdio>
#include "verilated.h"
#include "Vlsu.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vlsu;
    uint64_t checks = 0;

    // LB vs LBU sign/zero extension
    dut->addr = 0x80001001ULL;
    dut->rdata_raw = 0x000000000000FE00ULL;
    dut->mem_size = 0; dut->mem_read = 1; dut->mem_write = 0;
    dut->mem_unsigned = 0; dut->eval();
    if (dut->rdata_ext != 0xFFFFFFFFFFFFFFFEULL || dut->misaligned_load) return 1; checks++;

    dut->mem_unsigned = 1; dut->eval();
    if (dut->rdata_ext != 0x00000000000000FEULL) return 1; checks++;

    // SB byte mask
    dut->mem_read = 0; dut->mem_write = 1; dut->store_data = 0xABULL;
    dut->addr = 0x80001003ULL; dut->mem_size = 0; dut->eval();
    if (dut->wmask != 0x08 || dut->misaligned_store) return 1; checks++;

    // Misaligned halfword, word, doubleword
    dut->mem_size = 1; dut->addr = 0x80001001ULL; dut->eval();
    if (!dut->misaligned_store) return 1; checks++;
    dut->mem_size = 2; dut->addr = 0x80001002ULL; dut->eval();
    if (!dut->misaligned_store) return 1; checks++;
    dut->mem_size = 3; dut->addr = 0x80001004ULL; dut->eval();
    if (!dut->misaligned_store) return 1; checks++;

    // Aligned LD
    dut->mem_read = 1; dut->mem_write = 0;
    dut->mem_size = 3; dut->addr = 0x80001000ULL;
    dut->rdata_raw = 0x0123456789ABCDEFULL; dut->eval();
    if (dut->rdata_ext != 0x0123456789ABCDEFULL || dut->misaligned_load) return 1; checks++;

    delete dut;
    std::printf("tb_lsu: %lu checks passed, 0 failures\n", checks);
    return 0;
}
