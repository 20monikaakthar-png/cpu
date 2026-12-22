// rv64_pkg.sv — Shared definitions for rv64gc-ada
package rv64_pkg;

    localparam logic [63:0] BOOT_PC      = 64'h0000_0000_0000_1000;
    localparam logic [63:0] RAM_BASE     = 64'h0000_0000_8000_0000;
    localparam logic [63:0] RAM_END      = 64'h0000_0000_87FF_FFFF;
    localparam logic [63:0] CLINT_BASE   = 64'h0000_0000_0200_0000;
    localparam logic [63:0] CLINT_END    = 64'h0000_0000_0200_FFFF;
    localparam logic [63:0] PLIC_BASE    = 64'h0000_0000_0C00_0000;
    localparam logic [63:0] PLIC_END     = 64'h0000_0000_0FFF_FFFF;
    localparam logic [63:0] UART_BASE    = 64'h0000_0000_1000_0000;
    localparam logic [63:0] UART_END     = 64'h0000_0000_1000_00FF;
    localparam logic [63:0] BOOTROM_BASE = 64'h0000_0000_0000_1000;
    localparam logic [63:0] BOOTROM_END  = 64'h0000_0000_0000_1FFF;

    // Base RV64 opcodes (bits [6:0])
    typedef enum logic [6:0] {
        OP_LOAD     = 7'b0000011,
        OP_MISC_MEM = 7'b0001111,
        OP_IMM      = 7'b0010011,
        OP_AUIPC    = 7'b0010111,
        OP_IMM_32   = 7'b0011011,
        OP_STORE    = 7'b0100011,
        OP_AMO      = 7'b0101111,
        OP_REG      = 7'b0110011,
        OP_LUI      = 7'b0110111,
        OP_REG_32   = 7'b0111011,
        OP_BRANCH   = 7'b1100011,
        OP_JALR     = 7'b1100111,
        OP_JAL      = 7'b1101111,
        OP_SYSTEM   = 7'b1110011
    } opcode_e;

    // ALU operations
    typedef enum logic [3:0] {
        ALU_ADD  = 4'd0,
        ALU_SUB  = 4'd1,
        ALU_AND  = 4'd2,
        ALU_OR   = 4'd3,
        ALU_XOR  = 4'd4,
        ALU_SLL  = 4'd5,
        ALU_SRL  = 4'd6,
        ALU_SRA  = 4'd7,
        ALU_SLT  = 4'd8,
        ALU_SLTU = 4'd9,
        ALU_COPY_B = 4'd10
    } alu_op_e;

    // Immediate format selector
    typedef enum logic [2:0] {
        IMM_I = 3'd0,
        IMM_S = 3'd1,
        IMM_B = 3'd2,
        IMM_U = 3'd3,
        IMM_J = 3'd4
    } imm_type_e;

    // Branch funct3 encodings
    typedef enum logic [2:0] {
        BR_EQ  = 3'b000,
        BR_NE  = 3'b001,
        BR_LT  = 3'b100,
        BR_GE  = 3'b101,
        BR_LTU = 3'b110,
        BR_GEU = 3'b111
    } branch_op_e;

    // Privilege levels
    typedef enum logic [1:0] {
        PRIV_U = 2'b00,
        PRIV_S = 2'b01,
        PRIV_M = 2'b11
    } priv_e;

    // Exception cause codes (mcause/scause when interrupt bit == 0)
    localparam logic [63:0] EXC_INSTR_MISALIGN = 64'd0;
    localparam logic [63:0] EXC_INSTR_ACCESS   = 64'd1;
    localparam logic [63:0] EXC_ILLEGAL_INSTR  = 64'd2;
    localparam logic [63:0] EXC_BREAKPOINT     = 64'd3;
    localparam logic [63:0] EXC_LOAD_MISALIGN  = 64'd4;
    localparam logic [63:0] EXC_LOAD_ACCESS    = 64'd5;
    localparam logic [63:0] EXC_STORE_MISALIGN = 64'd6;
    localparam logic [63:0] EXC_STORE_ACCESS   = 64'd7;
    localparam logic [63:0] EXC_ECALL_U        = 64'd8;
    localparam logic [63:0] EXC_ECALL_S        = 64'd9;
    localparam logic [63:0] EXC_ECALL_M        = 64'd11;
    localparam logic [63:0] EXC_INSTR_PGFAULT  = 64'd12;
    localparam logic [63:0] EXC_LOAD_PGFAULT   = 64'd13;
    localparam logic [63:0] EXC_STORE_PGFAULT  = 64'd15;

    // Interrupt cause codes (when interrupt bit 63 == 1)
    localparam logic [63:0] IRQ_S_SOFT  = 64'h8000_0000_0000_0001;
    localparam logic [63:0] IRQ_M_SOFT  = 64'h8000_0000_0000_0003;
    localparam logic [63:0] IRQ_S_TIMER = 64'h8000_0000_0000_0005;
    localparam logic [63:0] IRQ_M_TIMER = 64'h8000_0000_0000_0007;
    localparam logic [63:0] IRQ_S_EXT   = 64'h8000_0000_0000_0009;
    localparam logic [63:0] IRQ_M_EXT   = 64'h8000_0000_0000_000B;

    // Forwarding mux select encodings
    typedef enum logic [1:0] {
        FWD_NONE = 2'b00,
        FWD_MEM  = 2'b01,
        FWD_WB   = 2'b10
    } fwd_sel_e;

    // Control bundle emitted by rv64_decoder
    typedef struct packed {
        alu_op_e    alu_op;
        imm_type_e  imm_type;
        logic       is_word;
        logic       alu_src_a_pc;
        logic       alu_src_b_imm;
        logic       is_branch;
        logic       is_jal;
        logic       is_jalr;
        logic       mem_read;
        logic       mem_write;
        logic [1:0] mem_size;     // 0=B, 1=H, 2=W, 3=D
        logic       mem_unsigned;
        logic       rd_we;
        logic       wb_from_mem;
        logic       wb_from_pc4;
        logic       is_muldiv;
        logic       is_amo;
        logic       is_csr;
        logic       is_ecall;
        logic       is_ebreak;
        logic       is_mret;
        logic       is_sret;
        logic       is_sfence;
        logic       is_fence;
        logic       illegal;
    } ctrl_t;

endpackage : rv64_pkg
