#pragma once
#include <cstdint>
#include <unordered_map>
#include <cstring>

// Lazy sparse 64-bit physical memory backend (4 KiB pages)
class SparseMem {
public:
    static constexpr uint64_t PAGE_SIZE = 4096;
    static constexpr uint64_t PAGE_MASK = ~(PAGE_SIZE - 1);

    uint8_t read_u8(uint64_t addr) const {
        uint64_t base = addr & PAGE_MASK;
        auto it = pages_.find(base);
        if (it == pages_.end()) return 0;
        return it->second[addr & (PAGE_SIZE - 1)];
    }

    void write_u8(uint64_t addr, uint8_t val) {
        uint64_t base = addr & PAGE_MASK;
        auto& page = pages_[base];
        if (page.empty()) page.resize(PAGE_SIZE, 0);
        page[addr & (PAGE_SIZE - 1)] = val;
    }

    uint16_t read_u16(uint64_t addr) const {
        return uint16_t(read_u8(addr)) | (uint16_t(read_u8(addr + 1)) << 8);
    }

    uint32_t read_u32(uint64_t addr) const {
        return uint32_t(read_u16(addr)) | (uint32_t(read_u16(addr + 2)) << 16);
    }

    uint64_t read_u64(uint64_t addr) const {
        return uint64_t(read_u32(addr)) | (uint64_t(read_u32(addr + 4)) << 32);
    }

    void write_u16(uint64_t addr, uint16_t v) {
        write_u8(addr, uint8_t(v & 0xFF));
        write_u8(addr + 1, uint8_t((v >> 8) & 0xFF));
    }

    void write_u32(uint64_t addr, uint32_t v) {
        write_u16(addr, uint16_t(v & 0xFFFF));
        write_u16(addr + 2, uint16_t((v >> 16) & 0xFFFF));
    }

    void write_u64(uint64_t addr, uint64_t v) {
        write_u32(addr, uint32_t(v & 0xFFFFFFFF));
        write_u32(addr + 4, uint32_t((v >> 32) & 0xFFFFFFFF));
    }

    size_t allocated_pages() const { return pages_.size(); }

private:
    std::unordered_map<uint64_t, std::vector<uint8_t>> pages_;
};
