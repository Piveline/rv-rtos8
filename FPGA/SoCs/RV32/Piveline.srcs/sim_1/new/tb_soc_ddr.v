`timescale 1ps / 1ps
//=============================================================================
// tb_soc_ddr : 코어 + 캐시 + 메모리 블록 통합 확인용 짧은 테스트벤치 (Vivado xsim)
//  - DUT   : RV32IM54F8SPSoCTOP (코어, I/D-cache, design_1_wrapper 포함)
//  - 메모리: ddr3_model.sv (메모리 블록 검증 때 쓴 Micron DDR3 모델)
//  - 펌웨어 대신 아래 작은 프로그램을 명령어 BRAM에 직접 넣는다
// 검사 항목
//  0) D-cache 미스 후 쓰기/바이트 쓰기/읽기
//  1~4) 같은 set의 주소 3개로 라인을 밀어낸 뒤 DDR3에서 다시 읽기 (write-back + refill)
//  5) DDR3에 써 둔 명령어를 I-cache로 가져와 실행 (S00)
//  그 외) 보정 전에는 AXI 요청이 없는가, BRESP/RRESP가 모두 OKAY인가
//=============================================================================
module tb_soc_ddr;

    localparam PROG_LEN = 75;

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

    // 보드에서 CS#는 GND에 묶여 있어 cs_n = 0
    ddr3_model u_ddr3 (
        .rst_n(ddr3_reset_n), .ck(ddr3_ck_p), .ck_n(ddr3_ck_n), .cke(ddr3_cke),
        .cs_n(1'b0), .ras_n(ddr3_ras_n), .cas_n(ddr3_cas_n), .we_n(ddr3_we_n),
        .dm_tdqs(ddr3_dm), .ba(ddr3_ba), .addr(ddr3_addr), .dq(ddr3_dq),
        .dqs(ddr3_dqs_p), .dqs_n(ddr3_dqs_n), .tdqs_n(), .odt(ddr3_odt)
    );

    // ---------------- 테스트 프로그램 ----------------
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
        prog[71] = 32'h00006a37; // li   x20, 0x0000600d
        prog[72] = 32'h00da0a13;
        prog[73] = 32'h07432e23; // sw   x20, 124(x6)      // done
        prog[74] = 32'h0000006f; // j    .
        #1000; // Instruction_Memory의 $readmemh가 끝난 뒤 덮어쓴다 (CPU는 아직 리셋 상태)
        for (i = 0; i < 8192; i = i + 1)
            dut.cpu.instruction_memory.data[i] = (i < PROG_LEN) ? prog[i] : 32'h00000013;
    end

    // ---------------- 결과 확인 ----------------
    reg [31:0] expected [0:5];
    initial begin
        expected[0] = 32'h1122AB44;
        expected[1] = 32'h1122AB44;
        expected[2] = 32'h55667788;
        expected[3] = 32'hCAFE0002;
        expected[4] = 32'hCAFE0003;
        expected[5] = 32'h00000055;
    end

    integer errors = 0;
    reg [5:0] seen = 6'd0;
    integer n_dc_ar = 0, n_dc_aw = 0, n_ic_ar = 0;
    integer dc_wait = 0, ic_wait = 0, dc_latency = -1, ic_latency = -1;
    reg dc_timing = 1'b0, ic_timing = 1'b0;
    integer idx;

    always @(posedge dut.memory_ready)
        $display("[%0d ns] DDR3 보정 완료, CPU 리셋 해제", $time / 1000);

    always @(posedge dut.sys_clk) begin
        // 보정 전에는 캐시가 요청을 내면 안 된다
        if (dut.memory_ready !== 1'b1 &&
            (dut.dc_arvalid === 1'b1 || dut.dc_awvalid === 1'b1 || dut.ic_arvalid === 1'b1)) begin
            $display("[%0d ns] FAIL 보정 전에 AXI 요청 발생", $time / 1000);
            errors = errors + 1;
        end

        if (dut.memory_ready === 1'b1) begin
            if (dut.dc_bvalid && dut.dc_bready && dut.dc_bresp !== 2'b00) begin
                $display("[%0d ns] FAIL S01 BRESP = %b", $time / 1000, dut.dc_bresp);
                errors = errors + 1;
            end
            if (dut.dc_rvalid && dut.dc_rready && dut.dc_rresp !== 2'b00) begin
                $display("[%0d ns] FAIL S01 RRESP = %b", $time / 1000, dut.dc_rresp);
                errors = errors + 1;
            end
            if (dut.ic_rvalid && dut.ic_rready && dut.ic_rresp !== 2'b00) begin
                $display("[%0d ns] FAIL S00 RRESP = %b", $time / 1000, dut.ic_rresp);
                errors = errors + 1;
            end

            // 읽기 지연: AR 접수부터 첫 RVALID까지
            if (dc_timing) begin
                dc_wait = dc_wait + 1;
                if (dut.dc_rvalid) begin
                    dc_timing = 1'b0;
                    if (dc_latency < 0) dc_latency = dc_wait;
                end
            end
            if (ic_timing) begin
                ic_wait = ic_wait + 1;
                if (dut.ic_rvalid) begin
                    ic_timing = 1'b0;
                    if (ic_latency < 0) ic_latency = ic_wait;
                end
            end
            if (dut.dc_arvalid && dut.dc_arready) begin
                n_dc_ar = n_dc_ar + 1; dc_timing = 1'b1; dc_wait = 0;
            end
            if (dut.ic_arvalid && dut.ic_arready) begin
                n_ic_ar = n_ic_ar + 1; ic_timing = 1'b1; ic_wait = 0;
            end
            if (dut.dc_awvalid && dut.dc_awready) n_dc_aw = n_dc_aw + 1;
        end

        // 프로그램이 0x1000_00xx에 저장하는 결과를 엿본다
        if (dut.cpu_mmio_write_enable === 1'b1 && dut.cpu_mmio_address[31:8] === 24'h100000) begin
            idx = dut.cpu_mmio_address[7:2];
            if (idx < 6 && !seen[idx]) begin
                seen[idx] = 1'b1;
                if (dut.cpu_mmio_write_data === expected[idx])
                    $display("[%0d ns] OK   결과 %0d = %h", $time / 1000, idx, dut.cpu_mmio_write_data);
                else begin
                    $display("[%0d ns] FAIL 결과 %0d = %h (기대값 %h)", $time / 1000, idx,
                             dut.cpu_mmio_write_data, expected[idx]);
                    errors = errors + 1;
                end
            end
            else if (idx == 31) finish_test;
        end
    end

    task finish_test;
        begin
            $display("D-cache 읽기 %0d회, 쓰기(write-back) %0d회, I-cache 읽기 %0d회", n_dc_ar, n_dc_aw, n_ic_ar);
            $display("첫 읽기 지연: S01 %0d사이클, S00 %0d사이클", dc_latency, ic_latency);
            if (seen !== 6'h3f || n_dc_ar == 0 || n_dc_aw == 0 || n_ic_ar == 0) begin
                $display("FAIL 확인하지 못한 항목이 있음 (seen = %b)", seen);
                errors = errors + 1;
            end
            if (errors == 0) $display("==== TEST PASSED ====");
            else             $display("==== TEST FAILED : 오류 %0d건 ====", errors);
            $finish;
        end
    endtask

    // 멈춤 감지: 보정은 약 110us, 프로그램은 수십 us면 끝난다
    initial begin
        #400000000;
        $display("==== TEST FAILED : 400us 시간 초과 (memory_ready = %b, seen = %b, pc = %h) ====",
                 dut.memory_ready, seen, dut.cpu.pc);
        $finish;
    end

endmodule
