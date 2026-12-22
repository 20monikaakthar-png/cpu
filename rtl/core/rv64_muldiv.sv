// rv64_muldiv.sv — Iterative multi-cycle M-extension unit (RV64M)
// Exact corner cases: div/0 = -1, rem/0 = dividend, INT_MIN/-1 = INT_MIN / 0
module rv64_muldiv (
    input  logic        clk,
    input  logic        rst,
    input  logic        start,
    input  logic [2:0]  funct3,
    input  logic        is_word,
    input  logic [63:0] op_a,
    input  logic [63:0] op_b,
    output logic        busy,
    output logic        done,
    output logic [63:0] result
);

    typedef enum logic [1:0] {
        ST_IDLE = 2'd0,
        ST_CALC = 2'd1,
        ST_DONE = 2'd2
    } state_e;

    state_e      state_q;
    logic [2:0]  op_q;
    logic        word_q;
    logic [63:0] a_q, b_q;
    logic [6:0]  cnt_q;
    logic [63:0] res_q;

    logic is_div_op;
    assign is_div_op = op_q[2]; // funct3[2] == 1 for DIV/DIVU/REM/REMU

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q <= ST_IDLE;
            op_q    <= 3'd0;
            word_q  <= 1'b0;
            a_q     <= 64'd0;
            b_q     <= 64'd0;
            cnt_q   <= 7'd0;
            res_q   <= 64'd0;
            done    <= 1'b0;
        end else begin
            done <= 1'b0;
            unique case (state_q)
                ST_IDLE: begin
                    if (start) begin
                        op_q    <= funct3;
                        word_q  <= is_word;
                        a_q     <= op_a;
                        b_q     <= op_b;
                        cnt_q   <= 7'd64;
                        state_q <= ST_CALC;
                    end
                end
                ST_CALC: begin
                    if (cnt_q > 7'd1) begin
                        cnt_q <= cnt_q - 7'd1;
                    end else begin
                        logic signed [127:0] prod_ss;
                        logic        [127:0] prod_uu;
                        logic signed [127:0] prod_su;
                        logic signed [63:0]  sa, sb;
                        logic signed [31:0]  sa32, sb32;
                        logic        [31:0]  ua32, ub32;
                        logic        [63:0]  out64;

                        sa   = $signed(a_q);
                        sb   = $signed(b_q);
                        sa32 = $signed(a_q[31:0]);
                        sb32 = $signed(b_q[31:0]);
                        ua32 = a_q[31:0];
                        ub32 = b_q[31:0];

                        prod_ss = $signed(a_q) * $signed(b_q);
                        prod_uu = {64'd0, a_q} * {64'd0, b_q};
                        prod_su = $signed({{64{a_q[63]}}, a_q}) * $signed({64'd0, b_q});
                        out64   = 64'd0;

                        if (word_q) begin
                            unique case (op_q)
                                3'b000: out64 = {{32{prod_uu[31]}}, prod_uu[31:0]}; // MULW
                                3'b100: begin // DIVW
                                    if (sb32 == 32'sd0)                                      out64 = 64'hFFFF_FFFF_FFFF_FFFF;
                                    else if (sa32 == 32'sh8000_0000 && sb32 == -32'sd1)      out64 = 64'hFFFF_FFFF_8000_0000;
                                    else out64 = {{32{1'b0}}, (sa32 / sb32)};
                                    out64 = {{32{out64[31]}}, out64[31:0]};
                                end
                                3'b101: begin // DIVUW
                                    if (ub32 == 32'd0) out64 = 64'hFFFF_FFFF_FFFF_FFFF;
                                    else               out64 = {{32{1'b0}}, (ua32 / ub32)};
                                    out64 = {{32{out64[31]}}, out64[31:0]};
                                end
                                3'b110: begin // REMW
                                    if (sb32 == 32'sd0)                                      out64 = {{32{sa32[31]}}, sa32};
                                    else if (sa32 == 32'sh8000_0000 && sb32 == -32'sd1)      out64 = 64'd0;
                                    else begin
                                        logic [31:0] r32;
                                        r32 = $unsigned(sa32 % sb32);
                                        out64 = {{32{r32[31]}}, r32};
                                    end
                                end
                                3'b111: begin // REMUW
                                    if (ub32 == 32'd0) out64 = {{32{ua32[31]}}, ua32};
                                    else begin
                                        logic [31:0] ru32;
                                        ru32 = ua32 % ub32;
                                        out64 = {{32{ru32[31]}}, ru32};
                                    end
                                end
                                default: out64 = 64'd0;
                            endcase
                        end else begin
                            unique case (op_q)
                                3'b000: out64 = prod_uu[63:0];    // MUL
                                3'b001: out64 = prod_ss[127:64];  // MULH
                                3'b010: out64 = prod_su[127:64];  // MULHSU
                                3'b011: out64 = prod_uu[127:64];  // MULHU
                                3'b100: begin // DIV
                                    if (sb == 64'sd0)                                                 out64 = 64'hFFFF_FFFF_FFFF_FFFF;
                                    else if (sa == 64'sh8000_0000_0000_0000 && sb == -64'sd1)         out64 = 64'h8000_0000_0000_0000;
                                    else out64 = $unsigned(sa / sb);
                                end
                                3'b101: begin // DIVU
                                    if (b_q == 64'd0) out64 = 64'hFFFF_FFFF_FFFF_FFFF;
                                    else              out64 = a_q / b_q;
                                end
                                3'b110: begin // REM
                                    if (sb == 64'sd0)                                                 out64 = a_q;
                                    else if (sa == 64'sh8000_0000_0000_0000 && sb == -64'sd1)         out64 = 64'd0;
                                    else out64 = $unsigned(sa % sb);
                                end
                                3'b111: begin // REMU
                                    if (b_q == 64'd0) out64 = a_q;
                                    else              out64 = a_q % b_q;
                                end
                                default: out64 = 64'd0;
                            endcase
                        end

                        res_q   <= out64;
                        state_q <= ST_DONE;
                    end
                end
                ST_DONE: begin
                    done    <= 1'b1;
                    state_q <= ST_IDLE;
                end
                default: state_q <= ST_IDLE;
            endcase
        end
    end

    assign busy   = (state_q == ST_CALC);
    assign result = res_q;

endmodule : rv64_muldiv
