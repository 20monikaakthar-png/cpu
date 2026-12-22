// rv64_hazard.sv — Data forwarding (MEM > WB), load-use stall, flush & backpressure
module rv64_hazard
    import rv64_pkg::*;
(
    // ID stage source regs
    input  logic [4:0] id_rs1,
    input  logic [4:0] id_rs2,
    // EX stage
    input  logic       ex_valid,
    input  logic [4:0] ex_rs1,
    input  logic [4:0] ex_rs2,
    input  logic [4:0] ex_rd,
    input  logic       ex_mem_read,
    input  logic       ex_take_branch,
    input  logic       ex_busy,
    // MEM stage
    input  logic       mem_valid,
    input  logic [4:0] mem_rd,
    input  logic       mem_rd_we,
    input  logic       mem_busy,
    // WB stage
    input  logic       wb_valid,
    input  logic [4:0] wb_rd,
    input  logic       wb_rd_we,
    // Outputs
    output fwd_sel_e   fwd_a,
    output fwd_sel_e   fwd_b,
    output logic       stall_if,
    output logic       stall_id,
    output logic       stall_ex,
    output logic       flush_id,
    output logic       flush_ex
);

    logic load_use_hazard;
    logic backend_busy;

    always_comb begin
        fwd_a    = FWD_NONE;
        fwd_b    = FWD_NONE;
        stall_if = 1'b0;
        stall_id = 1'b0;
        stall_ex = 1'b0;
        flush_id = 1'b0;
        flush_ex = 1'b0;

        // Data forwarding: MEM has priority over WB; never forward x0
        if (ex_rs1 != 5'd0) begin
            if (mem_valid && mem_rd_we && (mem_rd == ex_rs1)) begin
                fwd_a = FWD_MEM;
            end else if (wb_valid && wb_rd_we && (wb_rd == ex_rs1)) begin
                fwd_a = FWD_WB;
            end
        end

        if (ex_rs2 != 5'd0) begin
            if (mem_valid && mem_rd_we && (mem_rd == ex_rs2)) begin
                fwd_b = FWD_MEM;
            end else if (wb_valid && wb_rd_we && (wb_rd == ex_rs2)) begin
                fwd_b = FWD_WB;
            end
        end

        // Load-use stall (EX is load, ID consumes rd != x0)
        load_use_hazard = ex_valid && ex_mem_read && (ex_rd != 5'd0) &&
                          ((ex_rd == id_rs1) || (ex_rd == id_rs2));

        // Multi-cycle unit or memory bus backpressure
        backend_busy = ex_busy || mem_busy;

        if (backend_busy) begin
            stall_if = 1'b1;
            stall_id = 1'b1;
            stall_ex = 1'b1;
        end else if (ex_take_branch) begin
            flush_id = 1'b1;
            flush_ex = 1'b1;
        end else if (load_use_hazard) begin
            stall_if = 1'b1;
            stall_id = 1'b1;
            flush_ex = 1'b1;
        end
    end

endmodule : rv64_hazard
