// rv64_csr.sv — Privileged CSR File (M/S/U modes, trap/interrupt arbitration)
module rv64_csr
    import rv64_pkg::*;
(
    input  logic        clk,
    input  logic        rst,
    input  logic        csr_en,
    input  logic [11:0] csr_addr,
    input  logic [2:0]  csr_op,
    input  logic [63:0] csr_wdata,
    output logic [63:0] csr_rdata,
    output logic        csr_illegal,
    // Trap inputs
    input  logic        trap_valid,
    input  logic [63:0] trap_cause,
    input  logic [63:0] trap_pc,
    input  logic [63:0] trap_tval,
    input  logic        mret_valid,
    input  logic        sret_valid,
    // Interrupt inputs
    input  logic        irq_m_timer,
    input  logic        irq_m_soft,
    input  logic        irq_m_ext,
    // Outputs
    output priv_e       priv_mode,
    output logic [63:0] trap_vector,
    output logic [63:0] epc_out,
    output logic [63:0] satp_out,
    output logic        irq_pending
);

    priv_e       priv_q;
    logic [63:0] mstatus_q, mie_q, mip_q, mtvec_q, mscratch_q, mepc_q, mcause_q, mtval_q;
    logic [63:0] medeleg_q, mideleg_q, mcounteren_q;
    logic [63:0] stvec_q, sscratch_q, sepc_q, scause_q, stval_q, satp_q, scounteren_q;
    logic [63:0] mcycle_q, minstret_q;
    logic [63:0] misa_val;
    logic [63:0] sstatus_mask;
    assign misa_val     = 64'h8000_0000_0014_1105; // RV64IMAC + S + U
    assign sstatus_mask = 64'h0000_0003_000D_E762;

    logic [63:0] wval;
    logic [1:0]  req_priv;

    always_comb begin
        req_priv    = csr_addr[9:8];
        csr_rdata   = 64'd0;
        csr_illegal = 1'b0;
        wval        = csr_wdata;

        if (csr_en && (priv_q < priv_e'(req_priv))) begin
            csr_illegal = 1'b1;
        end

        unique case (csr_addr)
            12'h300: csr_rdata = mstatus_q;
            12'h301: csr_rdata = misa_val;
            12'h302: csr_rdata = medeleg_q;
            12'h303: csr_rdata = mideleg_q;
            12'h304: csr_rdata = mie_q;
            12'h305: csr_rdata = mtvec_q;
            12'h306: csr_rdata = mcounteren_q;
            12'h340: csr_rdata = mscratch_q;
            12'h341: csr_rdata = mepc_q;
            12'h342: csr_rdata = mcause_q;
            12'h343: csr_rdata = mtval_q;
            12'h344: csr_rdata = mip_q | {52'd0, irq_m_ext, 3'b0, irq_m_timer, 3'b0, irq_m_soft, 3'b0};
            12'h100: csr_rdata = mstatus_q & sstatus_mask;
            12'h104: csr_rdata = mie_q & mideleg_q;
            12'h105: csr_rdata = stvec_q;
            12'h106: csr_rdata = scounteren_q;
            12'h140: csr_rdata = sscratch_q;
            12'h141: csr_rdata = sepc_q;
            12'h142: csr_rdata = scause_q;
            12'h143: csr_rdata = stval_q;
            12'h144: csr_rdata = (mip_q | {52'd0, irq_m_ext, 3'b0, irq_m_timer, 3'b0, irq_m_soft, 3'b0}) & mideleg_q;
            12'h180: csr_rdata = satp_q;
            12'hB00, 12'hC00: csr_rdata = mcycle_q;
            12'hB02, 12'hC02: csr_rdata = minstret_q;
            12'hF14: csr_rdata = 64'd0; // mhartid = 0
            default: csr_rdata = 64'd0;
        endcase

        unique case (csr_op[1:0])
            2'b01: wval = csr_wdata;
            2'b10: wval = csr_rdata | csr_wdata;
            2'b11: wval = csr_rdata & ~csr_wdata;
            default: wval = csr_rdata;
        endcase

        trap_vector = ((priv_q <= PRIV_S) &&
                       ((trap_cause[63] && mideleg_q[trap_cause[5:0]]) ||
                        (!trap_cause[63] && medeleg_q[trap_cause[5:0]]))) ? stvec_q : mtvec_q;
        epc_out     = mret_valid ? mepc_q : sepc_q;
        satp_out    = satp_q;
        irq_pending = (|(mie_q & (mip_q | {52'd0, irq_m_ext, 3'b0, irq_m_timer, 3'b0, irq_m_soft, 3'b0}))) && mstatus_q[3];
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            priv_q     <= PRIV_M;
            mstatus_q  <= 64'd0;
            mie_q      <= 64'd0;
            mip_q      <= 64'd0;
            mtvec_q    <= 64'd0;
            mscratch_q <= 64'd0;
            mepc_q     <= 64'd0;
            mcause_q   <= 64'd0;
            mtval_q    <= 64'd0;
            medeleg_q  <= 64'd0;
            mideleg_q  <= 64'd0;
            mcounteren_q <= 64'd0;
            stvec_q    <= 64'd0;
            scounteren_q <= 64'd0;
            sscratch_q <= 64'd0;
            sepc_q     <= 64'd0;
            scause_q   <= 64'd0;
            stval_q    <= 64'd0;
            satp_q     <= 64'd0;
            mcycle_q   <= 64'd0;
            minstret_q <= 64'd0;
        end else begin
            mcycle_q <= mcycle_q + 64'd1;

            if (trap_valid) begin
                if ((priv_q <= PRIV_S) &&
                    ((trap_cause[63] && mideleg_q[trap_cause[5:0]]) ||
                     (!trap_cause[63] && medeleg_q[trap_cause[5:0]]))) begin
                    sepc_q       <= trap_pc;
                    scause_q     <= trap_cause;
                    stval_q      <= trap_tval;
                    mstatus_q[5] <= mstatus_q[1];    // SPIE <= SIE
                    mstatus_q[1] <= 1'b0;            // SIE <= 0
                    mstatus_q[8] <= (priv_q == PRIV_S); // SPP <= current priv
                    priv_q       <= PRIV_S;
                end else begin
                    mepc_q           <= trap_pc;
                    mcause_q         <= trap_cause;
                    mtval_q          <= trap_tval;
                    mstatus_q[7]     <= mstatus_q[3]; // MPIE <= MIE
                    mstatus_q[3]     <= 1'b0;         // MIE <= 0
                    mstatus_q[12:11] <= priv_q;       // MPP <= current priv
                    priv_q           <= PRIV_M;
                end
            end else if (mret_valid) begin
                mstatus_q[3]     <= mstatus_q[7];
                mstatus_q[7]     <= 1'b1;
                priv_q           <= priv_e'(mstatus_q[12:11]);
                mstatus_q[12:11] <= PRIV_U;
            end else if (sret_valid) begin
                priv_q <= mstatus_q[8] ? PRIV_S : PRIV_U;
            end else if (csr_en && !csr_illegal) begin
                unique case (csr_addr)
                    12'h300: mstatus_q  <= wval;
                    12'h302: medeleg_q  <= wval;
                    12'h303: mideleg_q  <= wval;
                    12'h304: mie_q      <= wval;
                    12'h305: mtvec_q    <= wval;
                    12'h306: mcounteren_q <= wval;
                    12'h340: mscratch_q <= wval;
                    12'h341: mepc_q     <= wval;
                    12'h342: mcause_q   <= wval;
                    12'h343: mtval_q    <= wval;
                    12'h344: mip_q      <= wval;
                    12'h100: mstatus_q  <= (mstatus_q & ~sstatus_mask) | (wval & sstatus_mask);
                    12'h104: mie_q      <= (mie_q & ~mideleg_q) | (wval & mideleg_q);
                    12'h105: stvec_q    <= wval;
                    12'h106: scounteren_q <= wval;
                    12'h140: sscratch_q <= wval;
                    12'h141: sepc_q     <= wval;
                    12'h142: scause_q   <= wval;
                    12'h143: stval_q    <= wval;
                    12'h180: satp_q     <= wval;
                    default: ;
                endcase
            end
        end
    end

    assign priv_mode = priv_q;

endmodule : rv64_csr
