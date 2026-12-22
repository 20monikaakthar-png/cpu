// rv64_clint.sv — Core-Local Interruptor (msip, mtimecmp, mtime)
module rv64_clint (
    input  logic        clk,
    input  logic        rst,
    input  logic        sel,
    input  logic        we,
    input  logic [15:0] offset,
    input  logic [63:0] wdata,
    output logic [63:0] rdata,
    output logic        irq_m_soft,
    output logic        irq_m_timer
);

    logic        msip_q;
    logic [63:0] mtimecmp_q;
    logic [63:0] mtime_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            msip_q     <= 1'b0;
            mtimecmp_q <= 64'hFFFF_FFFF_FFFF_FFFF;
            mtime_q    <= 64'd0;
        end else begin
            mtime_q <= mtime_q + 64'd1;
            if (sel && we) begin
                unique case (offset)
                    16'h0000: msip_q     <= wdata[0];
                    16'h4000: mtimecmp_q <= wdata;
                    16'hBFF8: mtime_q    <= wdata;
                    default:  ;
                endcase
            end
        end
    end

    always_comb begin
        rdata = 64'd0;
        if (sel) begin
            unique case (offset)
                16'h0000: rdata = {63'd0, msip_q};
                16'h4000: rdata = mtimecmp_q;
                16'hBFF8: rdata = mtime_q;
                default:  rdata = 64'd0;
            endcase
        end
    end

    assign irq_m_soft  = msip_q;
    assign irq_m_timer = (mtime_q >= mtimecmp_q);

endmodule : rv64_clint
