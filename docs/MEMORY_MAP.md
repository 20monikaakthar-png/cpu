# Frozen System-on-Chip Memory Map — `rv64gc-ada`

All physical addresses are 64-bit. Unmapped regions return a deterministic bus error / access-fault exception.

| Region | Base Address | End Address | Size | Description |
|--------|--------------|-------------|------|-------------|
| Boot ROM | `0x0000_1000` | `0x0000_1FFF` | 4 KiB | Reset vector sequence; jumps to `0x8000_0000` with `a0 = hartid`, `a1 = dtb_ptr` |
| CLINT | `0x0200_0000` | `0x0200_FFFF` | 64 KiB | `msip` (`+0x0000`), `mtimecmp` (`+0x4000`), `mtime` (`+0xBFF8`) |
| PLIC | `0x0C00_0000` | `0x0FFF_FFFF` | 64 MiB | Source priorities, pending bits, context enables, threshold, claim/complete |
| UART 16550 | `0x1000_0000` | `0x1000_00FF` | 256 B | THR/RBR (`+0x00`), IER (`+0x01`), LCR (`+0x03`), LSR (`+0x05`, THRE/TEMT ready) |
| Main RAM | `0x8000_0000` | `0x87FF_FFFF` | 128 MiB | Lazy sparse-allocated simulated DRAM in C++ testbench backend |
