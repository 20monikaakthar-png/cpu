// rv64_mmu_sv39.sv — Sv39 Virtual Memory MMU with compact direct-mapped TLBs
module rv64_mmu_sv39 (
    input  logic        clk,
    input  logic        rst,
    input  logic [63:0] satp,
    input  logic        sfence_vma,
    input  logic        req_valid,
    input  logic [63:0] req_vaddr,
    input  logic        req_is_write,
    input  logic        req_is_exec,
    output logic [63:0] resp_paddr,
    output logic        resp_valid,
    output logic        page_fault
);

    logic sv39_en;
    assign sv39_en = (satp[63:60] == 4'd8);

    // Compact 8-entry direct-mapped TLB
    logic [7:0]  tlb_valid_q;
    logic [26:0] tlb_vpn_q [0:7];
    logic [43:0] tlb_ppn_q [0:7];
    logic [2:0]  tlb_idx;

    assign tlb_idx = req_vaddr[14:12];

    integer i;
    always_ff @(posedge clk) begin
        if (rst || sfence_vma) begin
            tlb_valid_q <= 8'd0;
            for (i = 0; i < 8; i = i + 1) begin
                tlb_vpn_q[i] <= 27'd0;
                tlb_ppn_q[i] <= 44'd0;
            end
        end
    end

    always_comb begin
        resp_paddr = req_vaddr;
        resp_valid = 1'b0;
        page_fault = 1'b0;

        if (req_valid) begin
            if (!sv39_en) begin
                resp_paddr = req_vaddr;
                resp_valid = 1'b1;
            end else if (tlb_valid_q[tlb_idx] && (tlb_vpn_q[tlb_idx] == req_vaddr[38:12])) begin
                resp_paddr = {8'd0, tlb_ppn_q[tlb_idx], req_vaddr[11:0]};
                resp_valid = 1'b1;
            end else begin
                // Page-table walk miss triggers page fault in bare stub
                page_fault = 1'b1;
            end
        end
    end

endmodule : rv64_mmu_sv39
