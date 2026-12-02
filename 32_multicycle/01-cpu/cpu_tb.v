`timescale 1ns / 1ps

// Testbench for the multi-cycle CPU (chapter 32): runs the counter program from chapter 26.
// One line per CLOCK CYCLE shows how every instruction is spread over several cycles.
// At the end, the result and the performance are checked:
// 33 instructions in 122 cycles -> CPI = 3.70, with 200 ps per cycle: 24.4 ns.
module cpu_tb;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;                       // simulation only: 10 ns per cycle

    cpu #(.PROGRAM("program.hex")) dut (.clk(clk), .rst(rst));

    // copies of single array elements, so they appear in the waveform (see chapter 26)
    wire [31:0] x1   = dut.rf.regs[1];
    wire [31:0] x3   = dut.rf.regs[3];
    wire [31:0] mem4 = dut.dmem.mem[1];         // byte address 4 = word 1

    // The program has finished when the CPU is about to fetch the instruction at 0x18:
    // "beq x0, x0, 0" there jumps to itself forever (chapter 15).
    localparam [31:0] END_OF_PROGRAM = 32'h18;
    wire finished = (dut.state == 0) && (dut.pc == END_OF_PROGRAM);

    function [8*9-1:0] name(input [3:0] s);
        case (s)
            0: name = "FETCH";    1: name = "DECODE";   2: name = "EXEC_R";
            3: name = "EXEC_I";   4: name = "ADDR";     5: name = "MEM_READ";
            6: name = "MEM_WRITE";7: name = "WB_ALU";   8: name = "WB_MEM";
            9: name = "BRANCH";   default: name = "?";
        endcase
    endfunction

    integer cycles = 0, instructions = 0;

    // one line per cycle, printed at the rising edge (before the registers change)
    always @(posedge clk)
        if (!rst && !finished) begin
            cycles = cycles + 1;
            if (dut.state == 0) instructions = instructions + 1;
            $display("cycle %3d  %-9s  PC=0x%02h  IR=%08h  x1=%0d",
                     cycles, name(dut.state), dut.pc[7:0], (dut.state == 0) ? dut.inst : dut.ir, x1);
        end

    initial begin
        $dumpfile("cpu.vcd");
        $dumpvars(0, cpu_tb);
        #12 rst = 0;
        wait (finished);
        @(negedge clk);

        $display("");
        $display("%0d instructions in %0d cycles -> CPI = %.2f", instructions, cycles, 1.0 * cycles / instructions);
        $display("CPU time with 200 ps per cycle: %0d x 200 ps = %.1f ns (single-cycle: 26.4 ns)",
                 cycles, cycles * 0.2);
        if (x1 == 10 && x3 == 10 && mem4 == 10 && instructions == 33 && cycles == 122)
            $display("PASSED: counted to 10, 33 instructions in 122 cycles");
        else
            $display("FAILED: x1 = %0d, memory[4] = %0d, %0d instructions, %0d cycles", x1, mem4, instructions, cycles);
        $finish;
    end
endmodule
