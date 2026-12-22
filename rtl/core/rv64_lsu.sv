// rv64_lsu.sv — Load-Store Unit (all 11 RV64I widths, masks, alignment checks)
module rv64_lsu (
    input  logic [63:0] addr,
    input  logic [63:0] store_data,
    input  logic [1:0]  mem_size,      // 0=B, 1=H, 2=W, 3=D
    input  logic        mem_unsigned,
    input  logic        mem_read,
    input  logic        mem_write,
    input  logic [63:0] rdata_raw,
    output logic [63:0] wdata_aligned,
    output logic [7:0]  wmask,
    output logic [63:0] rdata_ext,
    output logic        misaligned_load,
    output logic        misaligned_store
);

    logic [2:0] byte_off;
    logic [63:0] shifted_r;
    logic is_misaligned;

    always_comb begin
        byte_off         = addr[2:0];
        wdata_aligned    = 64'd0;
        wmask            = 8'd0;
        rdata_ext        = 64'd0;
        misaligned_load  = 1'b0;
        misaligned_store = 1'b0;
        is_misaligned    = 1'b0;
        shifted_r        = rdata_raw >> {byte_off, 3'b000};

        unique case (mem_size)
            2'd0: is_misaligned = 1'b0;
            2'd1: is_misaligned = (addr[0] != 1'b0);
            2'd2: is_misaligned = (addr[1:0] != 2'b00);
            2'd3: is_misaligned = (addr[2:0] != 3'b000);
            default: is_misaligned = 1'b0;
        endcase

        if (mem_read && is_misaligned)  misaligned_load  = 1'b1;
        if (mem_write && is_misaligned) misaligned_store = 1'b1;

        // Store byte-lane replication and mask
        unique case (mem_size)
            2'd0: begin
                wmask         = 8'b0000_0001 << byte_off;
                wdata_aligned = {8{store_data[7:0]}};
            end
            2'd1: begin
                wmask         = 8'b0000_0011 << byte_off;
                wdata_aligned = {4{store_data[15:0]}};
            end
            2'd2: begin
                wmask         = 8'b0000_1111 << byte_off;
                wdata_aligned = {2{store_data[31:0]}};
            end
            2'd3: begin
                wmask         = 8'b1111_1111;
                wdata_aligned = store_data;
            end
            default: begin
                wmask         = 8'd0;
                wdata_aligned = 64'd0;
            end
        endcase

        // Load extraction and sign/zero extension
        unique case (mem_size)
            2'd0: rdata_ext = mem_unsigned ? {56'd0, shifted_r[7:0]}  : {{56{shifted_r[7]}},  shifted_r[7:0]};
            2'd1: rdata_ext = mem_unsigned ? {48'd0, shifted_r[15:0]} : {{48{shifted_r[15]}}, shifted_r[15:0]};
            2'd2: rdata_ext = mem_unsigned ? {32'd0, shifted_r[31:0]} : {{32{shifted_r[31]}}, shifted_r[31:0]};
            2'd3: rdata_ext = rdata_raw;
            default: rdata_ext = 64'd0;
        endcase
    end

endmodule : rv64_lsu
