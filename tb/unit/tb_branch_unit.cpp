// tb_branch_unit.cpp — Verilator unit testbench for rtl/core/branch_unit.sv
#include <cstdint>
#include <cstdio>
#include <climits>
#include <vector>
#include "verilated.h"
#include "Vbranch_unit.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vbranch_unit;
    const uint8_t ops[] = {0, 1, 4, 5, 6, 7};
    const std::vector<uint64_t> vals = {
        0ULL, 1ULL, static_cast<uint64_t>(-1LL),
        static_cast<uint64_t>(INT64_MAX), static_cast<uint64_t>(INT64_MIN)
    };
    uint64_t checks = 0;

    for (uint8_t op : ops) {
        for (uint64_t a : vals) {
            for (uint64_t b : vals) {
                dut->rs1_data = a; dut->rs2_data = b;
                dut->pc = 0x80000100ULL; dut->imm = 0x40ULL;
                dut->branch_op = op; dut->is_branch = 1; dut->is_jal = 0; dut->is_jalr = 0;
                dut->eval();
                bool exp = false;
                switch (op) {
                    case 0: exp = (a == b); break;
                    case 1: exp = (a != b); break;
                    case 4: exp = (static_cast<int64_t>(a) < static_cast<int64_t>(b)); break;
                    case 5: exp = (static_cast<int64_t>(a) >= static_cast<int64_t>(b)); break;
                    case 6: exp = (a < b); break;
                    case 7: exp = (a >= b); break;
                }
                if (dut->take_branch != exp) {
                    std::fprintf(stderr, "[FAIL] op=%u a=%lx b=%lx\n", op, a, b);
                    return 1;
                }
                if (exp && dut->target_pc != 0x80000140ULL) return 1;
                checks++;
            }
        }
    }

    // JALR clears LSB
    dut->is_branch = 0; dut->is_jal = 0; dut->is_jalr = 1;
    dut->rs1_data = 0x80000201ULL; dut->imm = 0x4ULL;
    dut->eval();
    if (!dut->take_branch || dut->target_pc != 0x80000204ULL) return 1;
    checks++;

    delete dut;
    std::printf("tb_branch_unit: %lu checks passed, 0 failures\n", checks);
    return 0;
}
