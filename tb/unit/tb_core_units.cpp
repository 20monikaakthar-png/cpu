#include <iostream>
#include <cstdint>
#include <cassert>
#include <climits>
#include "../oracle/rv64_oracle.hpp"

// Leaf unit tests verifying exact RV64I/M boundary conditions
int main() {
    std::cout << "=== rv64gc-ada Leaf Unit Tests ===\n";

    // 1. x0 immutability
    {
        Rv64Oracle sim;
        sim.mem.write_u32(sim.pc, 0x07B00013U); // addi x0, x0, 123
        sim.step();
        assert(sim.x[0] == 0);
        std::cout << "[PASS] x0 immutability\n";
    }

    // 2. Word-suffix sign extension (addiw)
    {
        Rv64Oracle sim;
        sim.x[1] = 0x000000007FFFFFFFULL;
        sim.mem.write_u32(sim.pc, 0x0010811BU); // addiw x2, x1, 1 -> 0xFFFFFFFF80000000
        sim.step();
        assert(sim.x[2] == 0xFFFFFFFF80000000ULL);
        std::cout << "[PASS] RV64I word-suffix sign extension (addiw)\n";
    }

    // 3. M-extension division-by-zero & INT64_MIN / -1 corner cases
    {
        Rv64Oracle sim;
        sim.x[1] = 42;
        sim.x[2] = 0;
        sim.mem.write_u32(sim.pc, 0x0220C1B3U); // div x3, x1, x2
        sim.step();
        assert(sim.x[3] == 0xFFFFFFFFFFFFFFFFULL);

        sim.mem.write_u32(sim.pc, 0x0220E233U); // rem x4, x1, x2
        sim.step();
        assert(sim.x[4] == 42);

        sim.x[1] = uint64_t(INT64_MIN);
        sim.x[2] = 0xFFFFFFFFFFFFFFFFULL;
        sim.mem.write_u32(sim.pc, 0x0220C2B3U); // div x5, x1, x2
        sim.step();
        assert(sim.x[5] == uint64_t(INT64_MIN));

        sim.mem.write_u32(sim.pc, 0x0220E333U); // rem x6, x1, x2
        sim.step();
        assert(sim.x[6] == 0);
        std::cout << "[PASS] RV64M corner cases (div/0, rem/0, INT64_MIN/-1)\n";
    }

    // 4. Signed vs unsigned load extension (LB vs LBU)
    {
        Rv64Oracle sim;
        sim.x[1] = 0x80001000ULL;
        sim.mem.write_u8(sim.x[1], 0xFE);
        sim.mem.write_u32(sim.pc, 0x00008103U); // lb x2, 0(x1)
        sim.step();
        assert(sim.x[2] == 0xFFFFFFFFFFFFFFFEULL);

        sim.mem.write_u32(sim.pc, 0x0000C183U); // lbu x3, 0(x1)
        sim.step();
        assert(sim.x[3] == 0x00000000000000FEULL);
        std::cout << "[PASS] Load sign/zero extension (LB/LBU)\n";
    }

    std::cout << "=== ALL LEAF UNIT TESTS PASSED ===\n";
    return 0;
}
