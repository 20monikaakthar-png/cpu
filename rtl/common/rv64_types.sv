// rv64_types.sv — Packed pipeline-stage register structs for rv64gc-ada
package rv64_types;
    import rv64_pkg::*;

    typedef struct packed {
        logic        valid;
        logic [63:0] pc;
        logic [31:0] instr;
        logic        is_compressed;
    } if_id_t;

    typedef struct packed {
        logic        valid;
        logic [63:0] pc;
        logic [31:0] instr;
        ctrl_t       ctrl;
        logic [4:0]  rs1;
        logic [4:0]  rs2;
        logic [4:0]  rd;
        logic [63:0] rs1_data;
        logic [63:0] rs2_data;
        logic [63:0] imm;
    } id_ex_t;

    typedef struct packed {
        logic        valid;
        logic [63:0] pc;
        logic [31:0] instr;
        ctrl_t       ctrl;
        logic [4:0]  rd;
        logic [63:0] alu_res;
        logic [63:0] store_data;
    } ex_mem_t;

    typedef struct packed {
        logic        valid;
        logic [63:0] pc;
        logic [31:0] instr;
        logic [4:0]  rd;
        logic        rd_we;
        logic [63:0] result;
        logic [63:0] mem_addr;
        logic [63:0] mem_wdata;
        logic [7:0]  mem_wmask;
    } mem_wb_t;

endpackage : rv64_types
