`timescale 1ps / 1ps

/*
 * SoC Block Design testbench (core + caches + SmartConnect + MIG + MMIO + CLINT + UART)
 * - DUT : RV32IM54F8SPSoCTOP, the core, MMIO, CLINT and UART are on the Block Design
 * - DDR3 : ddr3_model.sv (Micron model used for the memory block simulation)
 * - A small program is written into the instruction memory instead of the firmware
 * - Checks
 *   result 0 : store, byte store and load through the data cache
 *   result 1 ~ 4 : three addresses of the same set, so dirty lines go to DDR3 and come back
 *   result 5 : code stored in DDR3 is fetched through the instruction cache
 *   result 6 : CLINT mtimecmp write and read
 *   result 7 : UART busy after a byte is sent, and the byte on the uart_tx pin
 *   result 8 ~ 9 : keyboard scancode and new data (values are forced on the TOP wires)
 *   VRAM write, keyboard acknowledge, timer interrupt to the core and to LED[1]
 *   no AXI request before the calibration is done, BRESP / RRESP are always OKAY
 */

`define CORE dut.block_design.design_1_i.RV32CoreWrapper_0.inst

module SoC_Block_Design_tb;

    localparam PROG_LEN = 100;

    reg clk100 = 1'b0;
    always #5000 clk100 = ~clk100;           // 100MHz
    reg resetn = 1'b0;                       // CPU_RESETN (active-low)
    initial begin #200000; resetn = 1'b1; end

    wire ps2_clk, ps2_data;
    pullup (ps2_clk);
    pullup (ps2_data);
    wire [2:0] hdmi_p, hdmi_n;
    wire hdmi_clk_p, hdmi_clk_n, uart_tx;
    wire [7:0] led;

    wire [14:0] ddr3_addr;
    wire [2:0]  ddr3_ba;
    wire        ddr3_cas_n, ddr3_ras_n, ddr3_we_n, ddr3_reset_n;
    wire [0:0]  ddr3_ck_n, ddr3_ck_p, ddr3_cke, ddr3_odt;
    wire [1:0]  ddr3_dm;
    wire [15:0] ddr3_dq;
    wire [1:0]  ddr3_dqs_n, ddr3_dqs_p;

    RV32IM54F8SPSoCTOP dut (
        .CLK100MHZ(clk100), .CPU_RESETN(resetn),
        .PS2_CLK(ps2_clk), .PS2_DATA(ps2_data),
        .HDMI_TX_P(hdmi_p), .HDMI_TX_N(hdmi_n),
        .HDMI_TX_CLK_P(hdmi_clk_p), .HDMI_TX_CLK_N(hdmi_clk_n),
        .uart_tx(uart_tx), .LED(led),
        .ddr3_sdram_addr(ddr3_addr), .ddr3_sdram_ba(ddr3_ba),
        .ddr3_sdram_cas_n(ddr3_cas_n), .ddr3_sdram_ck_n(ddr3_ck_n),
        .ddr3_sdram_ck_p(ddr3_ck_p), .ddr3_sdram_cke(ddr3_cke),
        .ddr3_sdram_dm(ddr3_dm), .ddr3_sdram_dq(ddr3_dq),
        .ddr3_sdram_dqs_n(ddr3_dqs_n), .ddr3_sdram_dqs_p(ddr3_dqs_p),
        .ddr3_sdram_odt(ddr3_odt), .ddr3_sdram_ras_n(ddr3_ras_n),
        .ddr3_sdram_reset_n(ddr3_reset_n), .ddr3_sdram_we_n(ddr3_we_n)
    );

    // CS# is tied to GND on the board
    ddr3_model u_ddr3 (
        .rst_n(ddr3_reset_n), .ck(ddr3_ck_p), .ck_n(ddr3_ck_n), .cke(ddr3_cke),
        .cs_n(1'b0), .ras_n(ddr3_ras_n), .cas_n(ddr3_cas_n), .we_n(ddr3_we_n),
        .dm_tdqs(ddr3_dm), .ba(ddr3_ba), .addr(ddr3_addr), .dq(ddr3_dq),
        .dqs(ddr3_dqs_p), .dqs_n(ddr3_dqs_n), .tdqs_n(), .odt(ddr3_odt)
    );

    // Test program
    reg [31:0] prog [0:PROG_LEN-1];
    integer i;
    initial begin
        prog[0] = 32'h800002b7; // li   x5, 0x80000000
        prog[1] = 32'h10000337; // li   x6, 0x10000000
        prog[2] = 32'h000043b7; // li   x7, 0x00004000
        prog[3] = 32'h007285b3; // add  x11, x5, x7       // 0x80004000
        prog[4] = 32'h00758633; // add  x12, x11, x7      // 0x80008000
        prog[5] = 32'h11223ab7; // li   x21, 0x11223344
        prog[6] = 32'h344a8a93;
        prog[7] = 32'h55667b37; // li   x22, 0x55667788
        prog[8] = 32'h788b0b13;
        prog[9] = 32'hcafe0bb7; // li   x23, 0xcafe0002
        prog[10] = 32'h002b8b93;
        prog[11] = 32'hcafe0c37; // li   x24, 0xcafe0003
        prog[12] = 32'h003c0c13;
        prog[13] = 32'h0ab00c93; // li   x25, 0xAB
        prog[14] = 32'h0152a023; // sw   x21, 0(x5)        // miss: line fill from DDR3
        prog[15] = 32'h0162ae23; // sw   x22, 28(x5)       // last word of the line
        prog[16] = 32'h019280a3; // sb   x25, 1(x5)        // byte write
        prog[17] = 32'h0002a683; // lw   x13, 0(x5)        // hit
        prog[18] = 32'h00d32023; // sw   x13, 0(x6)      // result 0
        prog[19] = 32'h0175a023; // sw   x23, 0(x11)       // same set, way 2
        prog[20] = 32'h01862023; // sw   x24, 0(x12)       // same set: 0x80000000 line is written back
        prog[21] = 32'h0002a683; // lw   x13, 0(x5)        // comes back from DDR3
        prog[22] = 32'h00d32223; // sw   x13, 4(x6)      // result 1
        prog[23] = 32'h01c2a683; // lw   x13, 28(x5)
        prog[24] = 32'h00d32423; // sw   x13, 8(x6)      // result 2
        prog[25] = 32'h0005a683; // lw   x13, 0(x11)
        prog[26] = 32'h00d32623; // sw   x13, 12(x6)      // result 3
        prog[27] = 32'h00062683; // lw   x13, 0(x12)
        prog[28] = 32'h00d32823; // sw   x13, 16(x6)      // result 4
        prog[29] = 32'h80010737; // li   x14, 0x80010100
        prog[30] = 32'h10070713;
        prog[31] = 32'h055007b7; // li   x15, 0x05500513
        prog[32] = 32'h51378793;
        prog[33] = 32'h00008837; // li   x16, 0x00008067
        prog[34] = 32'h06780813;
        prog[35] = 32'h01300893; // li   x17, 0x13          // nop
        prog[36] = 32'h00f72023; // sw   x15, 0(x14)       // DDR3 code: li x10, 0x55
        prog[37] = 32'h01072223; // sw   x16, 4(x14)       // DDR3 code: ret
        prog[38] = 32'h01172423; // sw   x17, 8(x14)
        prog[39] = 32'h01172623; // sw   x17, 12(x14)
        prog[40] = 32'h01172823; // sw   x17, 16(x14)
        prog[41] = 32'h01172a23; // sw   x17, 20(x14)
        prog[42] = 32'h01172c23; // sw   x17, 24(x14)
        prog[43] = 32'h01172e23; // sw   x17, 28(x14)
        prog[44] = 32'h03172023; // sw   x17, 32(x14)
        prog[45] = 32'h03172223; // sw   x17, 36(x14)
        prog[46] = 32'h03172423; // sw   x17, 40(x14)
        prog[47] = 32'h03172623; // sw   x17, 44(x14)
        prog[48] = 32'h03172823; // sw   x17, 48(x14)
        prog[49] = 32'h03172a23; // sw   x17, 52(x14)
        prog[50] = 32'h03172c23; // sw   x17, 56(x14)
        prog[51] = 32'h03172e23; // sw   x17, 60(x14)
        prog[52] = 32'h05172023; // sw   x17, 64(x14)
        prog[53] = 32'h05172223; // sw   x17, 68(x14)
        prog[54] = 32'h05172423; // sw   x17, 72(x14)
        prog[55] = 32'h05172623; // sw   x17, 76(x14)
        prog[56] = 32'h05172823; // sw   x17, 80(x14)
        prog[57] = 32'h05172a23; // sw   x17, 84(x14)
        prog[58] = 32'h05172c23; // sw   x17, 88(x14)
        prog[59] = 32'h05172e23; // sw   x17, 92(x14)
        prog[60] = 32'h00770933; // add  x18, x14, x7
        prog[61] = 32'h007909b3; // add  x19, x18, x7
        prog[62] = 32'h00092023; // sw   x0, 0(x18)        // push the code lines out to DDR3
        prog[63] = 32'h02092023; // sw   x0, 32(x18)        // push the code lines out to DDR3
        prog[64] = 32'h04092023; // sw   x0, 64(x18)        // push the code lines out to DDR3
        prog[65] = 32'h0009a023; // sw   x0, 0(x19)        // push the code lines out to DDR3
        prog[66] = 32'h0209a023; // sw   x0, 32(x19)        // push the code lines out to DDR3
        prog[67] = 32'h0409a023; // sw   x0, 64(x19)        // push the code lines out to DDR3
        prog[68] = 32'h00000513; // li   x10, 0
        prog[69] = 32'h000700e7; // jalr x1, 0(x14)        // run from DDR3 through the I-cache
        prog[70] = 32'h00a32a23; // sw   x10, 20(x6)       // result 5
        prog[71] = 32'h10010d37; // lui  x26, 0x10010      // UART
        prog[72] = 32'h10020db7; // lui  x27, 0x10020      // VRAM
        prog[73] = 32'h10030e37; // lui  x28, 0x10030      // keyboard
        prog[74] = 32'h02000eb7; // lui  x29, 0x02000      // CLINT
        prog[75] = 32'h015ea423; // sw   x21, 8(x29)       // mtimecmp low
        prog[76] = 32'h008ea683; // lw   x13, 8(x29)
        prog[77] = 32'h00d32c23; // sw   x13, 24(x6)       // result 6
        prog[78] = 32'h04b00f13; // li   x30, 0x4B         // 'K'
        prog[79] = 32'h01ed2023; // sw   x30, 0(x26)       // send over UART
        prog[80] = 32'h00000013; // nop                   // tx_busy rises two clocks after the store
        prog[81] = 32'h00000013; // nop
        prog[82] = 32'h00000013; // nop
        prog[83] = 32'h004d2683; // lw   x13, 4(x26)       // busy
        prog[84] = 32'h00d32e23; // sw   x13, 28(x6)       // result 7
        prog[85] = 32'h04100f93; // li   x31, 0x41         // 'A'
        prog[86] = 32'h01fda223; // sw   x31, 4(x27)       // VRAM[4]
        prog[87] = 32'h000e2683; // lw   x13, 0(x28)       // scancode
        prog[88] = 32'h02d32023; // sw   x13, 32(x6)       // result 8
        prog[89] = 32'h004e2683; // lw   x13, 4(x28)       // new data
        prog[90] = 32'h02d32223; // sw   x13, 36(x6)       // result 9
        prog[91] = 32'h000e2223; // sw   x0, 4(x28)        // keyboard acknowledge
        prog[92] = 32'h004d2683; // lw   x13, 4(x26)       // wait until UART is idle
        prog[93] = 32'hfe069ee3; // bne  x13, x0, -4
        prog[94] = 32'h000ea623; // sw   x0, 12(x29)       // mtimecmp = 0 : timer interrupt pending
        prog[95] = 32'h000ea423; // sw   x0, 8(x29)
        prog[96] = 32'h00006a37; // li   x20, 0x0000600d
        prog[97] = 32'h00da0a13;
        prog[98] = 32'h07432e23; // sw   x20, 124(x6)      // done
        prog[99] = 32'h0000006f; // j    .
        #1000; // after $readmemh in InstructionMemory, the CPU is still in reset
        for (i = 0; i < 8192; i = i + 1)
            `CORE.cpu.instruction_memory.data[i] = (i < PROG_LEN) ? prog[i] : 32'h00000013;
    end

    // Result check
    reg [31:0] expected [0:9];
    initial begin
        expected[0] = 32'h1122AB44;
        expected[1] = 32'h1122AB44;
        expected[2] = 32'h55667788;
        expected[3] = 32'hCAFE0002;
        expected[4] = 32'hCAFE0003;
        expected[5] = 32'h00000055;
        expected[6] = 32'h11223344;
        expected[7] = 32'h00000001;
        expected[8] = 32'h0000001C;
        expected[9] = 32'h00000001;
    end

    integer errors = 0;
    reg [9:0] seen = 10'd0;
    integer n_dc_ar = 0, n_dc_aw = 0, n_ic_ar = 0;
    integer dc_wait = 0, ic_wait = 0, dc_latency = -1, ic_latency = -1;
    reg dc_timing = 1'b0, ic_timing = 1'b0;
    integer idx;

    always @(posedge dut.memory_ready)
        $display("[%0d ns] DDR3 calibration done, CPU reset released", $time / 1000);

    always @(posedge dut.sys_clk) begin
        // the caches must not send a request before the calibration is done
        if (dut.memory_ready !== 1'b1 &&
            (`CORE.data_cache_m_axi_arvalid === 1'b1 || `CORE.data_cache_m_axi_awvalid === 1'b1 || `CORE.instruction_cache_m_axi_arvalid === 1'b1)) begin
            $display("[%0d ns] FAIL AXI request before calibration", $time / 1000);
            errors = errors + 1;
        end

        if (dut.memory_ready === 1'b1) begin
            if (`CORE.data_cache_m_axi_bvalid && `CORE.data_cache_m_axi_bready && `CORE.data_cache_m_axi_bresp !== 2'b00) begin
                $display("[%0d ns] FAIL S01 BRESP = %b", $time / 1000, `CORE.data_cache_m_axi_bresp);
                errors = errors + 1;
            end
            if (`CORE.data_cache_m_axi_rvalid && `CORE.data_cache_m_axi_rready && `CORE.data_cache_m_axi_rresp !== 2'b00) begin
                $display("[%0d ns] FAIL S01 RRESP = %b", $time / 1000, `CORE.data_cache_m_axi_rresp);
                errors = errors + 1;
            end
            if (`CORE.instruction_cache_m_axi_rvalid && `CORE.instruction_cache_m_axi_rready && `CORE.instruction_cache_m_axi_rresp !== 2'b00) begin
                $display("[%0d ns] FAIL S00 RRESP = %b", $time / 1000, `CORE.instruction_cache_m_axi_rresp);
                errors = errors + 1;
            end

            // read latency : AR handshake to the first RVALID
            if (dc_timing) begin
                dc_wait = dc_wait + 1;
                if (`CORE.data_cache_m_axi_rvalid) begin
                    dc_timing = 1'b0;
                    if (dc_latency < 0) dc_latency = dc_wait;
                end
            end
            if (ic_timing) begin
                ic_wait = ic_wait + 1;
                if (`CORE.instruction_cache_m_axi_rvalid) begin
                    ic_timing = 1'b0;
                    if (ic_latency < 0) ic_latency = ic_wait;
                end
            end
            if (`CORE.data_cache_m_axi_arvalid && `CORE.data_cache_m_axi_arready) begin
                n_dc_ar = n_dc_ar + 1; dc_timing = 1'b1; dc_wait = 0;
            end
            if (`CORE.instruction_cache_m_axi_arvalid && `CORE.instruction_cache_m_axi_arready) begin
                n_ic_ar = n_ic_ar + 1; ic_timing = 1'b1; ic_wait = 0;
            end
            if (`CORE.data_cache_m_axi_awvalid && `CORE.data_cache_m_axi_awready) n_dc_aw = n_dc_aw + 1;
        end

        // results are stored to 0x1000_00xx by the program
        if (`CORE.MMIO_data_memory_write_enable === 1'b1 && `CORE.MMIO_data_memory_address[31:8] === 24'h100000) begin
            idx = `CORE.MMIO_data_memory_address[7:2];
            if (idx < 10 && !seen[idx]) begin
                seen[idx] = 1'b1;
                if (`CORE.MMIO_data_memory_write_data === expected[idx])
                    $display("[%0d ns] OK   result %0d = %h", $time / 1000, idx, `CORE.MMIO_data_memory_write_data);
                else begin
                    $display("[%0d ns] FAIL result %0d = %h (expected %h)", $time / 1000, idx,
                             `CORE.MMIO_data_memory_write_data, expected[idx]);
                    errors = errors + 1;
                end
            end
            else if (idx == 31) finish_test;
        end
    end

    // Keyboard : the PS/2 input is held for 200ms after reset, so the FIFO output is forced
    integer n_kb_ack = 0;
    initial begin
        force dut.kb_scancode_sys = 8'h1C;
        force dut.kb_new_data = 1'b1;
    end
    always @(posedge dut.sys_clk)
        if (dut.kb_ack === 1'b1) n_kb_ack = n_kb_ack + 1;

    // UART : 115200 baud, 868 clocks per bit
    reg [7:0] uart_byte = 8'h00;
    integer n_uart = 0;
    integer bit_index;
    always @(negedge uart_tx) begin
        if (dut.memory_ready === 1'b1) begin
            #4340000; // middle of the start bit
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                #8680000;
                uart_byte[bit_index] = uart_tx;
            end
            n_uart = n_uart + 1;
            $display("[%0d ns] UART byte = %h", $time / 1000, uart_byte);
        end
    end

    task check;
        input ok;
        input [8*16-1:0] name;
        begin
            if (ok) $display("[%0d ns] OK   %0s", $time / 1000, name);
            else begin
                $display("[%0d ns] FAIL %0s", $time / 1000, name);
                errors = errors + 1;
            end
        end
    endtask

    task finish_test;
        begin
            $display("Data cache reads = %0d, write-backs = %0d, Instruction cache reads = %0d", n_dc_ar, n_dc_aw, n_ic_ar);
            $display("First read latency : S01 = %0d cycles, S00 = %0d cycles", dc_latency, ic_latency);
            check(n_uart == 1 && uart_byte === 8'h4B, "UART TX");
            check(dut.vram_inst.mem[4] === 8'h41 && dut.vram_inst.mem[5] === 8'h20, "VRAM write");
            check(n_kb_ack == 1, "KB acknowledge");
            check(`CORE.timer_interrupt_pending === 1'b1 && led[1] === 1'b1, "timer interrupt");
            if (seen !== 10'h3ff || n_dc_ar == 0 || n_dc_aw == 0 || n_ic_ar == 0) begin
                $display("FAIL not every item was checked (seen = %b)", seen);
                errors = errors + 1;
            end
            if (errors == 0) $display("==== TEST PASSED ====");
            else             $display("==== TEST FAILED : %0d errors ====", errors);
            $finish;
        end
    endtask

    // calibration takes about 110us, the program about 20us, UART about 90us
    initial begin
        #400000000;
        $display("==== TEST FAILED : timeout at 400us (memory_ready = %b, seen = %b, pc = %h) ====",
                 dut.memory_ready, seen, `CORE.cpu.pc);
        $finish;
    end

endmodule
