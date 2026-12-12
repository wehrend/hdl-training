`timescale 1ns / 1ps

// Testbench for the pipeline with dynamic branch prediction (chapter 35): runs the counter
// program WITHOUT any nops (program.hex). Only mispredicted branches flush 2 instructions.
// One line per clock cycle shows which instruction is in which stage ("bub" = bubble),
// the forwarding signals of the instruction in EX (-- / M / W) and FLUSH / STALL.
// At the end, the result and the performance are checked.
module cpu_tb;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;                       // simulation only: 10 ns per cycle

    cpu #(.PROGRAM("program.hex")) dut (.clk(clk), .rst(rst));

    // copies of single array elements, so they appear in the waveform (see chapter 26)
    wire [31:0] x1   = dut.rf.regs[1];
    wire [31:0] x3   = dut.rf.regs[3];
    wire [31:0] mem4 = dut.dmem.mem[1];         // byte address 4 = word 1

    localparam TRACE_CYCLES    = 24;            // how many cycles are printed
    localparam [31:0] BNE_ADDR = 32'h14;        // the program is done after the 10th bne
    localparam EXPECTED_CYCLES = 39;
    localparam LOST_PER_FLUSH  = 2;        // bubbles per flush

    function [8*5-1:0] mnemonic(input [31:0] i);
        case (i[6:0])
            7'b0110011: mnemonic = i[30] ? "sub" : (i[14:12] == 3'b111) ? "and" :
                                   (i[14:12] == 3'b110) ? "or" : "add";
            7'b0010011: mnemonic = (i == 32'h00000013) ? "nop" : "addi";
            7'b0000011: mnemonic = "lw";
            7'b0100011: mnemonic = "sw";
            7'b1100011: mnemonic = i[12] ? "bne" : "beq";
            default:    mnemonic = "bub";        // bubble (after reset, stall or flush)
        endcase
    endfunction

    function [8*2-1:0] fwd(input [1:0] f);
        fwd = (f == 2'b10) ? " M" : (f == 2'b01) ? " W" : "--";
    endfunction

    wire [31:0] wb_inst = dut.mem_wb_inst;
    wire        wb_real = (wb_inst != 0) && (wb_inst != 32'h00000013);
    wire        wb_bne  = (wb_inst[6:0] == 7'b1100011) && (dut.mem_wb_pc == BNE_ADDR);

    integer cycles = 0, useful = 0, bnes = 0, flushes = 0, stalls = 0, writes = 0, errors = 0;
    reg finished = 0;

    always @(posedge clk)
        if (!rst && !finished) begin
            cycles = cycles + 1;
            if (cycles <= TRACE_CYCLES)
                $display("cycle %2d   IF %-4s %02h   ID %-4s %02h   EX %-4s %02h   MEM %-4s %02h   WB %-4s %02h   fwd A %s B %s%s",
                         cycles,
                         mnemonic(dut.inst),        dut.pc[7:0],
                         mnemonic(dut.if_id_inst),  dut.if_id_pc[7:0],
                         mnemonic(dut.id_ex_inst),  dut.id_ex_pc[7:0],
                         mnemonic(dut.ex_mem_inst), dut.ex_mem_pc[7:0],
                         mnemonic(wb_inst),         dut.mem_wb_pc[7:0],
                         fwd(dut.forward_a), fwd(dut.forward_b),
                         dut.flush ? "   FLUSH (mispredicted)" : (dut.predict_taken && !dut.stall) ? "   IF: predict taken" : dut.stall ? "   STALL" : "");
            if (cycles == TRACE_CYCLES + 1) $display("...");

            if (dut.flush && dut.id_ex_pc == BNE_ADDR) flushes = flushes + 1;   // flushes caused by bne
            if (dut.stall && !dut.flush) stalls = stalls + 1;

            // every store must write the next number
            if (dut.ex_mem_mem_write) begin
                writes = writes + 1;
                if (dut.ex_mem_rd2 !== writes) begin
                    errors = errors + 1;
                    $display("ERROR: store %0d writes %0d", writes, dut.ex_mem_rd2);
                end
            end

            if (wb_real) useful = useful + 1;
            if (wb_bne) begin
                bnes = bnes + 1;
                if (bnes == 10) finished = 1;   // the last bne has left the pipeline
            end
        end

    initial begin
        $dumpfile("cpu.vcd");
        $dumpvars(0, cpu_tb);
        #12 rst = 0;
        wait (finished);
        @(negedge clk);

        $display("");
        $display("%0d instructions in %0d cycles = %0d + 4 to fill the pipeline + %0d lost",
                 useful, cycles, useful, cycles - useful - 4);
        $display("  %0d mispredictions of bne x %0d bubbles = %0d lost cycles", flushes, LOST_PER_FLUSH, flushes * LOST_PER_FLUSH);
        $display("  (first bne: not in the predictor yet; last bne: loop exit - its 2 bubbles come after the end of the measurement)");
        $display("  CPI = %.2f, CPU time with 200 ps per cycle: %0d x 200 ps = %.1f ns",
                 1.0 * cycles / useful, cycles, cycles * 0.2);
        if (x1 == 10 && x3 == 10 && mem4 == 10 && writes == 10 && errors == 0
            && useful == 33 && cycles == EXPECTED_CYCLES)
            $display("PASSED: counted to 10 without a single nop, 33 instructions in %0d cycles", cycles);
        else
            $display("FAILED: x1 = %0d, memory[4] = %0d, %0d writes, %0d instructions, %0d cycles",
                     x1, mem4, writes, useful, cycles);
        $finish;
    end
endmodule
