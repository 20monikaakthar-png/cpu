// rv64_soc.sv — Top-level SoC connecting core, bus, CLINT, PLIC, UART
module rv64_soc
    import rv64_pkg::*;
(
    input  logic        clk,
    input  logic        rst,
    // External RAM / BootROM backing interface
    output logic [63:0] imem_addr,
    input  logic [31:0] imem_rdata,
    output logic [63:0] dmem_addr,
    output logic [63:0] dmem_wdata,
    output logic [7:0]  dmem_wmask,
    output logic        dmem_we,
    output logic        dmem_re,
    input  logic [63:0] dmem_rdata,
    // UART console output
    output logic        uart_tx_valid,
    output logic [7:0]  uart_tx_data,
    // Bus fault indicator
    output logic        soc_bus_err
);

    logic        imem_valid;
    logic        sel_bootrom, sel_clint, sel_plic, sel_uart, sel_ram, bus_err;
    logic [63:0] clint_rdata;
    logic [31:0] plic_rdata;
    logic [7:0]  uart_rdata;
    logic [63:0] core_dmem_rdata;
    logic        irq_m_soft, irq_m_timer, irq_m_ext;

    rv64_core u_core (
        .clk              (clk),
        .rst              (rst),
        .imem_addr        (imem_addr),
        .imem_rdata       (imem_rdata),
        .imem_valid       (imem_valid),
        .dmem_addr        (dmem_addr),
        .dmem_wdata       (dmem_wdata),
        .dmem_wmask       (dmem_wmask),
        .dmem_we          (dmem_we),
        .dmem_re          (dmem_re),
        .dmem_rdata       (core_dmem_rdata),
        .irq_m_soft       (irq_m_soft),
        .irq_m_timer      (irq_m_timer),
        .irq_m_ext        (irq_m_ext),
        .retire_valid     (),
        .retire_pc        (),
        .retire_instr     (),
        .retire_rd        (),
        .retire_rd_data   (),
        .retire_rd_we     (),
        .retire_mem_addr  (),
        .retire_mem_wdata (),
        .retire_mem_wmask ()
    );

    rv64_bus u_bus (
        .addr        (dmem_addr),
        .req_valid   (dmem_we || dmem_re),
        .sel_bootrom (sel_bootrom),
        .sel_clint   (sel_clint),
        .sel_plic    (sel_plic),
        .sel_uart    (sel_uart),
        .sel_ram     (sel_ram),
        .bus_err     (bus_err)
    );

    rv64_clint u_clint (
        .clk         (clk),
        .rst         (rst),
        .sel         (sel_clint),
        .we          (dmem_we),
        .offset      (dmem_addr[15:0]),
        .wdata       (dmem_wdata),
        .rdata       (clint_rdata),
        .irq_m_soft  (irq_m_soft),
        .irq_m_timer (irq_m_timer)
    );

    rv64_plic u_plic (
        .clk         (clk),
        .rst         (rst),
        .sel         (sel_plic),
        .we          (dmem_we),
        .offset      (dmem_addr[25:0]),
        .wdata       (dmem_wdata[31:0]),
        .rdata       (plic_rdata),
        .ext_irq_src (1'b0),
        .irq_m_ext   (irq_m_ext)
    );

    rv64_uart16550 u_uart (
        .clk      (clk),
        .rst      (rst),
        .sel      (sel_uart),
        .we       (dmem_we),
        .offset   (dmem_addr[2:0]),
        .wdata    (dmem_wdata[7:0]),
        .rdata    (uart_rdata),
        .tx_valid (uart_tx_valid),
        .tx_data  (uart_tx_data)
    );

    always_comb begin
        if      (sel_clint) core_dmem_rdata = clint_rdata;
        else if (sel_plic)  core_dmem_rdata = {32'd0, plic_rdata};
        else if (sel_uart)  core_dmem_rdata = {56'd0, uart_rdata};
        else                core_dmem_rdata = dmem_rdata;
    end

    assign soc_bus_err = bus_err;

endmodule : rv64_soc
