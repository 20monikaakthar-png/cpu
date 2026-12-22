// rv64_c_decomp.sv — Combinational RV64C 16-bit to 32-bit decompressor
module rv64_c_decomp (
    input  logic [15:0] instr_c,
    output logic [31:0] instr_out,
    output logic        is_compressed,
    output logic        illegal_c
);

    logic [4:0] rs1_p, rs2_p;
    logic [1:0] op;
    logic [2:0] funct3;

    always_comb begin
        op            = instr_c[1:0];
        funct3        = instr_c[15:13];
        rs1_p         = {2'b01, instr_c[9:7]};
        rs2_p         = {2'b01, instr_c[4:2]};
        is_compressed = (op != 2'b11);
        instr_out     = {16'd0, instr_c};
        illegal_c     = 1'b0;

        if (is_compressed) begin
            unique case (op)
                2'b00: begin // Quadrant 0
                    unique case (funct3)
                        3'b000: begin // C.ADDI4SPN
                            logic [9:0] nzuimm;
                            nzuimm = {instr_c[10:7], instr_c[12:11], instr_c[5], instr_c[6], 2'b00};
                            if (nzuimm == 10'd0) illegal_c = 1'b1;
                            else instr_out = {2'b00, nzuimm, 5'd2, 3'b000, rs2_p, 7'b0010011};
                        end
                        3'b010: begin // C.LW
                            logic [6:0] uimm;
                            uimm = {instr_c[5], instr_c[12:10], instr_c[6], 2'b00};
                            instr_out = {5'd0, uimm, rs1_p, 3'b010, rs2_p, 7'b0000011};
                        end
                        3'b011: begin // C.LD (RV64C)
                            logic [7:0] uimm;
                            uimm = {instr_c[6:5], instr_c[12:10], 3'b000};
                            instr_out = {4'd0, uimm, rs1_p, 3'b011, rs2_p, 7'b0000011};
                        end
                        3'b110: begin // C.SW
                            logic [6:0] uimm;
                            uimm = {instr_c[5], instr_c[12:10], instr_c[6], 2'b00};
                            instr_out = {5'd0, uimm[6:5], rs2_p, rs1_p, 3'b010, uimm[4:0], 7'b0100011};
                        end
                        3'b111: begin // C.SD (RV64C)
                            logic [7:0] uimm;
                            uimm = {instr_c[6:5], instr_c[12:10], 3'b000};
                            instr_out = {4'd0, uimm[7:5], rs2_p, rs1_p, 3'b011, uimm[4:0], 7'b0100011};
                        end
                        default: illegal_c = 1'b1;
                    endcase
                end

                2'b01: begin // Quadrant 1
                    unique case (funct3)
                        3'b000: begin // C.NOP / C.ADDI
                            instr_out = {{6{instr_c[12]}}, instr_c[12], instr_c[6:2], instr_c[11:7], 3'b000, instr_c[11:7], 7'b0010011};
                        end
                        3'b001: begin // C.ADDIW (RV64C)
                            if (instr_c[11:7] == 5'd0) illegal_c = 1'b1;
                            else instr_out = {{6{instr_c[12]}}, instr_c[12], instr_c[6:2], instr_c[11:7], 3'b000, instr_c[11:7], 7'b0011011};
                        end
                        3'b010: begin // C.LI
                            instr_out = {{6{instr_c[12]}}, instr_c[12], instr_c[6:2], 5'd0, 3'b000, instr_c[11:7], 7'b0010011};
                        end
                        3'b011: begin // C.LUI / C.ADDI16SP
                            if (instr_c[11:7] == 5'd2) begin
                                logic [9:0] nz;
                                nz = {instr_c[12], instr_c[4:3], instr_c[5], instr_c[2], instr_c[6], 4'b0000};
                                if (nz == 10'd0) illegal_c = 1'b1;
                                else instr_out = {{2{nz[9]}}, nz, 5'd2, 3'b000, 5'd2, 7'b0010011};
                            end else begin
                                instr_out = {{14{instr_c[12]}}, instr_c[12], instr_c[6:2], instr_c[11:7], 7'b0110111};
                            end
                        end
                        3'b101: begin // C.J
                            logic [11:0] jimm;
                            jimm = {instr_c[12], instr_c[8], instr_c[10:9], instr_c[6], instr_c[7], instr_c[2], instr_c[11], instr_c[5:3], 1'b0};
                            instr_out = {jimm[11], jimm[10:1], jimm[11], {8{jimm[11]}}, 5'd0, 7'b1101111};
                        end
                        default: illegal_c = 1'b0;
                    endcase
                end

                2'b10: begin // Quadrant 2
                    unique case (funct3)
                        3'b000: instr_out = {6'b000000, instr_c[12], instr_c[6:2], instr_c[11:7], 3'b001, instr_c[11:7], 7'b0010011}; // C.SLLI
                        3'b010: instr_out = {4'd0, instr_c[3:2], instr_c[12], instr_c[6:4], 2'b00, 5'd2, 3'b010, instr_c[11:7], 7'b0000011}; // C.LWSP
                        3'b011: instr_out = {3'd0, instr_c[4:2], instr_c[12], instr_c[6:5], 3'b000, 5'd2, 3'b011, instr_c[11:7], 7'b0000011}; // C.LDSP
                        3'b100: begin // C.JR / C.MV / C.EBREAK / C.JALR / C.ADD
                            if (!instr_c[12]) begin
                                if (instr_c[6:2] == 5'd0) instr_out = {12'd0, instr_c[11:7], 3'b000, 5'd0, 7'b1100111}; // C.JR
                                else                      instr_out = {7'd0, instr_c[6:2], 5'd0, 3'b000, instr_c[11:7], 7'b0110011}; // C.MV
                            end else begin
                                if (instr_c[6:2] == 5'd0 && instr_c[11:7] == 5'd0) instr_out = 32'h0010_0073; // C.EBREAK
                                else if (instr_c[6:2] == 5'd0)                     instr_out = {12'd0, instr_c[11:7], 3'b000, 5'd1, 7'b1100111}; // C.JALR
                                else                                               instr_out = {7'd0, instr_c[6:2], instr_c[11:7], 3'b000, instr_c[11:7], 7'b0110011}; // C.ADD
                            end
                        end
                        default: illegal_c = 1'b0;
                    endcase
                end

                default: illegal_c = 1'b1;
            endcase
        end
    end

endmodule : rv64_c_decomp
