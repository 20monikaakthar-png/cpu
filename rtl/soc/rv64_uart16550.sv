// rv64_uart16550.sv — Minimal 16550-compatible UART console
module rv64_uart16550 (
    input  logic       clk,
    input  logic       rst,
    input  logic       sel,
    input  logic       we,
    input  logic [2:0] offset,
    input  logic [7:0] wdata,
    output logic [7:0] rdata,
    output logic       tx_valid,
    output logic [7:0] tx_data
);

    logic [7:0] ier_q;
    logic [7:0] lcr_q;

    always_ff @(posedge clk) begin
        if (rst) begin
            ier_q    <= 8'd0;
            lcr_q    <= 8'd0;
            tx_valid <= 1'b0;
            tx_data  <= 8'd0;
        end else begin
            tx_valid <= 1'b0;
            if (sel && we) begin
                unique case (offset)
                    3'd0: begin
                        tx_valid <= 1'b1;
                        tx_data  <= wdata;
                    end
                    3'd1: ier_q <= wdata;
                    3'd3: lcr_q <= wdata;
                    default: ;
                endcase
            end
        end
    end

    always_comb begin
        rdata = 8'd0;
        if (sel) begin
            unique case (offset)
                3'd1: rdata = ier_q;
                3'd3: rdata = lcr_q;
                3'd5: rdata = 8'h60; // LSR: THRE | TEMT always ready
                default: rdata = 8'd0;
            endcase
        end
    end

endmodule : rv64_uart16550
