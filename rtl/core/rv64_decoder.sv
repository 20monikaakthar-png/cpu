// rv64_decoder.sv — RV64IMAC / SYSTEM instruction decoder (zero latches)
module rv64_decoder
    import rv64_pkg::*;
(
    input  logic [31:0] instr,
    output ctrl_t       ctrl
);

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [6:0] funct7;
    logic [5:0] funct6;
    logic [11:0] imm12;

    always_comb begin
        opcode = instr[6:0];
        funct3 = instr[14:12];
        funct7 = instr[31:25];
        funct6 = instr[31:26];
        imm12  = instr[31:20];

        ctrl = '0;
        ctrl.alu_op   = ALU_ADD;
        ctrl.imm_type = IMM_I;

        unique case (opcode)
            OP_LUI: begin
                ctrl.imm_type      = IMM_U;
                ctrl.alu_op        = ALU_COPY_B;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.rd_we         = 1'b1;
            end

            OP_AUIPC: begin
                ctrl.imm_type      = IMM_U;
                ctrl.alu_op        = ALU_ADD;
                ctrl.alu_src_a_pc  = 1'b1;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.rd_we         = 1'b1;
            end

            OP_JAL: begin
                ctrl.imm_type     = IMM_J;
                ctrl.is_jal       = 1'b1;
                ctrl.rd_we        = 1'b1;
                ctrl.wb_from_pc4  = 1'b1;
            end

            OP_JALR: begin
                if (funct3 == 3'b000) begin
                    ctrl.imm_type    = IMM_I;
                    ctrl.is_jalr     = 1'b1;
                    ctrl.rd_we       = 1'b1;
                    ctrl.wb_from_pc4 = 1'b1;
                end else begin
                    ctrl.illegal = 1'b1;
                end
            end

            OP_BRANCH: begin
                ctrl.imm_type  = IMM_B;
                ctrl.is_branch = 1'b1;
                unique case (funct3)
                    BR_EQ, BR_NE, BR_LT, BR_GE, BR_LTU, BR_GEU: ctrl.illegal = 1'b0;
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_LOAD: begin
                ctrl.imm_type      = IMM_I;
                ctrl.alu_op        = ALU_ADD;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.mem_read      = 1'b1;
                ctrl.rd_we         = 1'b1;
                ctrl.wb_from_mem   = 1'b1;
                unique case (funct3)
                    3'b000: begin ctrl.mem_size = 2'd0; ctrl.mem_unsigned = 1'b0; end // LB
                    3'b001: begin ctrl.mem_size = 2'd1; ctrl.mem_unsigned = 1'b0; end // LH
                    3'b010: begin ctrl.mem_size = 2'd2; ctrl.mem_unsigned = 1'b0; end // LW
                    3'b011: begin ctrl.mem_size = 2'd3; ctrl.mem_unsigned = 1'b0; end // LD
                    3'b100: begin ctrl.mem_size = 2'd0; ctrl.mem_unsigned = 1'b1; end // LBU
                    3'b101: begin ctrl.mem_size = 2'd1; ctrl.mem_unsigned = 1'b1; end // LHU
                    3'b110: begin ctrl.mem_size = 2'd2; ctrl.mem_unsigned = 1'b1; end // LWU
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_STORE: begin
                ctrl.imm_type      = IMM_S;
                ctrl.alu_op        = ALU_ADD;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.mem_write     = 1'b1;
                unique case (funct3)
                    3'b000: ctrl.mem_size = 2'd0; // SB
                    3'b001: ctrl.mem_size = 2'd1; // SH
                    3'b010: ctrl.mem_size = 2'd2; // SW
                    3'b011: ctrl.mem_size = 2'd3; // SD
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_IMM: begin
                ctrl.imm_type      = IMM_I;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.rd_we         = 1'b1;
                unique case (funct3)
                    3'b000: ctrl.alu_op = ALU_ADD;
                    3'b010: ctrl.alu_op = ALU_SLT;
                    3'b011: ctrl.alu_op = ALU_SLTU;
                    3'b100: ctrl.alu_op = ALU_XOR;
                    3'b110: ctrl.alu_op = ALU_OR;
                    3'b111: ctrl.alu_op = ALU_AND;
                    3'b001: begin
                        if (funct6 == 6'b000000) ctrl.alu_op = ALU_SLL;
                        else ctrl.illegal = 1'b1;
                    end
                    3'b101: begin
                        if (funct6 == 6'b000000)      ctrl.alu_op = ALU_SRL;
                        else if (funct6 == 6'b010000) ctrl.alu_op = ALU_SRA;
                        else ctrl.illegal = 1'b1;
                    end
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_IMM_32: begin
                ctrl.imm_type      = IMM_I;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.is_word       = 1'b1;
                ctrl.rd_we         = 1'b1;
                unique case (funct3)
                    3'b000: ctrl.alu_op = ALU_ADD;
                    3'b001: begin
                        if (funct7 == 7'b0000000) ctrl.alu_op = ALU_SLL;
                        else ctrl.illegal = 1'b1;
                    end
                    3'b101: begin
                        if (funct7 == 7'b0000000)      ctrl.alu_op = ALU_SRL;
                        else if (funct7 == 7'b0100000) ctrl.alu_op = ALU_SRA;
                        else ctrl.illegal = 1'b1;
                    end
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_REG: begin
                ctrl.rd_we = 1'b1;
                if (funct7 == 7'b0000001) begin
                    ctrl.is_muldiv = 1'b1;
                end else begin
                    unique case (funct3)
                        3'b000: begin
                            if (funct7 == 7'b0000000)      ctrl.alu_op = ALU_ADD;
                            else if (funct7 == 7'b0100000) ctrl.alu_op = ALU_SUB;
                            else ctrl.illegal = 1'b1;
                        end
                        3'b001: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_SLL;  else ctrl.illegal = 1'b1;
                        3'b010: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_SLT;  else ctrl.illegal = 1'b1;
                        3'b011: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_SLTU; else ctrl.illegal = 1'b1;
                        3'b100: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_XOR;  else ctrl.illegal = 1'b1;
                        3'b101: begin
                            if (funct7 == 7'b0000000)      ctrl.alu_op = ALU_SRL;
                            else if (funct7 == 7'b0100000) ctrl.alu_op = ALU_SRA;
                            else ctrl.illegal = 1'b1;
                        end
                        3'b110: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_OR;   else ctrl.illegal = 1'b1;
                        3'b111: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_AND;  else ctrl.illegal = 1'b1;
                        default: ctrl.illegal = 1'b1;
                    endcase
                end
            end

            OP_REG_32: begin
                ctrl.is_word = 1'b1;
                ctrl.rd_we   = 1'b1;
                if (funct7 == 7'b0000001) begin
                    ctrl.is_muldiv = 1'b1;
                end else begin
                    unique case (funct3)
                        3'b000: begin
                            if (funct7 == 7'b0000000)      ctrl.alu_op = ALU_ADD;
                            else if (funct7 == 7'b0100000) ctrl.alu_op = ALU_SUB;
                            else ctrl.illegal = 1'b1;
                        end
                        3'b001: if (funct7 == 7'b0000000) ctrl.alu_op = ALU_SLL; else ctrl.illegal = 1'b1;
                        3'b101: begin
                            if (funct7 == 7'b0000000)      ctrl.alu_op = ALU_SRL;
                            else if (funct7 == 7'b0100000) ctrl.alu_op = ALU_SRA;
                            else ctrl.illegal = 1'b1;
                        end
                        default: ctrl.illegal = 1'b1;
                    endcase
                end
            end

            OP_AMO: begin
                if (funct3 == 3'b010 || funct3 == 3'b011) begin
                    ctrl.is_amo   = 1'b1;
                    ctrl.mem_size = (funct3 == 3'b010) ? 2'd2 : 2'd3;
                    ctrl.rd_we    = 1'b1;
                end else begin
                    ctrl.illegal = 1'b1;
                end
            end

            OP_MISC_MEM: begin
                if (funct3 == 3'b000 || funct3 == 3'b001) begin
                    ctrl.is_fence = 1'b1;
                end else begin
                    ctrl.illegal = 1'b1;
                end
            end

            OP_SYSTEM: begin
                if (funct3 == 3'b000) begin
                    unique case (imm12)
                        12'h000: ctrl.is_ecall  = 1'b1;
                        12'h001: ctrl.is_ebreak = 1'b1;
                        12'h302: ctrl.is_mret   = 1'b1;
                        12'h102: ctrl.is_sret   = 1'b1;
                        default: begin
                            if (funct7 == 7'b0001001) ctrl.is_sfence = 1'b1;
                            else ctrl.illegal = 1'b1;
                        end
                    endcase
                end else begin
                    ctrl.is_csr = 1'b1;
                    ctrl.rd_we  = 1'b1;
                end
            end

            default: begin
                ctrl.illegal = 1'b1;
            end
        endcase
    end

endmodule : rv64_decoder
