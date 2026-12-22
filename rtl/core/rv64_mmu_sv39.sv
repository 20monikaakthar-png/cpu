// rv64_mmu_sv39.sv — Full 3-level Sv39 Hardware Page-Table Walker + TLB
// Supports 1 GiB gigapages (L2), 2 MiB megapages (L1), and 4 KiB pages (L0).
module rv64_mmu_sv39 (
    input  logic        clk,
    input  logic        rst,
    input  logic [63:0] satp,
    input  logic        sfence_vma,
    // Translation request
    input  logic        req_valid,
    input  logic [63:0] req_vaddr,
    input  logic        req_is_write,
    input  logic        req_is_exec,
    input  logic        req_is_user,
    // Page-table walk memory interface
    output logic        ptw_req,
    output logic [63:0] ptw_addr,
    input  logic        ptw_resp_valid,
    input  logic [63:0] ptw_rdata,
    // Translation response
    output logic [63:0] resp_paddr,
    output logic        resp_valid,
    output logic        busy,
    output logic        page_fault
);

    typedef enum logic [2:0] {
        ST_IDLE = 3'd0,
        ST_WALK = 3'd1,
        ST_WAIT = 3'd2,
        ST_FILL = 3'd3,
        ST_FAULT = 3'd4
    } ptw_state_e;

    ptw_state_e  state_q;
    logic [1:0]  level_q;     // 2 -> 1 -> 0
    logic [43:0] ppn_q;
    logic [63:0] vaddr_q;
    logic        wr_q, exec_q, user_q;
    logic [63:0] pte_q;

    logic sv39_en;
    assign sv39_en = (satp[63:60] == 4'd8);

    // Compact 8-entry direct-mapped TLB
    logic [7:0]  tlb_valid_q;
    logic [26:0] tlb_vpn_q [0:7];
    logic [43:0] tlb_ppn_q [0:7];
    logic [7:0]  tlb_flags_q [0:7]; // PTE[7:0] = D,A,G,U,X,W,R,V

    logic [2:0]  tlb_idx;
    assign tlb_idx = req_vaddr[14:12];

    logic [8:0] vpn_sel;
    always_comb begin
        unique case (level_q)
            2'd2:    vpn_sel = vaddr_q[38:30];
            2'd1:    vpn_sel = vaddr_q[29:21];
            default: vpn_sel = vaddr_q[20:12];
        endcase
    end

    logic [63:0] leaf_paddr;
    logic        pte_v, pte_r, pte_w, pte_x, pte_u, pte_is_leaf;
    assign pte_v       = pte_q[0];
    assign pte_r       = pte_q[1];
    assign pte_w       = pte_q[2];
    assign pte_x       = pte_q[3];
    assign pte_u       = pte_q[4];
    assign pte_is_leaf = pte_r || pte_x;

    always_comb begin
        unique case (level_q)
            2'd2:    leaf_paddr = {8'd0, pte_q[53:28], vaddr_q[29:0]};
            2'd1:    leaf_paddr = {8'd0, pte_q[53:19], vaddr_q[20:0]};
            default: leaf_paddr = {8'd0, pte_q[53:10], vaddr_q[11:0]};
        endcase
    end

    integer i;
    always_ff @(posedge clk) begin
        if (rst || sfence_vma) begin
            state_q     <= ST_IDLE;
            level_q     <= 2'd2;
            ppn_q       <= 44'd0;
            vaddr_q     <= 64'd0;
            wr_q        <= 1'b0;
            exec_q      <= 1'b0;
            user_q      <= 1'b0;
            pte_q       <= 64'd0;
            tlb_valid_q <= 8'd0;
            for (i = 0; i < 8; i = i + 1) begin
                tlb_vpn_q[i]   <= 27'd0;
                tlb_ppn_q[i]   <= 44'd0;
                tlb_flags_q[i] <= 8'd0;
            end
        end else begin
            unique case (state_q)
                ST_IDLE: begin
                    if (req_valid && sv39_en) begin
                        if (!(tlb_valid_q[tlb_idx] && (tlb_vpn_q[tlb_idx] == req_vaddr[38:12]))) begin
                            vaddr_q <= req_vaddr;
                            wr_q    <= req_is_write;
                            exec_q  <= req_is_exec;
                            user_q  <= req_is_user;
                            ppn_q   <= satp[43:0];
                            level_q <= 2'd2;
                            state_q <= ST_WALK;
                        end
                    end
                end

                ST_WALK: begin
                    state_q <= ST_WAIT;
                end

                ST_WAIT: begin
                    if (ptw_resp_valid) begin
                        pte_q <= ptw_rdata;
                        if (!ptw_rdata[0] || (!ptw_rdata[1] && ptw_rdata[2])) begin
                            state_q <= ST_FAULT;
                        end else if (ptw_rdata[1] || ptw_rdata[3]) begin
                            // Leaf PTE found
                            state_q <= ST_FILL;
                        end else if (level_q == 2'd0) begin
                            state_q <= ST_FAULT;
                        end else begin
                            ppn_q   <= ptw_rdata[53:10];
                            level_q <= level_q - 2'd1;
                            state_q <= ST_WALK;
                        end
                    end
                end

                ST_FILL: begin
                    if ((wr_q && !pte_w) || (exec_q && !pte_x) || (!wr_q && !exec_q && !pte_r) || (user_q && !pte_u)) begin
                        state_q <= ST_FAULT;
                    end else begin
                        tlb_valid_q[vaddr_q[14:12]] <= 1'b1;
                        tlb_vpn_q[vaddr_q[14:12]]   <= vaddr_q[38:12];
                        tlb_ppn_q[vaddr_q[14:12]]   <= leaf_paddr[55:12];
                        tlb_flags_q[vaddr_q[14:12]] <= pte_q[7:0];
                        state_q <= ST_IDLE;
                    end
                end

                ST_FAULT: begin
                    state_q <= ST_IDLE;
                end

                default: state_q <= ST_IDLE;
            endcase
        end
    end

    always_comb begin
        ptw_req    = (state_q == ST_WALK);
        ptw_addr   = {8'd0, ppn_q, 12'd0} + {52'd0, vpn_sel, 3'b000};
        busy       = (state_q == ST_WALK) || (state_q == ST_WAIT) || (state_q == ST_FILL);
        resp_paddr = req_vaddr;
        resp_valid = 1'b0;
        page_fault = (state_q == ST_FAULT);

        if (req_valid && !sv39_en) begin
            resp_paddr = req_vaddr;
            resp_valid = 1'b1;
        end else if (req_valid && sv39_en && tlb_valid_q[tlb_idx] && (tlb_vpn_q[tlb_idx] == req_vaddr[38:12])) begin
            resp_paddr = {8'd0, tlb_ppn_q[tlb_idx], req_vaddr[11:0]};
            resp_valid = 1'b1;
        end
    end

endmodule : rv64_mmu_sv39
