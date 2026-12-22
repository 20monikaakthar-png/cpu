// decoder.sv — Complete RV64I / M / A / SYSTEM instruction decoder (zero latches)
module decoder
    import rv64_pkg::*;
(
    input  logic [31:0] instr,
    output ctrl_t       ctrl
);

    logic [6:0]  opcode;
    logic [2:0]  funct3;
    logic [6:0]  funct7;
    logic [5:0]  funct6;
    logic [11:0] imm12;

    always_comb begin
        opcode = instr[6:0];
        funct3 = instr[14:12];
        funct7 = instr[31:25];
        funct6 = instr[31:26];
        imm12  = instr[31:20];

        ctrl          = '0;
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
                ctrl.imm_type    = IMM_J;
                ctrl.is_jal      = 1'b1;
                ctrl.rd_we       = 1'b1;
                ctrl.wb_from_pc4 = 1'b1;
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
                    F3_LB:  begin ctrl.mem_size = 2'd0; ctrl.mem_unsigned = 1'b0; end
                    F3_LH:  begin ctrl.mem_size = 2'd1; ctrl.mem_unsigned = 1'b0; end
                    F3_LW:  begin ctrl.mem_size = 2'd2; ctrl.mem_unsigned = 1'b0; end
                    F3_LD:  begin ctrl.mem_size = 2'd3; ctrl.mem_unsigned = 1'b0; end
                    F3_LBU: begin ctrl.mem_size = 2'd0; ctrl.mem_unsigned = 1'b1; end
                    F3_LHU: begin ctrl.mem_size = 2'd1; ctrl.mem_unsigned = 1'b1; end
                    F3_LWU: begin ctrl.mem_size = 2'd2; ctrl.mem_unsigned = 1'b1; end
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_STORE: begin
                ctrl.imm_type      = IMM_S;
                ctrl.alu_op        = ALU_ADD;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.mem_write     = 1'b1;
                unique case (funct3)
                    F3_SB: ctrl.mem_size = 2'd0;
                    F3_SH: ctrl.mem_size = 2'd1;
                    F3_SW: ctrl.mem_size = 2'd2;
                    F3_SD: ctrl.mem_size = 2'd3;
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_IMM: begin
                ctrl.imm_type      = IMM_I;
                ctrl.alu_src_b_imm = 1'b1;
                ctrl.rd_we         = 1'b1;
                unique case (funct3)
                    F3_ADD_SUB: ctrl.alu_op = ALU_ADD;
                    F3_SLT:     ctrl.alu_op = ALU_SLT;
                    F3_SLTU:    ctrl.alu_op = ALU_SLTU;
                    F3_XOR:     ctrl.alu_op = ALU_XOR;
                    F3_OR:      ctrl.alu_op = ALU_OR;
                    F3_AND:     ctrl.alu_op = ALU_AND;
                    F3_SLL: begin
                        if (funct6 == F6_BASE) ctrl.alu_op = ALU_SLL;
                        else                   ctrl.illegal = 1'b1;
                    end
                    F3_SR: begin
                        if (funct6 == F6_BASE)     ctrl.alu_op = ALU_SRL;
                        else if (funct6 == F6_ALT) ctrl.alu_op = ALU_SRA;
                        else                       ctrl.illegal = 1'b1;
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
                    F3_ADD_SUB: ctrl.alu_op = ALU_ADD;
                    F3_SLL: begin
                        if (funct7 == F7_BASE) ctrl.alu_op = ALU_SLL;
                        else                   ctrl.illegal = 1'b1;
                    end
                    F3_SR: begin
                        if (funct7 == F7_BASE)     ctrl.alu_op = ALU_SRL;
                        else if (funct7 == F7_ALT) ctrl.alu_op = ALU_SRA;
                        else                       ctrl.illegal = 1'b1;
                    end
                    default: ctrl.illegal = 1'b1;
                endcase
            end

            OP_REG: begin
                ctrl.rd_we = 1'b1;
                if (funct7 == F7_MULDIV) begin
                    ctrl.is_muldiv = 1'b1;
                end else begin
                    unique case (funct3)
                        F3_ADD_SUB: begin
                            if (funct7 == F7_BASE)     ctrl.alu_op = ALU_ADD;
                            else if (funct7 == F7_ALT) ctrl.alu_op = ALU_SUB;
                            else                       ctrl.illegal = 1'b1;
                        end
                        F3_SLL:  if (funct7 == F7_BASE) ctrl.alu_op = ALU_SLL;  else ctrl.illegal = 1'b1;
                        F3_SLT:  if (funct7 == F7_BASE) ctrl.alu_op = ALU_SLT;  else ctrl.illegal = 1'b1;
                        F3_SLTU: if (funct7 == F7_BASE) ctrl.alu_op = ALU_SLTU; else ctrl.illegal = 1'b1;
                        F3_XOR:  if (funct7 == F7_BASE) ctrl.alu_op = ALU_XOR;  else ctrl.illegal = 1'b1;
                        F3_SR: begin
                            if (funct7 == F7_BASE)     ctrl.alu_op = ALU_SRL;
                            else if (funct7 == F7_ALT) ctrl.alu_op = ALU_SRA;
                            else                       ctrl.illegal = 1'b1;
                        end
                        F3_OR:   if (funct7 == F7_BASE) ctrl.alu_op = ALU_OR;   else ctrl.illegal = 1'b1;
                        F3_AND:  if (funct7 == F7_BASE) ctrl.alu_op = ALU_AND;  else ctrl.illegal = 1'b1;
                        default: ctrl.illegal = 1'b1;
                    endcase
                end
            end

            OP_REG_32: begin
                ctrl.is_word = 1'b1;
                ctrl.rd_we   = 1'b1;
                if (funct7 == F7_MULDIV) begin
                    ctrl.is_muldiv = 1'b1;
                end else begin
                    unique case (funct3)
                        F3_ADD_SUB: begin
                            if (funct7 == F7_BASE)     ctrl.alu_op = ALU_ADD;
                            else if (funct7 == F7_ALT) ctrl.alu_op = ALU_SUB;
                            else                       ctrl.illegal = 1'b1;
                        end
                        F3_SLL: if (funct7 == F7_BASE) ctrl.alu_op = ALU_SLL; else ctrl.illegal = 1'b1;
                        F3_SR: begin
                            if (funct7 == F7_BASE)     ctrl.alu_op = ALU_SRL;
                            else if (funct7 == F7_ALT) ctrl.alu_op = ALU_SRA;
                            else                       ctrl.illegal = 1'b1;
                        end
                        default: ctrl.illegal = 1'b1;
                    endcase
                end
            end

            OP_AMO: begin
                if (funct3 == F3_LW || funct3 == F3_LD) begin
                    ctrl.is_amo   = 1'b1;
                    ctrl.mem_size = (funct3 == F3_LW) ? 2'd2 : 2'd3;
                    ctrl.rd_we    = 1'b1;
                end else begin
                    ctrl.illegal = 1'b1;
                end
            end

            OP_MISC_MEM: begin
                if (funct3 == F3_FENCE || funct3 == F3_FENCE_I) begin
                    ctrl.is_fence = 1'b1;
                end else begin
                    ctrl.illegal = 1'b1;
                end
            end

            OP_SYSTEM: begin
                if (funct3 == F3_PRIV) begin
                    unique case (imm12)
                        12'h000: ctrl.is_ecall  = 1'b1;
                        12'h001: ctrl.is_ebreak = 1'b1;
                        12'h302: ctrl.is_mret   = 1'b1;
                        12'h102: ctrl.is_sret   = 1'b1;
                        default: begin
                            if (funct7 == F7_SFENCE) ctrl.is_sfence = 1'b1;
                            else                     ctrl.illegal   = 1'b1;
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

endmodule : decoder
