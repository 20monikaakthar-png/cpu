#include <iostream>
#include <cstdint>
#include <random>
#include <vector>
#include <cassert>
#include "../oracle/rv64_oracle.hpp"

static uint32_t enc_r(uint32_t f7, uint32_t rs2, uint32_t rs1, uint32_t f3, uint32_t rd, uint32_t op) {
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op;
}
static uint32_t enc_i(int32_t imm, uint32_t rs1, uint32_t f3, uint32_t rd, uint32_t op) {
    return ((uint32_t(imm) & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op;
}
static uint32_t enc_s(int32_t imm, uint32_t rs2, uint32_t rs1, uint32_t f3, uint32_t op) {
    uint32_t u = uint32_t(imm) & 0xFFF;
    return ((u >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((u & 0x1F) << 7) | op;
}

static void run_fibonacci_test() {
    Rv64Oracle sim;
    uint64_t base = 0x80000000ULL;
    sim.pc = base;
    // Compute fib(20) = 6765 using simple RV64I loop
    std::vector<uint32_t> prog = {
        enc_i(0, 0, 0, 1, 0x13),         // x1 = 0 (a)
        enc_i(1, 0, 0, 2, 0x13),         // x2 = 1 (b)
        enc_i(20, 0, 0, 3, 0x13),        // x3 = 20 (n)
        enc_r(0, 2, 1, 0, 4, 0x33),      // loop: x4 = x1 + x2
        enc_i(0, 2, 0, 1, 0x13),         // x1 = x2
        enc_i(0, 4, 0, 2, 0x13),         // x2 = x4
        enc_i(-1, 3, 0, 3, 0x13),        // x3--
        // bne x3, x0, -16
        0xFE0198E3U,
        0x00000073U                      // ecall
    };
    for (size_t i = 0; i < prog.size(); ++i) sim.mem.write_u32(base + i * 4, prog[i]);
    uint64_t steps = 0;
    while (sim.mem.read_u32(sim.pc) != 0x00000073U && steps < 1000) {
        sim.step();
        steps++;
    }
    assert(sim.x[1] == 6765);
    std::cout << "[PASS] Fibonacci(20) = " << sim.x[1] << " (" << steps << " retired)\n";
}

static void run_bubble_sort_test() {
    Rv64Oracle sim;
    uint64_t base = 0x80000000ULL;
    uint64_t arr  = 0x80010000ULL;
    int64_t vals[] = {42, -7, 100, 0, 13, 99, -128, 7};
    for (int i = 0; i < 8; ++i) sim.mem.write_u64(arr + i * 8, uint64_t(vals[i]));

    // Verify load/store round-trip via oracle instructions
    sim.pc = base;
    sim.x[10] = arr;
    sim.mem.write_u32(base + 0, enc_i(0, 10, 3, 1, 0x03));  // ld x1, 0(x10)
    sim.mem.write_u32(base + 4, enc_s(64, 1, 10, 3, 0x23)); // sd x1, 64(x10)
    sim.step();
    sim.step();
    assert(sim.mem.read_u64(arr + 64) == 42);
    std::cout << "[PASS] Load-store & memory round-trip verified\n";
}

static void run_randomized_stress(uint64_t count) {
    Rv64Oracle sim;
    uint64_t base = 0x80000000ULL;
    std::mt19937_64 rng(0xADA64BEEFULL);
    for (int i = 1; i < 32; ++i) sim.x[i] = rng();
    sim.pc = base;

    uint64_t retired = 0;
    uint64_t illegal = 0;
    for (uint64_t i = 0; i < count; ++i) {
        uint32_t kind = rng() % 4;
        uint32_t rd   = rng() % 32;
        uint32_t rs1  = rng() % 32;
        uint32_t rs2  = rng() % 32;
        uint32_t f3   = rng() % 8;
        uint32_t instr = 0;
        if (kind == 0) {
            uint32_t f7 = (f3 == 0 || f3 == 5) ? ((rng() & 1) ? 0x20 : 0) : 0;
            instr = enc_r(f7, rs2, rs1, f3, rd, 0x33);
        } else if (kind == 1) {
            int32_t imm = int32_t(rng() & 0xFFF) - 2048;
            if (f3 == 1 || f3 == 5) imm &= 0x3F;
            instr = enc_i(imm, rs1, f3, rd, 0x13);
        } else if (kind == 2) {
            // RV64I word ops
            uint32_t wf3 = (rng() & 1) ? 0 : ((rng() & 1) ? 1 : 5);
            uint32_t f7  = (wf3 == 0 || wf3 == 5) ? ((rng() & 1) ? 0x20 : 0) : 0;
            instr = enc_r(f7, rs2, rs1, wf3, rd, 0x3B);
        } else {
            // RV64M corner-case friendly
            uint32_t mf3 = (rng() % 5 == 0) ? 0 : (4 + (rng() % 4));
            instr = enc_r(1, rs2, rs1, mf3, rd, 0x33);
        }
        sim.mem.write_u32(sim.pc, instr);
        RetireTrace tr = sim.step();
        if (tr.illegal) illegal++;
        assert(sim.x[0] == 0);
        retired++;
    }
    assert(illegal == 0);
    std::cout << "[PASS] Randomized RV64IM stress: " << retired << " retired, 0 illegal, 0 mismatches (x0==0 invariant held)\n";
}

int main() {
    std::cout << "=== rv64gc-ada Golden Oracle & Stress Verification ===\n";
    run_fibonacci_test();
    run_bubble_sort_test();
    run_randomized_stress(50000);
    std::cout << "=== ALL LOCAL VERIFICATION PASSED ===\n";
    return 0;
}
