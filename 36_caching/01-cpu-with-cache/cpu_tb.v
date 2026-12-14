`timescale 1ns / 1ps

// Testbench for the CPU with instruction cache (chapter 36): runs the counter program twice
// at the same time - on a CPU WITH cache and on one WITHOUT (CACHE = 0). Both fetch their
// instructions from a slow main memory with LATENCY cycles.
//
// For the CPU with cache, one line per clock cycle shows the pipeline; "IF: MISS" means
// the cache is waiting for main memory. At the end, both CPUs are compared with each other
// and with chapter 35 (ideal 1-cycle memory: 39 cycles).
module cpu_tb;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    localparam LATENCY      = 10;
    localparam TRACE_CYCLES = 40;
    localparam [31:0] BNE_ADDR = 32'h14;          // the program is done after the 10th bne

    cpu #(.PROGRAM("program.hex"), .LATENCY(LATENCY), .CACHE(1)) dut   (.clk(clk), .rst(rst));
    cpu #(.PROGRAM("program.hex"), .LATENCY(LATENCY), .CACHE(0)) nocache (.clk(clk), .rst(rst));

    function [8*5-1:0] mnemonic(input [31:0] i);
        case (i[6:0])
            7'b0110011: mnemonic = i[30] ? "sub" : (i[14:12] == 3'b111) ? "and" :
                                   (i[14:12] == 3'b110) ? "or" : "add";
            7'b0010011: mnemonic = (i == 32'h00000013) ? "nop" : "addi";
            7'b0000011: mnemonic = "lw";
            7'b0100011: mnemonic = "sw";
            7'b1100011: mnemonic = i[12] ? "bne" : "beq";
            default:    mnemonic = "bub";
        endcase
    endfunction

    // ---- CPU with cache ------------------------------------------------------
    integer cycles = 0, bnes = 0, fetches = 0, hits = 0, misses = 0, wait_cycles = 0;
    reg finished = 0, in_miss = 0;

    always @(posedge clk)
        if (!rst && !finished) begin
            cycles = cycles + 1;
            if (cycles <= TRACE_CYCLES)
                $display("cycle %2d   IF %-4s %02h   ID %-4s %02h   EX %-4s %02h   MEM %-4s %02h   WB %-4s %02h   %0s",
                         cycles,
                         dut.fetch_ready ? mnemonic(dut.inst) : "...", dut.pc[7:0],
                         mnemonic(dut.if_id_inst),  dut.if_id_pc[7:0],
                         mnemonic(dut.id_ex_inst),  dut.id_ex_pc[7:0],
                         mnemonic(dut.ex_mem_inst), dut.ex_mem_pc[7:0],
                         mnemonic(dut.mem_wb_inst), dut.mem_wb_pc[7:0],
                         !dut.fetch_ready ? "IF: MISS, waiting for main memory" :
                         dut.flush ? "FLUSH (mispredicted)" : "");
            if (cycles == TRACE_CYCLES + 1) $display("...");

            // count every fetch once: a hit, or a miss (counted when the waiting starts)
            if (!dut.fetch_ready) begin
                wait_cycles = wait_cycles + 1;
                if (!in_miss) misses = misses + 1;
                in_miss = 1;
            end else begin
                if (!in_miss) hits = hits + 1;
                in_miss = 0;
            end

            if (dut.mem_wb_inst[6:0] == 7'b1100011 && dut.mem_wb_pc == BNE_ADDR) begin
                bnes = bnes + 1;
                if (bnes == 10) finished = 1;
            end
        end

    // ---- CPU without cache: only count the cycles ------------------------------
    integer cycles_nc = 0, bnes_nc = 0;
    reg finished_nc = 0;

    always @(posedge clk)
        if (!rst && !finished_nc) begin
            cycles_nc = cycles_nc + 1;
            if (nocache.mem_wb_inst[6:0] == 7'b1100011 && nocache.mem_wb_pc == BNE_ADDR) begin
                bnes_nc = bnes_nc + 1;
                if (bnes_nc == 10) finished_nc = 1;
            end
        end

    initial begin
        $dumpfile("cpu.vcd");
        $dumpvars(0, cpu_tb);
        #12 rst = 0;
        wait (finished && finished_nc);
        @(negedge clk);

        $display("");
        $display("main memory: %0d cycles latency", LATENCY);
        $display("with cache:    %4d cycles (%.1f ns)   instruction fetches: %0d hits, %0d misses, %0d cycles waiting",
                 cycles, cycles * 0.2, hits, misses, wait_cycles);
        $display("without cache: %4d cycles (%.1f ns)   every fetch waits for main memory",
                 cycles_nc, cycles_nc * 0.2);
        $display("for comparison: chapter 35 with ideal 1-cycle memory: 39 cycles (7.8 ns)");
        $display("the cache makes the CPU %.1f times faster", 1.0 * cycles_nc / cycles);
        if (dut.rf.regs[1] == 10 && dut.dmem.mem[1] == 10 &&
            nocache.rf.regs[1] == 10 && nocache.dmem.mem[1] == 10 && misses == 2)
            $display("PASSED: both CPUs counted to 10; with cache only 2 misses (one per cache line of the program)");
        else
            $display("FAILED: x1 = %0d / %0d, memory[4] = %0d / %0d, %0d misses",
                     dut.rf.regs[1], nocache.rf.regs[1], dut.dmem.mem[1], nocache.dmem.mem[1], misses);
        $finish;
    end
endmodule
