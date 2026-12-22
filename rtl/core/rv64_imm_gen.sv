// rv64_imm_gen.sv — Sign-extended 64-bit immediate generator (I/S/B/U/J)
module rv64_imm_gen
    import rv64_pkg::*;
(
    input  logic [31:0] instr,
    input  imm_type_e   imm_type,
    output logic [63:0] imm_out
);

    always_comb begin
        imm_out = 64'd0;
        unique case (imm_type)
            IMM_I: imm_out = {{52{instr[31]}}, instr[31:20]};
            IMM_S: imm_out = {{52{instr[31]}}, instr[31:25], instr[11:7]};
            IMM_B: imm_out = {{51{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            IMM_U: imm_out = {{32{instr[31]}}, instr[31:12], 12'b0};
            IMM_J: imm_out = {{43{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            default: imm_out = 64'd0;
        endcase
    end

endmodule : rv64_imm_gen
