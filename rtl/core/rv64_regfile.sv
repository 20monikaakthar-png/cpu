// rv64_regfile.sv — 32x64-bit integer register file (2R1W)
// x0 hardwired to zero; read-during-write bypass included.
module rv64_regfile (
    input  logic        clk,
    input  logic        rst,
    input  logic [4:0]  rs1_addr,
    input  logic [4:0]  rs2_addr,
    output logic [63:0] rs1_data,
    output logic [63:0] rs2_data,
    input  logic        rd_we,
    input  logic [4:0]  rd_addr,
    input  logic [63:0] rd_data
);

    logic [63:0] regs [0:31];
    integer i;

    always_ff @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 32; i = i + 1) begin
                regs[i] <= 64'd0;
            end
        end else if (rd_we && (rd_addr != 5'd0)) begin
            regs[rd_addr] <= rd_data;
        end
    end

    always_comb begin
        rs1_data = 64'd0;
        rs2_data = 64'd0;

        if (rs1_addr == 5'd0) begin
            rs1_data = 64'd0;
        end else if (rd_we && (rd_addr == rs1_addr)) begin
            rs1_data = rd_data;
        end else begin
            rs1_data = regs[rs1_addr];
        end

        if (rs2_addr == 5'd0) begin
            rs2_data = 64'd0;
        end else if (rd_we && (rd_addr == rs2_addr)) begin
            rs2_data = rd_data;
        end else begin
            rs2_data = regs[rs2_addr];
        end
    end

endmodule : rv64_regfile
