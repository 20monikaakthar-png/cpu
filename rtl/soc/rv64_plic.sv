// rv64_plic.sv — Minimal Platform-Level Interrupt Controller
module rv64_plic (
    input  logic        clk,
    input  logic        rst,
    input  logic        sel,
    input  logic        we,
    input  logic [25:0] offset,
    input  logic [31:0] wdata,
    output logic [31:0] rdata,
    input  logic        ext_irq_src,
    output logic        irq_m_ext
);

    logic [2:0] prio_q;
    logic       enable_q;
    logic [2:0] threshold_q;
    logic       pending_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            prio_q      <= 3'd0;
            enable_q    <= 1'b0;
            threshold_q <= 3'd0;
            pending_q   <= 1'b0;
        end else begin
            pending_q <= ext_irq_src;
            if (sel && we) begin
                unique case (offset)
                    26'h00_0004: prio_q      <= wdata[2:0];
                    26'h00_2000: enable_q    <= wdata[1];
                    26'h20_0000: threshold_q <= wdata[2:0];
                    26'h20_0004: pending_q   <= 1'b0; // claim complete
                    default: ;
                endcase
            end
        end
    end

    always_comb begin
        rdata = 32'd0;
        if (sel) begin
            unique case (offset)
                26'h00_0004: rdata = {29'd0, prio_q};
                26'h00_1000: rdata = {30'd0, pending_q, 1'b0};
                26'h00_2000: rdata = {30'd0, enable_q, 1'b0};
                26'h20_0000: rdata = {29'd0, threshold_q};
                26'h20_0004: rdata = (pending_q && enable_q && (prio_q > threshold_q)) ? 32'd1 : 32'd0;
                default:     rdata = 32'd0;
            endcase
        end
    end

    assign irq_m_ext = pending_q && enable_q && (prio_q > threshold_q);

endmodule : rv64_plic
