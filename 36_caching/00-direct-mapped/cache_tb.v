`timescale 1ns / 1ps

// Testbench for the direct-mapped cache (chapter 36): reads a sequence of addresses and
// prints for every access how the address is split (tag, index, word), whether it was a
// hit or a miss, and how many cycles it took. Every word in main memory contains its own
// address, so the data can be checked.
//
// The sequence shows the three typical cases:
//   - spatial locality: 0x00 misses, 0x04, 0x08, 0x0C come along with the same line
//   - temporal locality: 0x00 again - hit
//   - conflict: 0x80 has the same index as 0x00 (line 0) but another tag - they push each
//     other out, although the other 7 lines are almost empty
module cache_tb;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    localparam LATENCY = 10;

    reg  [31:0]  addr = 0;
    reg          req  = 0;
    wire [31:0]  data;
    wire         ready, hit;
    wire         mem_req, mem_valid;
    wire [31:0]  mem_addr;
    wire [127:0] mem_line;

    cache c (.clk(clk), .rst(rst), .addr(addr), .req(req), .data(data), .ready(ready), .hit(hit),
             .mem_req(mem_req), .mem_addr(mem_addr), .mem_valid(mem_valid), .mem_line(mem_line));

    main_mem #(.LATENCY(LATENCY)) mm (.clk(clk), .rst(rst), .req(mem_req), .addr(mem_addr),
                                      .valid(mem_valid), .line(mem_line));

    integer hits = 0, misses = 0, total_cycles = 0, errors = 0;

    // one read access: wait until the cache delivers, count the cycles
    task read(input [31:0] a);
        integer cycles;
        reg was_hit;
        begin
            addr = a; req = 1; cycles = 1;
            #1;                                    // let the combinational logic settle
            was_hit = hit;
            while (!ready) begin
                @(posedge clk); #1;
                cycles = cycles + 1;
            end
            if (data !== a) begin
                errors = errors + 1;
                $display("ERROR: read 0x%02h returned 0x%08h", a[7:0], data);
            end
            $display("0x%02h   tag %0d  index %0d  word %0d   %s %3d cycle%s   data 0x%02h",
                     a[7:0], a[31:7], a[6:4], a[3:2], was_hit ? "hit " : "MISS", cycles,
                     cycles == 1 ? " " : "s", data[7:0]);
            if (was_hit) hits = hits + 1; else misses = misses + 1;
            total_cycles = total_cycles + cycles;
            @(posedge clk); #1;                     // next access in the next cycle
        end
    endtask

    initial begin
        $dumpfile("cache.vcd");
        $dumpvars(0, cache_tb);
        #12 rst = 0;
        @(posedge clk); #1;

        read(32'h00); read(32'h04); read(32'h08); read(32'h0C);   // one line: 1 miss, 3 hits
        read(32'h00);                                            // temporal locality
        read(32'h10); read(32'h14);                              // next line
        read(32'h80);                                            // same index as 0x00: conflict
        read(32'h00);                                            // ... and back: conflict again
        read(32'h84); read(32'h04);                              // ping-pong
        read(32'h14);                                            // line 1 was not touched

        $display("");
        $display("%0d hits, %0d misses, hit rate %.0f %%", hits, misses, 100.0 * hits / (hits + misses));
        $display("average access time: %0d cycles / %0d accesses = %.2f cycles", total_cycles, hits + misses,
                 1.0 * total_cycles / (hits + misses));
        $display("  (hit: 1 cycle; miss: 1 + 1 + %0d latency + 1 = %0d cycles - detect the miss, send the",
                 LATENCY, LATENCY + 3);
        $display("   request, wait for the memory, take over the line)");
        if (errors == 0 && hits == 6 && misses == 6)
            $display("PASSED");
        else
            $display("FAILED: %0d errors, %0d hits, %0d misses", errors, hits, misses);
        $finish;
    end
endmodule
