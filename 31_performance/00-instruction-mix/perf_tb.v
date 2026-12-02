`timescale 1ns / 1ps

// Chapter 31: measuring the instruction mix of the counter program.
//
// The testbench runs the single-cycle CPU from chapter 26 (unchanged), counts the executed
// instructions by type until the program has reached its endless loop at 0x18, and then
// computes the CPU time with the CPU performance equation:
//
//     CPU time = instruction count (IC) x cycles per instruction (CPI) x clock period (T)
//
// The times per instruction type are the ones from the table in chapter 17
// (fetch 200 ps, register read 100 ps, ALU 200 ps, data memory 200 ps, write back 100 ps).
module perf_tb;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;                       // only for the simulation: 10 ns per cycle

    cpu #(.PROGRAM("program.hex")) dut (.clk(clk), .rst(rst));

    localparam [31:0] END_LOOP = 32'h18;        // address of the endless loop (beq x0, x0, 0)

    // ---- counters ------------------------------------------------------------------------
    integer n_rtype = 0, n_addi = 0, n_lw = 0, n_sw = 0, n_branch = 0, n_other = 0;
    integer cycles  = 0;

    // At the rising edge, dut.inst still holds the instruction that is executed in this cycle.
    always @(posedge clk)
        if (!rst && dut.pc != END_LOOP) begin
            cycles = cycles + 1;
            case (dut.inst[6:0])                // the opcode decides the instruction type
                7'b0110011: n_rtype  = n_rtype  + 1;    // add, sub, and, or
                7'b0010011: n_addi   = n_addi   + 1;    // addi
                7'b0000011: n_lw     = n_lw     + 1;    // lw
                7'b0100011: n_sw     = n_sw     + 1;    // sw
                7'b1100011: n_branch = n_branch + 1;    // beq, bne
                default:    n_other  = n_other  + 1;
            endcase
        end

    // ---- evaluation -------------------------------------------------------------------------
    // time needed per instruction type in ps (chapter 17)
    localparam real T_RTYPE = 600.0, T_LW = 800.0, T_SW = 700.0, T_BRANCH = 500.0;
    localparam real T_CLOCK = 800.0;            // single-cycle: the slowest instruction (lw) sets the clock

    // multi-cycle preview (chapter 32): steps of 200 ps per instruction type
    localparam integer S_RTYPE = 4, S_LW = 5, S_SW = 4, S_BRANCH = 3;
    localparam real    T_STEP  = 200.0;

    integer ic, mc_cycles;
    real    t_single, t_needed, t_multi;

    initial begin
        #12 rst = 0;
        wait (dut.pc == END_LOOP);
        @(negedge clk);

        ic = n_rtype + n_addi + n_lw + n_sw + n_branch + n_other;

        $display("instruction mix of the counter program:");
        $display("  R-type %2d   addi %2d   lw %2d   sw %2d   branch %2d   other %2d",
                 n_rtype, n_addi, n_lw, n_sw, n_branch, n_other);
        $display("  IC = %0d instructions in %0d clock cycles -> CPI = %.2f", ic, cycles, 1.0 * cycles / ic);
        $display("");

        // single-cycle CPU: every instruction takes one clock cycle of 800 ps
        t_single = ic * 1.0 * T_CLOCK;
        $display("single-cycle CPU:  %0d x 1 x %.0f ps = %.1f ns", ic, T_CLOCK, t_single / 1000.0);

        // what the instructions actually need
        t_needed = (n_rtype + n_addi) * T_RTYPE + n_lw * T_LW + n_sw * T_SW + n_branch * T_BRANCH;
        $display("actually needed:   %.0f ps per instruction on average -> %.0f %% of the time is waiting",
                 t_needed / ic, 100.0 * (1.0 - t_needed / t_single));

        // multi-cycle preview
        mc_cycles = (n_rtype + n_addi) * S_RTYPE + n_lw * S_LW + n_sw * S_SW + n_branch * S_BRANCH;
        t_multi   = mc_cycles * T_STEP;
        $display("multi-cycle CPU:   %0d x %.2f x %.0f ps = %.1f ns (%.2fx faster)",
                 ic, 1.0 * mc_cycles / ic, T_STEP, t_multi / 1000.0, t_single / t_multi);

        if (ic == 33 && cycles == 33 && n_other == 0)
            $display("PASSED");
        else
            $display("FAILED: expected 33 instructions in 33 cycles");
        $finish;
    end
endmodule
