// rv64_core.sv — Integrated 5-stage RV64GC-capable core (I + M + A + C + CSR + Sv39)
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
    // External interrupt inputs
    input  logic        irq_m_soft,
    input  logic        irq_m_timer,
    input  logic        irq_m_ext,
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
    logic [31:0] if_instr_decomp;
    logic        if_is_compressed, if_illegal_c;

    rv64_c_decomp u_c_decomp (
        .instr_c       (imem_rdata[15:0]),
        .instr_out     (if_instr_decomp),
        .is_compressed (if_is_compressed),
        .illegal_c     (if_illegal_c)
    );

    assign imem_addr  = pc_q;
    assign imem_valid = 1'b1;

    // IF/ID pipeline register
    logic        if_id_valid;
    logic [63:0] if_id_pc;
    logic [31:0] if_id_instr;
    logic        if_id_is_comp;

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

    // M-extension unit
    logic        muldiv_busy, muldiv_done;
    logic [63:0] muldiv_result;
    logic        muldiv_start;
    assign muldiv_start = id_ex_valid && id_ex_ctrl.is_muldiv && !muldiv_busy && !muldiv_done;

    rv64_muldiv u_muldiv (
        .clk     (clk),
        .rst     (rst),
        .start   (muldiv_start),
        .funct3  (id_ex_instr[14:12]),
        .is_word (id_ex_ctrl.is_word),
        .op_a    (ex_rs1_fwd),
        .op_b    (ex_rs2_fwd),
        .busy    (muldiv_busy),
        .done    (muldiv_done),
        .result  (muldiv_result)
    );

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

    // A-extension unit
    logic        amo_mem_we;
    logic [63:0] amo_mem_wdata, amo_rd_result;

    rv64_amo u_amo (
        .clk         (clk),
        .rst         (rst),
        .amo_valid   (ex_mem_valid && ex_mem_ctrl.is_amo),
        .amo_funct5  (ex_mem_instr[31:27]),
        .is_word     (ex_mem_ctrl.mem_size == 2'd2),
        .addr        (ex_mem_alu_res),
        .rs2_data    (ex_mem_store_data),
        .mem_rdata   (dmem_rdata),
        .trap_ret    (ex_mem_valid && (ex_mem_ctrl.is_mret || ex_mem_ctrl.is_sret)),
        .other_store (ex_mem_valid && ex_mem_ctrl.mem_write && !ex_mem_ctrl.is_amo),
        .mem_we      (amo_mem_we),
        .mem_wdata   (amo_mem_wdata),
        .rd_result   (amo_rd_result)
    );

    // CSR & Trap Controller
    priv_e       priv_mode;
    logic [63:0] csr_rdata, trap_vector, epc_out, satp_out;
    logic        csr_illegal, irq_pending;
    logic        trap_valid;
    logic [63:0] trap_cause;

    assign trap_valid = ex_mem_valid && (ex_mem_ctrl.is_ecall || ex_mem_ctrl.is_ebreak || ex_mem_ctrl.illegal || mem_misaligned_load || mem_misaligned_store || irq_pending);
    always_comb begin
        if (irq_pending)               trap_cause = IRQ_M_TIMER;
        else if (ex_mem_ctrl.is_ecall) trap_cause = EXC_ECALL_M;
        else if (ex_mem_ctrl.is_ebreak)trap_cause = EXC_BREAKPOINT;
        else if (mem_misaligned_load)  trap_cause = EXC_LOAD_MISALIGN;
        else if (mem_misaligned_store) trap_cause = EXC_STORE_MISALIGN;
        else                           trap_cause = EXC_ILLEGAL_INSTR;
    end

    rv64_csr u_csr (
        .clk         (clk),
        .rst         (rst),
        .csr_en      (ex_mem_valid && ex_mem_ctrl.is_csr),
        .csr_addr    (ex_mem_instr[31:20]),
        .csr_op      (ex_mem_instr[14:12]),
        .csr_wdata   (ex_mem_store_data),
        .csr_rdata   (csr_rdata),
        .csr_illegal (csr_illegal),
        .trap_valid  (trap_valid),
        .trap_cause  (trap_cause),
        .trap_pc     (ex_mem_pc),
        .trap_tval   (ex_mem_alu_res),
        .mret_valid  (ex_mem_valid && ex_mem_ctrl.is_mret),
        .sret_valid  (ex_mem_valid && ex_mem_ctrl.is_sret),
        .irq_m_timer (irq_m_timer),
        .irq_m_soft  (irq_m_soft),
        .irq_m_ext   (irq_m_ext),
        .priv_mode   (priv_mode),
        .trap_vector (trap_vector),
        .epc_out     (epc_out),
        .satp_out    (satp_out),
        .irq_pending (irq_pending)
    );

    // Sv39 MMU (data path hook)
    logic        mmu_busy, mmu_resp_valid, mmu_page_fault;
    logic [63:0] mmu_paddr, mmu_ptw_addr;
    logic        mmu_ptw_req;

    rv64_mmu_sv39 u_mmu (
        .clk            (clk),
        .rst            (rst),
        .satp           (satp_out),
        .sfence_vma     (ex_mem_valid && ex_mem_ctrl.is_sfence),
        .req_valid      (ex_mem_valid && (ex_mem_ctrl.mem_read || ex_mem_ctrl.mem_write)),
        .req_vaddr      (ex_mem_alu_res),
        .req_is_write   (ex_mem_ctrl.mem_write),
        .req_is_exec    (1'b0),
        .req_is_user    (priv_mode == PRIV_U),
        .ptw_req        (mmu_ptw_req),
        .ptw_addr       (mmu_ptw_addr),
        .ptw_resp_valid (1'b1),
        .ptw_rdata      (dmem_rdata),
        .resp_paddr     (mmu_paddr),
        .resp_valid     (mmu_resp_valid),
        .busy           (mmu_busy),
        .page_fault     (mmu_page_fault)
    );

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
        .ex_take_branch ((id_ex_valid && ex_take_branch) || trap_valid),
        .ex_busy        (muldiv_busy),
        .mem_valid      (ex_mem_valid),
        .mem_rd         (ex_mem_rd),
        .mem_rd_we      (ex_mem_ctrl.rd_we),
        .mem_busy       (mmu_busy),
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
        .addr             (mmu_paddr),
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

    assign dmem_addr  = mmu_ptw_req ? mmu_ptw_addr : mmu_paddr;
    assign dmem_wdata = ex_mem_ctrl.is_amo ? amo_mem_wdata : mem_wdata_aligned;
    assign dmem_wmask = ex_mem_ctrl.is_amo ? 8'hFF : mem_wmask;
    assign dmem_we    = ex_mem_valid && ((ex_mem_ctrl.mem_write && !mem_misaligned_store) || amo_mem_we);
    assign dmem_re    = (ex_mem_valid && (ex_mem_ctrl.mem_read || ex_mem_ctrl.is_amo) && !mem_misaligned_load) || mmu_ptw_req;

    always_comb begin
        if (ex_mem_ctrl.is_csr)           mem_wb_data = csr_rdata;
        else if (ex_mem_ctrl.is_amo)      mem_wb_data = amo_rd_result;
        else if (ex_mem_ctrl.wb_from_mem) mem_wb_data = mem_rdata_ext;
        else if (ex_mem_ctrl.wb_from_pc4) mem_wb_data = ex_mem_pc + (if_id_is_comp ? 64'd2 : 64'd4);
        else                              mem_wb_data = ex_mem_alu_res;
    end

    // Next PC logic
    always_comb begin
        if (trap_valid)                                                pc_next = trap_vector;
        else if (ex_mem_valid && (ex_mem_ctrl.is_mret || ex_mem_ctrl.is_sret)) pc_next = epc_out;
        else if (ex_take_branch && id_ex_valid)                        pc_next = ex_target_pc;
        else                                                           pc_next = pc_q + (if_is_compressed ? 64'd2 : 64'd4);
    end

    // Sequential pipeline registers
    always_ff @(posedge clk) begin
        if (rst) begin
            pc_q             <= BOOT_PC;
            if_id_valid      <= 1'b0;
            if_id_pc         <= 64'd0;
            if_id_instr      <= 32'd0;
            if_id_is_comp    <= 1'b0;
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
            if (!stall_if) pc_q <= pc_next;

            if (flush_id) begin
                if_id_valid <= 1'b0;
            end else if (!stall_id) begin
                if_id_valid   <= 1'b1;
                if_id_pc      <= pc_q;
                if_id_instr   <= if_is_compressed ? if_instr_decomp : imem_rdata;
                if_id_is_comp <= if_is_compressed;
            end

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

            if (!stall_ex) begin
                ex_mem_valid      <= id_ex_valid;
                ex_mem_pc         <= id_ex_pc;
                ex_mem_instr      <= id_ex_instr;
                ex_mem_ctrl       <= id_ex_ctrl;
                ex_mem_rd         <= id_ex_rd;
                ex_mem_alu_res    <= id_ex_ctrl.is_muldiv ? muldiv_result : ex_alu_res;
                ex_mem_store_data <= ex_rs2_fwd;
            end

            mem_wb_valid     <= ex_mem_valid && !trap_valid;
            mem_wb_pc        <= ex_mem_pc;
            mem_wb_instr     <= ex_mem_instr;
            mem_wb_rd        <= ex_mem_rd;
            mem_wb_rd_we     <= ex_mem_ctrl.rd_we;
            mem_wb_result    <= mem_wb_data;
            mem_wb_mem_addr  <= mmu_paddr;
            mem_wb_mem_wdata <= dmem_wdata;
            mem_wb_mem_wmask <= dmem_we ? dmem_wmask : 8'd0;
        end
    end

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
