// Multi-cycle RISC-V CPU (chapter 32).
// Instructions: add, sub, and, or, addi, lw, sw, beq, bne - the same as in chapter 26.
//
// Every instruction is executed in several steps of one clock cycle each (FETCH, DECODE, EXECUTE,
// MEMORY, WRITE BACK). Registers between the steps keep the values from one cycle to the next:
//   IR     - instruction register        OldPC - address of the current instruction
//   A, B   - operands from the register file
//   ALUOut - result of the ALU           MDR   - value read from the data memory
// One ALU does all calculations: PC + 4 in FETCH, the branch target in DECODE, the actual operation later.
// The control unit is a finite state machine (control_fsm.v).
//
// Unchanged from chapter 26: ALU, ALU control, immediate generator, register file, both memories.
module cpu #(
    parameter PROGRAM = "program.hex"
) (
    input  wire clk,
    input  wire rst
);
    // ---- control signals --------------------------------------------------------------------
    wire [3:0] state;
    wire       pc_write, pc_write_cond, pc_source, ir_write;
    wire [1:0] alu_src_a, alu_src_b, alu_op;
    wire       mem_read, mem_write, reg_write, mem_to_reg;

    // ---- registers between the steps --------------------------------------------------------
    reg [31:0] pc;
    reg [31:0] ir, old_pc;          // written in FETCH
    reg [31:0] a, b;                // written in every cycle (needed after DECODE)
    reg [31:0] alu_out;             // written in every cycle
    reg [31:0] mdr;                 // written in MEM_READ

    // ---- fields of the instruction in IR ----------------------------------------------------
    wire [6:0] opcode = ir[6:0];
    wire [4:0] rd     = ir[11:7];
    wire [2:0] funct3 = ir[14:12];
    wire [4:0] rs1    = ir[19:15];
    wire [4:0] rs2    = ir[24:20];

    // ---- control unit -------------------------------------------------------------------------
    control_fsm ctrl (
        .clk(clk), .rst(rst), .opcode(opcode), .state(state),
        .pc_write(pc_write), .pc_write_cond(pc_write_cond), .pc_source(pc_source), .ir_write(ir_write),
        .alu_src_a(alu_src_a), .alu_src_b(alu_src_b), .alu_op(alu_op),
        .mem_read(mem_read), .mem_write(mem_write), .reg_write(reg_write), .mem_to_reg(mem_to_reg)
    );

    // ---- instruction memory -------------------------------------------------------------------
    wire [31:0] inst;
    instr_mem #(.PROGRAM(PROGRAM)) imem (.addr(pc), .inst(inst));

    // ---- register file and immediate ----------------------------------------------------------
    wire [31:0] rd1, rd2, imm;
    wire [31:0] write_data = mem_to_reg ? mdr : alu_out;

    regfile rf (
        .clk(clk), .rs1(rs1), .rs2(rs2), .rd1(rd1), .rd2(rd2),
        .we(reg_write), .rd(rd), .wd(write_data)
    );
    imm_gen ig (.inst(ir), .imm(imm));

    // ---- ALU with its input multiplexers ------------------------------------------------------
    wire [31:0] alu_a = (alu_src_a == 2'b00) ? pc     :
                        (alu_src_a == 2'b01) ? old_pc : a;
    wire [31:0] alu_b = (alu_src_b == 2'b00) ? b      :
                        (alu_src_b == 2'b01) ? 32'd4  : imm;

    wire [3:0]  alu_ctrl;
    wire [31:0] alu_result;
    wire        zero, overflow;

    alu_control ac (.alu_op(alu_op), .funct7_5(ir[30]), .funct3(funct3), .alu_ctrl(alu_ctrl));
    alu alu (.a(alu_a), .b(alu_b), .ctrl(alu_ctrl), .result(alu_result), .zero(zero), .overflow(overflow));

    // ---- data memory --------------------------------------------------------------------------
    wire [31:0] mem_data;
    data_mem dmem (
        .clk(clk), .addr(alu_out), .mem_read(mem_read), .mem_write(mem_write),
        .wd(b), .rd(mem_data)
    );

    // ---- next PC ------------------------------------------------------------------------------
    // beq: taken if zero = 1, bne (funct3 = 001): taken if zero = 0 - as in chapter 17
    wire branch_taken = zero ^ funct3[0];
    wire [31:0] pc_next = pc_source ? alu_out : alu_result;

    // ---- registers ----------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst)
            pc <= 0;
        else if (pc_write || (pc_write_cond && branch_taken))
            pc <= pc_next;

        if (ir_write) begin
            ir     <= inst;
            old_pc <= pc;
        end

        a       <= rd1;
        b       <= rd2;
        alu_out <= alu_result;

        if (mem_read)
            mdr <= mem_data;
    end
endmodule
