// rv64_branch_unit.sv — Branch evaluator & branch/jump target generator
module rv64_branch_unit
    import rv64_pkg::*;
(
    input  logic [63:0] rs1_data,
    input  logic [63:0] rs2_data,
    input  logic [63:0] pc,
    input  logic [63:0] imm,
    input  logic [2:0]  branch_op,
    input  logic        is_branch,
    input  logic        is_jal,
    input  logic        is_jalr,
    output logic        take_branch,
    output logic [63:0] target_pc
);

    logic cond;

    always_comb begin
        cond        = 1'b0;
        take_branch = 1'b0;
        target_pc   = 64'd0;

        unique case (branch_op)
            BR_EQ:   cond = (rs1_data == rs2_data);
            BR_NE:   cond = (rs1_data != rs2_data);
            BR_LT:   cond = ($signed(rs1_data) < $signed(rs2_data));
            BR_GE:   cond = ($signed(rs1_data) >= $signed(rs2_data));
            BR_LTU:  cond = (rs1_data < rs2_data);
            BR_GEU:  cond = (rs1_data >= rs2_data);
            default: cond = 1'b0;
        endcase

        if (is_jalr) begin
            take_branch = 1'b1;
            target_pc   = (rs1_data + imm) & ~64'd1;
        end else if (is_jal) begin
            take_branch = 1'b1;
            target_pc   = pc + imm;
        end else if (is_branch && cond) begin
            take_branch = 1'b1;
            target_pc   = pc + imm;
        end
    end

endmodule : rv64_branch_unit
