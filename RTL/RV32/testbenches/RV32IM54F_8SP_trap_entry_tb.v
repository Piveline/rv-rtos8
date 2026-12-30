`timescale 1ns / 1ps

// Trap-entry PC testbench: "timer interrupt, then ecall".
//
// The trap FSM must redirect the pc only once mtvec has been read from the CSR file. If it
// redirects one state too early (goto_mtvec in READ_MTVEC), the pc takes the value of the previous
// CSR read for one cycle, which is the old mcause. After a timer interrupt that is 0x8000_0007,
// a DDR address: the I-Cache starts a refill that never completes when no DDR is connected.
//
// Program: enable the timer interrupt, nops, ecall #1, nops, ecall #2, store DONE.
// The IRQ is raised after N cycles, one run each. N = 24..53 moves the interrupted instruction from
// 0x28 to 0x9c, the one right before ecall #1; from N = 54 ecall #1 traps first. The timer trap is
// thus always the first trap, and the old mcause is 0 (timer), 0x8000_0007 (ecall #1), 0xb (ecall #2).
//
// Checks per run:
//   1. pc : after a trap sequence starts, the first non-sequential pc is mtvec (all three traps)
//   2. pc : never leaves the program image
//   3. I$ : never requests a refill (the program runs from ROM)
//   4. the program finishes, with mcause / mepc correct for each trap
// The I-Cache AXI inputs are tied to 0 as in 54F8SP_SoC_TOP, so a bad fetch also hangs the run.
//
// Run from RTL/RV32:
//   iverilog -o trap_entry.vvp modules/RV32IM54F_8SP.v testbenches/RV32IM54F_8SP_trap_entry_tb.v
//   vvp -n trap_entry.vvp

module RV32IM54F_8SP_trap_entry_tb;
    parameter XLEN = 32;
    parameter N_MIN = 24;
    parameter N_MAX = 53;

    localparam [31:0] HALT        = 32'h0000_006F;
    localparam [31:0] NOP         = 32'h0000_0013;
    localparam [31:0] ECALL       = 32'h0000_0073;
    localparam [31:0] MTVEC       = 32'h0000_0100;
    localparam [31:0] ECALL1_PC   = 32'h0000_00A0;
    localparam [31:0] ECALL2_PC   = 32'h0000_00B4;
    localparam [31:0] IMAGE_END   = 32'h0000_0200; // handler end + room for sequential prefetch
    localparam [31:0] DONE_ADDR   = 32'h1001_0000;
    localparam [31:0] ACK_ADDR    = 32'h1001_000C;
    localparam [31:0] MCAUSE_ADDR = 32'h1001_0010;
    localparam [31:0] MEPC_ADDR   = 32'h1001_0014;
    localparam integer MAX_CYCLES = 1000;

    // same encoding as modules/headers/trap.vh
    localparam [3:0] ST_ECALL = 4'b0010;
    localparam [3:0] ST_TIMER = 4'b1000;

    reg clk;
    reg reset;
    reg irq;

    wire [31:0] retire_instruction;
    wire [XLEN-1:0] mmio_wdata;
    wire [XLEN-1:0] mmio_addr;
    wire mmio_we;
    wire icache_arvalid;

    RV32IM54F8SP #(.XLEN(XLEN)) dut (
        .clk(clk),
        .clk_enable(1'b1),
        .reset(reset),
        .UART_busy(1'b0),
        .timer_interrupt_pending(irq),
        .MMIO_read_data({XLEN{1'b0}}),
        .data_cache_m_axi_awready(1'b0),
        .data_cache_m_axi_wready(1'b0),
        .data_cache_m_axi_bresp(2'b00),
        .data_cache_m_axi_bvalid(1'b0),
        .data_cache_m_axi_arready(1'b0),
        .data_cache_m_axi_rdata(64'h0),
        .data_cache_m_axi_rresp(2'b00),
        .data_cache_m_axi_rlast(1'b0),
        .data_cache_m_axi_rvalid(1'b0),
        .instruction_cache_m_axi_arready(1'b0),
        .instruction_cache_m_axi_rdata(64'h0),
        .instruction_cache_m_axi_rresp(2'b00),
        .instruction_cache_m_axi_rlast(1'b0),
        .instruction_cache_m_axi_rvalid(1'b0),
        .instruction_cache_m_axi_arvalid(icache_arvalid),
        .retire_instruction(retire_instruction),
        .MMIO_data_memory_write_data(mmio_wdata),
        .MMIO_data_memory_address(mmio_addr),
        .MMIO_data_memory_write_enable(mmio_we)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    integer i, n, k;
    integer n_irq;
    integer ccount;
    integer errors;                 // errors in the current run
    integer pass_count, fail_count;
    integer entry_count;            // trap entries whose first jump was mtvec
    integer mcause_count, mepc_count;
    reg irq_fired;
    reg done;
    reg entering;                   // trap sequence started, first jump not seen yet
    reg prev_idle;
    reg [31:0] prev_pc;
    reg prev_we;
    reg [31:0] prev_addr;
    reg [31:0] seen_mcause [0:3];
    reg [31:0] seen_mepc [0:3];

    // Timer model and handler records. The core may hold one store in MEM for two cycles, so only
    // the first cycle of a store is recorded.
    wire mmio_store = mmio_we && !(prev_we && mmio_addr == prev_addr);

    always @(posedge clk) begin
        if (reset) begin
            ccount <= 0;
            irq <= 1'b0;
            irq_fired <= 1'b0;
            done <= 1'b0;
            mcause_count <= 0;
            mepc_count <= 0;
            prev_we <= 1'b0;
            prev_addr <= 32'h0;
        end else begin
            prev_we <= mmio_we;
            prev_addr <= mmio_addr;
            ccount <= ccount + 1;
            if (!irq_fired && ccount >= n_irq) begin
                irq <= 1'b1;
                irq_fired <= 1'b1;
            end
            if (mmio_store) begin
                case (mmio_addr)
                    DONE_ADDR: done <= 1'b1;
                    ACK_ADDR:  irq <= 1'b0;
                    MCAUSE_ADDR: begin
                        if (mcause_count < 4) seen_mcause[mcause_count] <= mmio_wdata;
                        mcause_count <= mcause_count + 1;
                    end
                    MEPC_ADDR: begin
                        if (mepc_count < 4) seen_mepc[mepc_count] <= mmio_wdata;
                        mepc_count <= mepc_count + 1;
                    end
                    default: ;
                endcase
            end
        end
    end

    // PC monitor, sampled in the middle of the cycle
    always @(negedge clk) begin
        if (reset) begin
            entering = 1'b0;
            prev_idle = 1'b1;
            prev_pc = 32'h0;
            entry_count = 0;
        end else begin
            if (prev_idle && !dut.trap_idle &&
                (dut.trap_controller.latched_trap_status == ST_ECALL ||
                 dut.trap_controller.latched_trap_status == ST_TIMER))
                entering = 1'b1;

            if (dut.pc !== prev_pc && dut.pc !== prev_pc + 32'd4 && entering) begin
                entering = 1'b0;
                if (dut.pc === MTVEC)
                    entry_count = entry_count + 1;
                else
                    fail_pc("trap entry jumped to a pc that is not mtvec");
            end
            else if (dut.pc !== prev_pc && !(dut.pc < IMAGE_END))
                fail_pc("pc left the program image");

            if (icache_arvalid !== 1'b0 && errors < 4) begin
                errors = errors + 1;
                $display("[FAIL] N=%0d t=%0t: I-Cache refill request while running from ROM", n, $time);
            end
            prev_pc = dut.pc;
            prev_idle = dut.trap_idle;
        end
    end

    task fail_pc;
        input [8*48-1:0] what;
        begin
            errors = errors + 1;
            $display("[FAIL] N=%0d t=%0t: %0s: pc=%h (mtvec=%h, previous pc=%h)",
                     n, $time, what, dut.pc, MTVEC, prev_pc);
        end
    endtask

    task check;
        input ok;
        input [8*40-1:0] what;
        begin
            if (ok !== 1'b1) begin
                errors = errors + 1;
                $display("[FAIL] N=%0d: %0s", n, what);
            end
        end
    endtask

    task load_program;
        begin
            for (i = 0; i < 1024; i = i + 1)
                dut.instruction_memory.data[i] = HALT;
            dut.instruction_memory.data[0] = 32'h10010fb7;   // 0000: lui  x31,0x10010
            dut.instruction_memory.data[1] = 32'h10000293;   // 0004: li   x5,0x100
            dut.instruction_memory.data[2] = 32'h30529073;   // 0008: csrw mtvec,x5
            dut.instruction_memory.data[3] = 32'h08000313;   // 000c: li   x6,0x80
            dut.instruction_memory.data[4] = 32'h30431073;   // 0010: csrw mie,x6     (MTIE)
            dut.instruction_memory.data[5] = 32'h00800313;   // 0014: li   x6,8
            dut.instruction_memory.data[6] = 32'h30031073;   // 0018: csrw mstatus,x6 (MIE)
            for (i = 7; i < 48; i = i + 1)
                dut.instruction_memory.data[i] = NOP;        // 001c..00bc: nop
            dut.instruction_memory.data[ECALL1_PC / 4] = ECALL; // 00a0
            dut.instruction_memory.data[ECALL2_PC / 4] = ECALL; // 00b4
            dut.instruction_memory.data[48] = 32'h000fa023;  // 00c0: sw   x0,0(x31)  (DONE)
            dut.instruction_memory.data[49] = HALT;          // 00c4: j    .
            // handler
            dut.instruction_memory.data[64] = 32'h34202af3;  // 0100: csrr x21,mcause
            dut.instruction_memory.data[65] = 32'h34102b73;  // 0104: csrr x22,mepc
            dut.instruction_memory.data[66] = 32'h015fa823;  // 0108: sw   x21,16(x31)
            dut.instruction_memory.data[67] = 32'h016faa23;  // 010c: sw   x22,20(x31)
            dut.instruction_memory.data[68] = 32'h000ac863;  // 0110: bltz x21,0x120
            dut.instruction_memory.data[69] = 32'h004b0b13;  // 0114: addi x22,x22,4
            dut.instruction_memory.data[70] = 32'h341b1073;  // 0118: csrw mepc,x22
            dut.instruction_memory.data[71] = 32'h30200073;  // 011c: mret
            dut.instruction_memory.data[72] = 32'h000fa623;  // 0120: sw   x0,12(x31) (TB drops the IRQ)
            dut.instruction_memory.data[73] = 32'h30200073;  // 0124: mret
        end
    endtask

    initial begin
        reset = 1'b1;
        n_irq = 1 << 30;
        errors = 0;
        pass_count = 0;
        fail_count = 0;
        #1;
        load_program;
        for (n = N_MIN; n <= N_MAX; n = n + 1) begin
            reset = 1'b1;
            n_irq = n;
            for (i = 0; i < 32; i = i + 1)
                dut.register_file.registers[i] = {XLEN{1'b0}};
            repeat (5) @(posedge clk);
            errors = 0;
            #1 reset = 1'b0;
            k = 0;
            while (!done && k < MAX_CYCLES) begin
                @(posedge clk);
                k = k + 1;
            end
            repeat (20) @(posedge clk);
            #1;
            check(done, "program did not finish (hang)");
            if (done) begin
                check(entry_count == 3, "expected 3 trap entries through mtvec");
                check(mcause_count == 3 && mepc_count == 3, "expected 3 handler runs");
                check(seen_mcause[0] === 32'h8000_0007, "trap 1: mcause is not the timer");
                check(seen_mepc[0] >= 32'h1c && seen_mepc[0] <= ECALL1_PC &&
                      seen_mepc[0][1:0] === 2'b00, "trap 1: mepc outside 0x1c..0xa0");
                check(seen_mcause[1] === 32'hb && seen_mepc[1] === ECALL1_PC, "trap 2: not ecall #1");
                check(seen_mcause[2] === 32'hb && seen_mepc[2] === ECALL2_PC, "trap 3: not ecall #2");
            end
            $display("R n=%0d done=%0d traps=%0d timer_mepc=%h errors=%0d",
                     n, done, mcause_count, seen_mepc[0], errors);
            if (errors == 0) pass_count = pass_count + 1;
            else fail_count = fail_count + 1;
        end
        $display("============================================");
        $display(" Trap entry runs: PASS: %0d  FAIL: %0d", pass_count, fail_count);
        $display("============================================");
        if (fail_count != 0)
            $fatal(1, "RV32IM54F_8SP_trap_entry_tb: %0d run(s) failed", fail_count);
        $finish;
    end

endmodule
