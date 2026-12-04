`timescale 1ns / 1ps

// Testbench for the load-use stall (chapter 34): runs program_load.hex, in which two
// loads are directly followed by an instruction that needs the loaded value.
// One line per clock cycle shows the pipeline, the forwarding signals and the stall signal.
// "bub" is a bubble: an empty stage inserted by the hazard unit (or left after reset).
module load_tb;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    cpu #(.PROGRAM("program_load.hex")) dut (.clk(clk), .rst(rst));

    wire [31:0] mem12 = dut.dmem.mem[3];        // byte address 12 = word 3
    wire [31:0] mem16 = dut.dmem.mem[4];        // byte address 16 = word 4

    localparam [31:0] LAST_ADDR = 32'h28;       // the program is done when the last sw leaves WB

    function [8*5-1:0] mnemonic(input [31:0] i);
        case (i[6:0])
            7'b0110011: mnemonic = i[30] ? "sub" : (i[14:12] == 3'b111) ? "and" :
                                   (i[14:12] == 3'b110) ? "or" : "add";
            7'b0010011: mnemonic = (i == 32'h00000013) ? "nop" : "addi";
            7'b0000011: mnemonic = "lw";
            7'b0100011: mnemonic = "sw";
            7'b1100011: mnemonic = i[12] ? "bne" : "beq";
            default:    mnemonic = "bub";        // bubble
        endcase
    endfunction

    function [8*2-1:0] fwd(input [1:0] f);
        fwd = (f == 2'b10) ? " M" : (f == 2'b01) ? " W" : "--";
    endfunction

    wire [31:0] wb_inst = dut.mem_wb_inst;
    wire        wb_real = (wb_inst != 0) && (wb_inst != 32'h00000013);

    integer cycles = 0, useful = 0, stalls = 0;
    reg finished = 0;

    always @(posedge clk)
        if (!rst && !finished) begin
            cycles = cycles + 1;
            $display("cycle %2d   IF %-4s %02h   ID %-4s %02h   EX %-4s %02h   MEM %-4s %02h   WB %-4s %02h   fwd A %s B %s %s",
                     cycles,
                     mnemonic(dut.inst),        dut.pc[7:0],
                     mnemonic(dut.if_id_inst),  dut.if_id_pc[7:0],
                     mnemonic(dut.id_ex_inst),  dut.id_ex_pc[7:0],
                     mnemonic(dut.ex_mem_inst), dut.ex_mem_pc[7:0],
                     mnemonic(wb_inst),         dut.mem_wb_pc[7:0],
                     fwd(dut.forward_a), fwd(dut.forward_b),
                     dut.stall ? "  STALL" : "");
            if (dut.stall) stalls = stalls + 1;
            if (wb_real) useful = useful + 1;
            if (wb_real && dut.mem_wb_pc == LAST_ADDR) finished = 1;
        end

    initial begin
        $dumpfile("load.vcd");
        $dumpvars(0, load_tb);
        #12 rst = 0;
        wait (finished);
        @(negedge clk);

        $display("");
        $display("%0d instructions + %0d stall cycles in %0d cycles", useful, stalls, cycles);
        $display("  = %0d instructions + 4 cycles to fill the pipeline + %0d stalls", useful, stalls);
        $display("  CPI = %.2f", 1.0 * cycles / useful);
        if (mem12 == 8 && mem16 == 16 && stalls == 2 && useful == 11 && cycles == 17)
            $display("PASSED: memory[12] = 8, memory[16] = 16, 2 stalls, 11 instructions in 17 cycles");
        else
            $display("FAILED: memory[12] = %0d, memory[16] = %0d, %0d stalls, %0d instructions, %0d cycles",
                     mem12, mem16, stalls, useful, cycles);
        $finish;
    end
endmodule
