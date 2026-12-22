// rv64_bus.sv — Address decoder matching frozen physical memory map
module rv64_bus
    import rv64_pkg::*;
(
    input  logic [63:0] addr,
    input  logic        req_valid,
    output logic        sel_bootrom,
    output logic        sel_clint,
    output logic        sel_plic,
    output logic        sel_uart,
    output logic        sel_ram,
    output logic        bus_err
);

    always_comb begin
        sel_bootrom = 1'b0;
        sel_clint   = 1'b0;
        sel_plic    = 1'b0;
        sel_uart    = 1'b0;
        sel_ram     = 1'b0;
        bus_err     = 1'b0;

        if (req_valid) begin
            if      (addr >= BOOTROM_BASE && addr <= BOOTROM_END) sel_bootrom = 1'b1;
            else if (addr >= CLINT_BASE   && addr <= CLINT_END)   sel_clint   = 1'b1;
            else if (addr >= PLIC_BASE    && addr <= PLIC_END)    sel_plic    = 1'b1;
            else if (addr >= UART_BASE    && addr <= UART_END)    sel_uart    = 1'b1;
            else if (addr >= RAM_BASE     && addr <= RAM_END)     sel_ram     = 1'b1;
            else                                                  bus_err     = 1'b1;
        end
    end

endmodule : rv64_bus
