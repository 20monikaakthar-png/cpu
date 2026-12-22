// tb_alu.cpp — Exhaustive Verilator C++ unit testbench for rtl/core/alu.sv
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <climits>
#include <random>
#include <vector>
#include "verilated.h"
#include "Valu.h"

enum AluOp : uint8_t {
    ALU_ADD    = 0,
    ALU_SUB    = 1,
    ALU_AND    = 2,
    ALU_OR     = 3,
    ALU_XOR    = 4,
    ALU_SLL    = 5,
    ALU_SRL    = 6,
    ALU_SRA    = 7,
    ALU_SLT    = 8,
    ALU_SLTU   = 9,
    ALU_COPY_B = 10
};

static uint64_t sext32(uint32_t v) {
    return static_cast<uint64_t>(static_cast<int64_t>(static_cast<int32_t>(v)));
}

static uint64_t ref_alu(uint64_t a, uint64_t b, uint8_t op, bool is_word) {
    if (is_word) {
        uint32_t a32 = static_cast<uint32_t>(a);
        uint32_t b32 = static_cast<uint32_t>(b);
        uint32_t sh  = b32 & 0x1FU;
        uint32_t r32 = 0;
        switch (op) {
            case ALU_ADD: r32 = a32 + b32; break;
            case ALU_SUB: r32 = a32 - b32; break;
            case ALU_SLL: r32 = a32 << sh; break;
            case ALU_SRL: r32 = a32 >> sh; break;
            case ALU_SRA: r32 = static_cast<uint32_t>(static_cast<int32_t>(a32) >> sh); break;
            default:      r32 = 0; break;
        }
        return sext32(r32);
    }
    uint32_t sh64 = static_cast<uint32_t>(b & 0x3FU);
    switch (op) {
        case ALU_ADD:    return a + b;
        case ALU_SUB:    return a - b;
        case ALU_AND:    return a & b;
        case ALU_OR:     return a | b;
        case ALU_XOR:    return a ^ b;
        case ALU_SLL:    return a << sh64;
        case ALU_SRL:    return a >> sh64;
        case ALU_SRA:    return static_cast<uint64_t>(static_cast<int64_t>(a) >> sh64);
        case ALU_SLT:    return (static_cast<int64_t>(a) < static_cast<int64_t>(b)) ? 1ULL : 0ULL;
        case ALU_SLTU:   return (a < b) ? 1ULL : 0ULL;
        case ALU_COPY_B: return b;
        default:         return 0ULL;
    }
}

static uint64_t tests_run = 0;
static uint64_t failures  = 0;

static void check_case(Valu* dut, uint64_t a, uint64_t b, uint8_t op, bool is_word) {
    dut->op_a    = a;
    dut->op_b    = b;
    dut->alu_op  = op;
    dut->is_word = is_word ? 1 : 0;
    dut->eval();

    uint64_t got = dut->result;
    uint64_t exp = ref_alu(a, b, op, is_word);
    tests_run++;

    if (got != exp) {
        std::fprintf(stderr,
            "[FAIL] op=%u word=%d a=0x%016lx b=0x%016lx got=0x%016lx exp=0x%016lx\n",
            op, int(is_word), a, b, got, exp);
        failures++;
        if (failures >= 10) {
            std::fprintf(stderr, "Too many failures, aborting.\n");
            std::exit(1);
        }
    }
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Valu;

    const std::vector<uint64_t> corners = {
        0ULL,
        1ULL,
        static_cast<uint64_t>(-1LL),
        static_cast<uint64_t>(INT64_MAX),
        static_cast<uint64_t>(INT64_MIN),
        0x000000007FFFFFFFULL,
        0x0000000080000000ULL,
        0x00000000FFFFFFFFULL,
        0xFFFFFFFF80000000ULL,
        0x000000000000001FULL,
        0x0000000000000020ULL,
        0x000000000000003FULL,
        0x0000000000000040ULL,
        0xAAAAAAAAAAAAAAAAULL,
        0x5555555555555555ULL
    };

    // Exhaustive corner matrix for all 64-bit operations
    for (uint8_t op = ALU_ADD; op <= ALU_COPY_B; ++op) {
        for (uint64_t a : corners) {
            for (uint64_t b : corners) {
                check_case(dut, a, b, op, false);
            }
        }
    }

    // Exhaustive corner matrix for all W-suffix 32-bit operations
    const std::vector<uint8_t> word_ops = {ALU_ADD, ALU_SUB, ALU_SLL, ALU_SRL, ALU_SRA};
    for (uint8_t op : word_ops) {
        for (uint64_t a : corners) {
            for (uint64_t b : corners) {
                check_case(dut, a, b, op, true);
            }
        }
    }

    // Randomized stress vectors
    std::mt19937_64 rng(0xA105EED2026ULL);
    for (int i = 0; i < 50000; ++i) {
        uint64_t a = rng();
        uint64_t b = rng();
        check_case(dut, a, b, static_cast<uint8_t>(rng() % 11), false);
        check_case(dut, a, b, word_ops[rng() % word_ops.size()], true);
    }

    delete dut;
    std::printf("tb_alu: %lu tests run, %lu failures\n", tests_run, failures);
    return (failures == 0) ? 0 : 1;
}
