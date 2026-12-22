// rv64_amo.sv — Single-core A-extension unit (LR/SC reservation set + AMO RMW)
module rv64_amo (
    input  logic        clk,
    input  logic        rst,
    input  logic        amo_valid,
    input  logic [4:0]  amo_funct5,
    input  logic        is_word,
    input  logic [63:0] addr,
    input  logic [63:0] rs2_data,
    input  logic [63:0] mem_rdata,
    input  logic        trap_ret,
    input  logic        other_store,
    output logic        mem_we,
    output logic [63:0] mem_wdata,
    output logic [63:0] rd_result
);

    logic        resv_valid_q;
    logic [63:0] resv_addr_q;

    logic [63:0] old_val;
    logic [63:0] new_val;
    logic        sc_hit;

    always_comb begin
        old_val   = is_word ? {{32{mem_rdata[31]}}, mem_rdata[31:0]} : mem_rdata;
        new_val   = old_val;
        mem_we    = 1'b0;
        mem_wdata = rs2_data;
        rd_result = old_val;
        sc_hit    = resv_valid_q && (resv_addr_q == addr);

        if (amo_valid) begin
            unique case (amo_funct5)
                5'b00010: begin // LR
                    rd_result = old_val;
                end
                5'b00011: begin // SC
                    if (sc_hit) begin
                        mem_we    = 1'b1;
                        mem_wdata = is_word ? {2{rs2_data[31:0]}} : rs2_data;
                        rd_result = 64'd0; // success
                    end else begin
                        rd_result = 64'd1; // failure
                    end
                end
                5'b00001: begin new_val = rs2_data;                                                mem_we = 1'b1; end // AMOSWAP
                5'b00000: begin new_val = old_val + rs2_data;                                      mem_we = 1'b1; end // AMOADD
                5'b00100: begin new_val = old_val ^ rs2_data;                                      mem_we = 1'b1; end // AMOXOR
                5'b01100: begin new_val = old_val & rs2_data;                                      mem_we = 1'b1; end // AMOAND
                5'b01000: begin new_val = old_val | rs2_data;                                      mem_we = 1'b1; end // AMOOR
                5'b10000: begin new_val = ($signed(old_val) < $signed(rs2_data)) ? old_val : rs2_data; mem_we = 1'b1; end // AMOMIN
                5'b10100: begin new_val = ($signed(old_val) > $signed(rs2_data)) ? old_val : rs2_data; mem_we = 1'b1; end // AMOMAX
                5'b11000: begin new_val = (old_val < rs2_data) ? old_val : rs2_data;               mem_we = 1'b1; end // AMOMINU
                5'b11100: begin new_val = (old_val > rs2_data) ? old_val : rs2_data;               mem_we = 1'b1; end // AMOMAXU
                default:  mem_we = 1'b0;
            endcase

            if (amo_funct5 != 5'b00010 && amo_funct5 != 5'b00011) begin
                mem_wdata = is_word ? {2{new_val[31:0]}} : new_val;
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst || trap_ret) begin
            resv_valid_q <= 1'b0;
            resv_addr_q  <= 64'd0;
        end else if (amo_valid && (amo_funct5 == 5'b00010)) begin
            resv_valid_q <= 1'b1;
            resv_addr_q  <= addr;
        end else if ((amo_valid && (amo_funct5 == 5'b00011)) || other_store) begin
            resv_valid_q <= 1'b0;
        end
    end

endmodule : rv64_amo
