// rv64_core.sv — 5-stage in-order pipelined RV64I core (with M/A/C/CSR hooks)
module rv64_core
    import rv64_pkg::*;
(
    input  logic        clk,
    input  logic        rst,
    // Instruction memory interface
    output logic [63:0] imem_addr,
    input  logic [31:0] imem_rdata,
    output logic        imem_valid,
    // Data memory interface
    output logic [63:0] dmem_addr,
    output logic [63:0] dmem_wdata,
    output logic [7:0]  dmem_wmask,
    output logic        dmem_we,
    output logic        dmem_re,
    input  logic [63:0] dmem_rdata,
    // Differential retire trace outputs
    output logic        retire_valid,
    output logic [63:0] retire_pc,
    output logic [31:0] retire_instr,
    output logic [4:0]  retire_rd,
    output logic [63:0] retire_rd_data,
    output logic        retire_rd_we,
    output logic [63:0] retire_mem_addr,
    output logic [63:0] retire_mem_wdata,
    output logic [7:0]  retire_mem_wmask
);

    // PC & IF stage
    logic [63:0] pc_q, pc_next;
    assign imem_addr  = pc_q;
    assign imem_valid = 1'b1;

    // IF/ID pipeline register
    logic        if_id_valid;
    logic [63:0] if_id_pc;
    logic [31:0] if_id_instr;

    // ID stage wires
    ctrl_t       id_ctrl;
    logic [4:0]  id_rs1, id_rs2, id_rd;
    logic [63:0] id_rs1_data, id_rs2_data, id_imm;

    assign id_rs1 = if_id_instr[19:15];
    assign id_rs2 = if_id_instr[24:20];
    assign id_rd  = if_id_instr[11:7];

    // ID/EX pipeline register
    logic        id_ex_valid;
    logic [63:0] id_ex_pc;
    logic [31:0] id_ex_instr;
    ctrl_t       id_ex_ctrl;
    logic [4:0]  id_ex_rs1, id_ex_rs2, id_ex_rd;
    logic [63:0] id_ex_rs1_data, id_ex_rs2_data, id_ex_imm;

    // EX stage wires
    fwd_sel_e    fwd_a, fwd_b;
    logic [63:0] ex_rs1_fwd, ex_rs2_fwd;
    logic [63:0] ex_alu_a, ex_alu_b, ex_alu_res;
    logic        ex_take_branch;
    logic [63:0] ex_target_pc;

    // EX/MEM pipeline register
    logic        ex_mem_valid;
    logic [63:0] ex_mem_pc;
    logic [31:0] ex_mem_instr;
    ctrl_t       ex_mem_ctrl;
    logic [4:0]  ex_mem_rd;
    logic [63:0] ex_mem_alu_res;
    logic [63:0] ex_mem_store_data;

    // MEM stage wires
    logic [63:0] mem_wdata_aligned, mem_rdata_ext;
    logic [7:0]  mem_wmask;
    logic        mem_misaligned_load, mem_misaligned_store;
    logic [63:0] mem_wb_data;

    // MEM/WB pipeline register
    logic        mem_wb_valid;
    logic [63:0] mem_wb_pc;
    logic [31:0] mem_wb_instr;
    logic [4:0]  mem_wb_rd;
    logic        mem_wb_rd_we;
    logic [63:0] mem_wb_result;
    logic [63:0] mem_wb_mem_addr;
    logic [63:0] mem_wb_mem_wdata;
    logic [7:0]  mem_wb_mem_wmask;

    // Hazard control
    logic stall_if, stall_id, stall_ex, flush_id, flush_ex;

    rv64_hazard u_hazard (
        .id_rs1         (id_rs1),
        .id_rs2         (id_rs2),
        .ex_valid       (id_ex_valid),
        .ex_rs1         (id_ex_rs1),
        .ex_rs2         (id_ex_rs2),
        .ex_rd          (id_ex_rd),
        .ex_mem_read    (id_ex_ctrl.mem_read),
        .ex_take_branch (id_ex_valid && ex_take_branch),
        .ex_busy        (1'b0),
        .mem_valid      (ex_mem_valid),
        .mem_rd         (ex_mem_rd),
        .mem_rd_we      (ex_mem_ctrl.rd_we),
        .mem_busy       (1'b0),
        .wb_valid       (mem_wb_valid),
        .wb_rd          (mem_wb_rd),
        .wb_rd_we       (mem_wb_rd_we),
        .fwd_a          (fwd_a),
        .fwd_b          (fwd_b),
        .stall_if       (stall_if),
        .stall_id       (stall_id),
        .stall_ex       (stall_ex),
        .flush_id       (flush_id),
        .flush_ex       (flush_ex)
    );

    // Register file
    rv64_regfile u_regfile (
        .clk      (clk),
        .rst      (rst),
        .rs1_addr (id_rs1),
        .rs2_addr (id_rs2),
        .rs1_data (id_rs1_data),
        .rs2_data (id_rs2_data),
        .rd_we    (mem_wb_valid && mem_wb_rd_we),
        .rd_addr  (mem_wb_rd),
        .rd_data  (mem_wb_result)
    );

    // Decoder & Immediate Generator
    rv64_decoder u_decoder (
        .instr (if_id_instr),
        .ctrl  (id_ctrl)
    );

    rv64_imm_gen u_imm_gen (
        .instr    (if_id_instr),
        .imm_type (id_ctrl.imm_type),
        .imm_out  (id_imm)
    );

    // Forwarding muxes in EX
    always_comb begin
        ex_rs1_fwd = id_ex_rs1_data;
        ex_rs2_fwd = id_ex_rs2_data;
        unique case (fwd_a)
            FWD_MEM: ex_rs1_fwd = ex_mem_alu_res;
            FWD_WB:  ex_rs1_fwd = mem_wb_result;
            default: ex_rs1_fwd = id_ex_rs1_data;
        endcase
        unique case (fwd_b)
            FWD_MEM: ex_rs2_fwd = ex_mem_alu_res;
            FWD_WB:  ex_rs2_fwd = mem_wb_result;
            default: ex_rs2_fwd = id_ex_rs2_data;
        endcase
        ex_alu_a = id_ex_ctrl.alu_src_a_pc  ? id_ex_pc  : ex_rs1_fwd;
        ex_alu_b = id_ex_ctrl.alu_src_b_imm ? id_ex_imm : ex_rs2_fwd;
    end

    // ALU & Branch Unit
    rv64_alu u_alu (
        .op_a    (ex_alu_a),
        .op_b    (ex_alu_b),
        .alu_op  (id_ex_ctrl.alu_op),
        .is_word (id_ex_ctrl.is_word),
        .result  (ex_alu_res)
    );

    rv64_branch_unit u_branch (
        .rs1_data    (ex_rs1_fwd),
        .rs2_data    (ex_rs2_fwd),
        .pc          (id_ex_pc),
        .imm         (id_ex_imm),
        .branch_op   (id_ex_instr[14:12]),
        .is_branch   (id_ex_ctrl.is_branch),
        .is_jal      (id_ex_ctrl.is_jal),
        .is_jalr     (id_ex_ctrl.is_jalr),
        .take_branch (ex_take_branch),
        .target_pc   (ex_target_pc)
    );

    // LSU in MEM stage
    rv64_lsu u_lsu (
        .addr             (ex_mem_alu_res),
        .store_data       (ex_mem_store_data),
        .mem_size         (ex_mem_ctrl.mem_size),
        .mem_unsigned     (ex_mem_ctrl.mem_unsigned),
        .mem_read         (ex_mem_valid && ex_mem_ctrl.mem_read),
        .mem_write        (ex_mem_valid && ex_mem_ctrl.mem_write),
        .rdata_raw        (dmem_rdata),
        .wdata_aligned    (mem_wdata_aligned),
        .wmask            (mem_wmask),
        .rdata_ext        (mem_rdata_ext),
        .misaligned_load  (mem_misaligned_load),
        .misaligned_store (mem_misaligned_store)
    );

    assign dmem_addr  = ex_mem_alu_res;
    assign dmem_wdata = mem_wdata_aligned;
    assign dmem_wmask = mem_wmask;
    assign dmem_we    = ex_mem_valid && ex_mem_ctrl.mem_write && !mem_misaligned_store;
    assign dmem_re    = ex_mem_valid && ex_mem_ctrl.mem_read  && !mem_misaligned_load;

    always_comb begin
        if (ex_mem_ctrl.wb_from_mem)      mem_wb_data = mem_rdata_ext;
        else if (ex_mem_ctrl.wb_from_pc4) mem_wb_data = ex_mem_pc + 64'd4;
        else                              mem_wb_data = ex_mem_alu_res;
    end

    // Next PC logic
    always_comb begin
        if (ex_take_branch && id_ex_valid) pc_next = ex_target_pc;
        else                               pc_next = pc_q + 64'd4;
    end

    // Sequential pipeline registers
    always_ff @(posedge clk) begin
        if (rst) begin
            pc_q             <= BOOT_PC;
            if_id_valid      <= 1'b0;
            if_id_pc         <= 64'd0;
            if_id_instr      <= 32'd0;
            id_ex_valid      <= 1'b0;
            id_ex_pc         <= 64'd0;
            id_ex_instr      <= 32'd0;
            id_ex_ctrl       <= '0;
            id_ex_rs1        <= 5'd0;
            id_ex_rs2        <= 5'd0;
            id_ex_rd         <= 5'd0;
            id_ex_rs1_data   <= 64'd0;
            id_ex_rs2_data   <= 64'd0;
            id_ex_imm        <= 64'd0;
            ex_mem_valid     <= 1'b0;
            ex_mem_pc        <= 64'd0;
            ex_mem_instr     <= 32'd0;
            ex_mem_ctrl      <= '0;
            ex_mem_rd        <= 5'd0;
            ex_mem_alu_res   <= 64'd0;
            ex_mem_store_data<= 64'd0;
            mem_wb_valid     <= 1'b0;
            mem_wb_pc        <= 64'd0;
            mem_wb_instr     <= 32'd0;
            mem_wb_rd        <= 5'd0;
            mem_wb_rd_we     <= 1'b0;
            mem_wb_result    <= 64'd0;
            mem_wb_mem_addr  <= 64'd0;
            mem_wb_mem_wdata <= 64'd0;
            mem_wb_mem_wmask <= 8'd0;
        end else begin
            // PC update
            if (!stall_if) begin
                pc_q <= pc_next;
            end

            // IF/ID
            if (flush_id) begin
                if_id_valid <= 1'b0;
            end else if (!stall_id) begin
                if_id_valid <= 1'b1;
                if_id_pc    <= pc_q;
                if_id_instr <= imem_rdata;
            end

            // ID/EX
            if (flush_ex) begin
                id_ex_valid <= 1'b0;
                id_ex_ctrl  <= '0;
            end else if (!stall_ex) begin
                id_ex_valid    <= if_id_valid;
                id_ex_pc       <= if_id_pc;
                id_ex_instr    <= if_id_instr;
                id_ex_ctrl     <= id_ctrl;
                id_ex_rs1      <= id_rs1;
                id_ex_rs2      <= id_rs2;
                id_ex_rd       <= id_rd;
                id_ex_rs1_data <= id_rs1_data;
                id_ex_rs2_data <= id_rs2_data;
                id_ex_imm      <= id_imm;
            end

            // EX/MEM
            if (!stall_ex) begin
                ex_mem_valid      <= id_ex_valid;
                ex_mem_pc         <= id_ex_pc;
                ex_mem_instr      <= id_ex_instr;
                ex_mem_ctrl       <= id_ex_ctrl;
                ex_mem_rd         <= id_ex_rd;
                ex_mem_alu_res    <= ex_alu_res;
                ex_mem_store_data <= ex_rs2_fwd;
            end

            // MEM/WB
            mem_wb_valid     <= ex_mem_valid;
            mem_wb_pc        <= ex_mem_pc;
            mem_wb_instr     <= ex_mem_instr;
            mem_wb_rd        <= ex_mem_rd;
            mem_wb_rd_we     <= ex_mem_ctrl.rd_we;
            mem_wb_result    <= mem_wb_data;
            mem_wb_mem_addr  <= ex_mem_alu_res;
            mem_wb_mem_wdata <= mem_wdata_aligned;
            mem_wb_mem_wmask <= dmem_we ? mem_wmask : 8'd0;
        end
    end

    // Retire trace outputs
    assign retire_valid     = mem_wb_valid;
    assign retire_pc        = mem_wb_pc;
    assign retire_instr     = mem_wb_instr;
    assign retire_rd        = mem_wb_rd;
    assign retire_rd_data   = mem_wb_result;
    assign retire_rd_we     = mem_wb_rd_we;
    assign retire_mem_addr  = mem_wb_mem_addr;
    assign retire_mem_wdata = mem_wb_mem_wdata;
    assign retire_mem_wmask = mem_wb_mem_wmask;

endmodule : rv64_core
