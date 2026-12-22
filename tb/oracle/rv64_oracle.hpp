#pragma once
#include <cstdint>
#include <vector>
#include "sparse_mem.hpp"

struct RetireTrace {
    uint64_t pc        = 0;
    uint32_t instr     = 0;
    uint8_t  rd        = 0;
    uint64_t rd_val    = 0;
    bool     rd_we     = false;
    uint64_t mem_addr  = 0;
    uint64_t mem_wdata = 0;
    uint8_t  mem_wmask = 0;
    bool     illegal   = false;
};

// Self-contained golden RV64I/M ISA reference simulator
class Rv64Oracle {
public:
    uint64_t pc = 0x0000000080000000ULL;
    uint64_t x[32] = {};
    SparseMem mem;

    static int64_t sext(uint64_t val, int bits) {
        uint64_t shift = 64 - bits;
        return static_cast<int64_t>(val << shift) >> shift;
    }

    static uint64_t sext32(uint32_t val) {
        return static_cast<uint64_t>(static_cast<int64_t>(static_cast<int32_t>(val)));
    }

    RetireTrace step() {
        RetireTrace tr;
        tr.pc = pc;
        uint32_t instr = mem.read_u32(pc);
        tr.instr = instr;

        uint32_t op     = instr & 0x7F;
        uint8_t  rd     = (instr >> 7) & 0x1F;
        uint32_t f3     = (instr >> 12) & 0x7;
        uint8_t  rs1    = (instr >> 15) & 0x1F;
        uint8_t  rs2    = (instr >> 20) & 0x1F;
        uint32_t f7     = (instr >> 25) & 0x7F;
        uint32_t f6     = (instr >> 26) & 0x3F;
        uint64_t next_pc = pc + 4;

        auto imm_i = [&]() -> int64_t { return sext(instr >> 20, 12); };
        auto imm_s = [&]() -> int64_t {
            uint64_t v = ((instr >> 25) << 5) | ((instr >> 7) & 0x1F);
            return sext(v, 12);
        };
        auto imm_b = [&]() -> int64_t {
            uint64_t v = (((instr >> 31) & 1) << 12) |
                         (((instr >> 7) & 1) << 11) |
                         (((instr >> 25) & 0x3F) << 5) |
                         (((instr >> 8) & 0xF) << 1);
            return sext(v, 13);
        };
        auto imm_u = [&]() -> int64_t {
            return static_cast<int64_t>(static_cast<int32_t>(instr & 0xFFFFF000U));
        };
        auto imm_j = [&]() -> int64_t {
            uint64_t v = (((instr >> 31) & 1) << 20) |
                         (((instr >> 12) & 0xFF) << 12) |
                         (((instr >> 20) & 1) << 11) |
                         (((instr >> 21) & 0x3FF) << 1);
            return sext(v, 21);
        };

        auto set_rd = [&](uint64_t val) {
            tr.rd = rd;
            tr.rd_we = true;
            if (rd != 0) {
                x[rd] = val;
                tr.rd_val = val;
            } else {
                tr.rd_val = 0;
            }
        };

        switch (op) {
            case 0x37: set_rd(uint64_t(imm_u())); break; // LUI
            case 0x17: set_rd(pc + uint64_t(imm_u())); break; // AUIPC
            case 0x6F: // JAL
                set_rd(pc + 4);
                next_pc = pc + uint64_t(imm_j());
                break;
            case 0x67: // JALR
                set_rd(pc + 4);
                next_pc = (x[rs1] + uint64_t(imm_i())) & ~1ULL;
                break;
            case 0x63: { // BRANCH
                bool take = false;
                switch (f3) {
                    case 0: take = (x[rs1] == x[rs2]); break;
                    case 1: take = (x[rs1] != x[rs2]); break;
                    case 4: take = (int64_t(x[rs1]) < int64_t(x[rs2])); break;
                    case 5: take = (int64_t(x[rs1]) >= int64_t(x[rs2])); break;
                    case 6: take = (x[rs1] < x[rs2]); break;
                    case 7: take = (x[rs1] >= x[rs2]); break;
                    default: tr.illegal = true; break;
                }
                if (take) next_pc = pc + uint64_t(imm_b());
                break;
            }
            case 0x03: { // LOAD
                uint64_t addr = x[rs1] + uint64_t(imm_i());
                tr.mem_addr = addr;
                switch (f3) {
                    case 0: set_rd(uint64_t(sext(mem.read_u8(addr), 8))); break;
                    case 1: set_rd(uint64_t(sext(mem.read_u16(addr), 16))); break;
                    case 2: set_rd(sext32(mem.read_u32(addr))); break;
                    case 3: set_rd(mem.read_u64(addr)); break;
                    case 4: set_rd(mem.read_u8(addr)); break;
                    case 5: set_rd(mem.read_u16(addr)); break;
                    case 6: set_rd(mem.read_u32(addr)); break;
                    default: tr.illegal = true; break;
                }
                break;
            }
            case 0x23: { // STORE
                uint64_t addr = x[rs1] + uint64_t(imm_s());
                tr.mem_addr = addr;
                tr.mem_wdata = x[rs2];
                switch (f3) {
                    case 0: mem.write_u8(addr, uint8_t(x[rs2])); tr.mem_wmask = 0x1; break;
                    case 1: mem.write_u16(addr, uint16_t(x[rs2])); tr.mem_wmask = 0x3; break;
                    case 2: mem.write_u32(addr, uint32_t(x[rs2])); tr.mem_wmask = 0xF; break;
                    case 3: mem.write_u64(addr, x[rs2]); tr.mem_wmask = 0xFF; break;
                    default: tr.illegal = true; break;
                }
                break;
            }
            case 0x13: { // OP-IMM
                uint64_t imm = uint64_t(imm_i());
                uint32_t sh = (instr >> 20) & 0x3F;
                switch (f3) {
                    case 0: set_rd(x[rs1] + imm); break;
                    case 2: set_rd((int64_t(x[rs1]) < int64_t(imm)) ? 1 : 0); break;
                    case 3: set_rd((x[rs1] < imm) ? 1 : 0); break;
                    case 4: set_rd(x[rs1] ^ imm); break;
                    case 6: set_rd(x[rs1] | imm); break;
                    case 7: set_rd(x[rs1] & imm); break;
                    case 1: if (f6 == 0) set_rd(x[rs1] << sh); else tr.illegal = true; break;
                    case 5:
                        if (f6 == 0)         set_rd(x[rs1] >> sh);
                        else if (f6 == 0x10) set_rd(uint64_t(int64_t(x[rs1]) >> sh));
                        else tr.illegal = true;
                        break;
                    default: tr.illegal = true; break;
                }
                break;
            }
            case 0x1B: { // OP-IMM-32
                uint32_t a = uint32_t(x[rs1]);
                uint32_t imm = uint32_t(imm_i());
                uint32_t sh = (instr >> 20) & 0x1F;
                switch (f3) {
                    case 0: set_rd(sext32(a + imm)); break;
                    case 1: if (f7 == 0) set_rd(sext32(a << sh)); else tr.illegal = true; break;
                    case 5:
                        if (f7 == 0)         set_rd(sext32(a >> sh));
                        else if (f7 == 0x20) set_rd(sext32(uint32_t(int32_t(a) >> sh)));
                        else tr.illegal = true;
                        break;
                    default: tr.illegal = true; break;
                }
                break;
            }
            case 0x33: { // OP
                uint64_t a = x[rs1], b = x[rs2];
                if (f7 == 1) { // RV64M
                    switch (f3) {
                        case 0: set_rd(a * b); break;
                        case 4: set_rd(b == 0 ? ~0ULL : (int64_t(a) == INT64_MIN && int64_t(b) == -1 ? uint64_t(INT64_MIN) : uint64_t(int64_t(a) / int64_t(b)))); break;
                        case 5: set_rd(b == 0 ? ~0ULL : a / b); break;
                        case 6: set_rd(b == 0 ? a : (int64_t(a) == INT64_MIN && int64_t(b) == -1 ? 0ULL : uint64_t(int64_t(a) % int64_t(b)))); break;
                        case 7: set_rd(b == 0 ? a : a % b); break;
                        default: tr.illegal = true; break;
                    }
                } else {
                    switch (f3) {
                        case 0: set_rd(f7 == 0x20 ? (a - b) : (a + b)); break;
                        case 1: set_rd(a << (b & 63)); break;
                        case 2: set_rd(int64_t(a) < int64_t(b) ? 1 : 0); break;
                        case 3: set_rd(a < b ? 1 : 0); break;
                        case 4: set_rd(a ^ b); break;
                        case 5: set_rd(f7 == 0x20 ? uint64_t(int64_t(a) >> (b & 63)) : (a >> (b & 63))); break;
                        case 6: set_rd(a | b); break;
                        case 7: set_rd(a & b); break;
                        default: tr.illegal = true; break;
                    }
                }
                break;
            }
            case 0x3B: { // OP-32
                uint32_t a = uint32_t(x[rs1]), b = uint32_t(x[rs2]);
                switch (f3) {
                    case 0: set_rd(sext32(f7 == 0x20 ? (a - b) : (a + b))); break;
                    case 1: set_rd(sext32(a << (b & 31))); break;
                    case 5: set_rd(sext32(f7 == 0x20 ? uint32_t(int32_t(a) >> (b & 31)) : (a >> (b & 31)))); break;
                    default: tr.illegal = true; break;
                }
                break;
            }
            case 0x0F: break; // FENCE
            case 0x73: break; // SYSTEM (ECALL/EBREAK handled by test harness)
            default: tr.illegal = true; break;
        }

        x[0] = 0;
        pc = next_pc;
        return tr;
    }
};
