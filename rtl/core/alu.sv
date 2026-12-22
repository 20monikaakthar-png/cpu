// alu.sv — Complete RV64I 64-bit ALU + W-suffix 32-bit sign-extended ops
// Explicit $signed() casts, complete default assignments, zero latches.
module alu
    import rv64_pkg::*;
(
    input  logic [63:0] op_a,
    input  logic [63:0] op_b,
    input  alu_op_e     alu_op,
    input  logic        is_word,
    output logic [63:0] result
);

    logic [63:0] res64;
    logic [31:0] res32;
    logic [5:0]  shamt64;
    logic [4:0]  shamt32;

    always_comb begin
        res64   = 64'd0;
        res32   = 32'd0;
        shamt64 = op_b[5:0];
        shamt32 = op_b[4:0];
        result  = 64'd0;

        if (is_word) begin
            unique case (alu_op)
                ALU_ADD:    res32 = op_a[31:0] + op_b[31:0];
                ALU_SUB:    res32 = op_a[31:0] - op_b[31:0];
                ALU_SLL:    res32 = op_a[31:0] << shamt32;
                ALU_SRL:    res32 = op_a[31:0] >> shamt32;
                ALU_SRA:    res32 = $unsigned($signed(op_a[31:0]) >>> shamt32);
                default:    res32 = 32'd0;
            endcase
            result = {{32{res32[31]}}, res32};
        end else begin
            unique case (alu_op)
                ALU_ADD:    res64 = op_a + op_b;
                ALU_SUB:    res64 = op_a - op_b;
                ALU_AND:    res64 = op_a & op_b;
                ALU_OR:     res64 = op_a | op_b;
                ALU_XOR:    res64 = op_a ^ op_b;
                ALU_SLL:    res64 = op_a << shamt64;
                ALU_SRL:    res64 = op_a >> shamt64;
                ALU_SRA:    res64 = $unsigned($signed(op_a) >>> shamt64);
                ALU_SLT:    res64 = ($signed(op_a) < $signed(op_b)) ? 64'd1 : 64'd0;
                ALU_SLTU:   res64 = (op_a < op_b) ? 64'd1 : 64'd0;
                ALU_COPY_B: res64 = op_b;
                default:    res64 = 64'd0;
            endcase
            result = res64;
        end
    end

endmodule : alu
