module RV32IM54F8SPSoCTOP #(
    parameter XLEN = 32
)(
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
 
    // PS/2 Keyboard
    inout  wire        PS2_CLK,
    inout  wire        PS2_DATA,
 
    // HDMI TX
    output wire [2:0]  HDMI_TX_P,
    output wire [2:0]  HDMI_TX_N,
    output wire        HDMI_TX_CLK_P,
    output wire        HDMI_TX_CLK_N,
 
    // UART
    output wire        uart_tx,
 
    // Debug LEDs
    output wire [7:0]  LED,

    // DDR3
    output wire [14:0] ddr3_sdram_addr,
    output wire [2:0]  ddr3_sdram_ba,
    output wire        ddr3_sdram_cas_n,
    output wire [0:0]  ddr3_sdram_ck_n,
    output wire [0:0]  ddr3_sdram_ck_p,
    output wire [0:0]  ddr3_sdram_cke,
    output wire [1:0]  ddr3_sdram_dm,
    inout  wire [15:0] ddr3_sdram_dq,
    inout  wire [1:0]  ddr3_sdram_dqs_n,
    inout  wire [1:0]  ddr3_sdram_dqs_p,
    output wire [0:0]  ddr3_sdram_odt,
    output wire        ddr3_sdram_ras_n,
    output wire        ddr3_sdram_reset_n,
    output wire        ddr3_sdram_we_n
);
 
    // ========================================================================
    // 1. Clock Generation
    // ========================================================================
  
    wire pixel_clk;
    wire sys_clk;
    wire tx_busy;
    wire serial_clk;
    wire pll_locked;
 
    clk_wiz_0 pll_inst (
        .clk_in1  (CLK100MHZ),
        .clk_out1 (pixel_clk),
        .clk_out2 (serial_clk),
        .clk_out3 (sys_clk),
        .reset    (~CPU_RESETN),
        .locked   (pll_locked)
    );
 
    // ========================================================================
    // 2. Reset Synchronizers
    // ========================================================================
 
    reg [2:0] rst_sys_sync;
    wire sys_reset = rst_sys_sync[2];
 
    always @(posedge sys_clk or negedge pll_locked) begin
        if (!pll_locked)
            rst_sys_sync <= 3'b111;
        else
            rst_sys_sync <= {rst_sys_sync[1:0], 1'b0};
    end
 
    // 200MHz reference clock for the MIG IDELAYCTRL
    wire clk_ref_200, ref_locked;
    clk_wiz_1 ref_pll_inst (
        .clk_in1  (sys_clk),
        .clk_out1 (clk_ref_200),
        .reset    (~pll_locked),
        .locked   (ref_locked)
    );
    wire all_locked = pll_locked & ref_locked;

    // CPU side stays in reset until the DDR3 calibration is done
    wire init_calib_complete, memory_ready;
    MemoryReadySync mem_ready_sync (
        .clk                 (sys_clk),
        .pll_locked          (all_locked),
        .init_calib_complete (init_calib_complete),
        .memory_ready        (memory_ready)
    );
    // Registered CPU reset so no combinational LUT drives async CLR pins (eliminates LUTAR-1)
    reg cpu_reset_reg;
    always @(posedge sys_clk or posedge sys_reset) begin
        if (sys_reset)
            cpu_reset_reg <= 1'b1;
        else
            cpu_reset_reg <= ~memory_ready;
    end
    wire cpu_reset = cpu_reset_reg;

    reg [2:0] rst_pix_sync;
    wire pix_reset = rst_pix_sync[2];
 
    always @(posedge pixel_clk or negedge pll_locked) begin
        if (!pll_locked)
            rst_pix_sync <= 3'b111;
        else
            rst_pix_sync <= {rst_pix_sync[1:0], 1'b0};
    end
 
    // ========================================================================
    // 3. CPU Clock Enable
    // ========================================================================
 
    reg cpu_clk_enable;
    always @(posedge sys_clk or posedge cpu_reset) begin
        if (cpu_reset)
            cpu_clk_enable <= 1'b0;
        else
            cpu_clk_enable <= 1'b1;
    end
 
    // ========================================================================
    // 4. PS/2 - IOBUF + 200ms Inhibit (pixel_clk domain)
    // ========================================================================
 
    wire ps2_clk_i, ps2_data_i;
    wire ps2_clk_o, ps2_clk_t;
 
    IOBUF #(.DRIVE(12), .IBUF_LOW_PWR("FALSE"), .IOSTANDARD("LVCMOS33"), .SLEW("SLOW"))
    iobuf_ps2_clk (
        .O  (ps2_clk_i),
        .IO (PS2_CLK),
        .I  (ps2_clk_o),
        .T  (ps2_clk_t)
    );
 
    IOBUF #(.DRIVE(12), .IBUF_LOW_PWR("FALSE"), .IOSTANDARD("LVCMOS33"), .SLEW("SLOW"))
    iobuf_ps2_data (
        .O  (ps2_data_i),
        .IO (PS2_DATA),
        .I  (1'b0),
        .T  (1'b1)
    );
 
    localparam INHIBIT_COUNT = 5_000_000;
    reg [22:0] inhibit_timer;
    reg        inhibit_done;
 
    always @(posedge pixel_clk or posedge pix_reset) begin
        if (pix_reset) begin
            inhibit_timer <= 0;
            inhibit_done  <= 1'b0;
        end else if (!inhibit_done) begin
            if (inhibit_timer == INHIBIT_COUNT - 1)
                inhibit_done <= 1'b1;
            else
                inhibit_timer <= inhibit_timer + 1;
        end
    end
 
    assign ps2_clk_o = 1'b0;
    assign ps2_clk_t = inhibit_done ? 1'b1 : 1'b0;
 
    // ========================================================================
    // 5. PS/2 Receiver (pixel_clk domain)
    // ========================================================================
 
    wire [7:0] scancode;
    wire       scancode_valid;
 
    ps2_rx ps2 (
        .clk      (pixel_clk),
        .rst      (pix_reset),
        .ps2_clk  (ps2_clk_i),
        .ps2_dat  (ps2_data_i),
        .scancode (scancode),
        .valid    (scancode_valid)
    );
 
    // ========================================================================
    // 6. PS/2 CDC FIFO - pixel_clk → sys_clk (replaces toggle CDC)
    // ========================================================================

    wire       kb_fifo_full;
    wire       kb_fifo_empty;
    wire [7:0] kb_scancode_sys;
    wire       kb_new_data = !kb_fifo_empty;
    wire       kb_ack;

    ps2_cdc_fifo cdc_fifo (
        .wr_clk  (pixel_clk),
        .wr_rst  (pix_reset),
        .wr_en   (scancode_valid),
        .wr_data (scancode),
        .wr_full (kb_fifo_full),

        .rd_clk  (sys_clk),
        .rd_rst  (sys_reset),
        .rd_en   (kb_ack && !kb_fifo_empty),
        .rd_data (kb_scancode_sys),
        .rd_empty(kb_fifo_empty)
    );
 
    // ========================================================================
    // 7. CPU Core (sys_clk domain)
    // ========================================================================
 
    wire [31:0]     retire_instruction;
    wire [XLEN-1:0] cpu_mmio_address;
    wire [XLEN-1:0] cpu_mmio_write_data;
    wire            cpu_mmio_write_enable;
    wire            timer_interrupt;
    wire [XLEN-1:0] mmio_read_data;
 
    wire [31:0] ic_araddr;
    wire [7:0] ic_arlen;
    wire [2:0] ic_arsize;
    wire [1:0] ic_arburst;
    wire ic_arvalid;
    wire ic_arready;
    wire [63:0] ic_rdata;
    wire [1:0] ic_rresp;
    wire ic_rlast;
    wire ic_rvalid;
    wire ic_rready;
    wire [31:0] dc_araddr;
    wire [7:0] dc_arlen;
    wire [2:0] dc_arsize;
    wire [1:0] dc_arburst;
    wire dc_arvalid;
    wire dc_arready;
    wire [63:0] dc_rdata;
    wire [1:0] dc_rresp;
    wire dc_rlast;
    wire dc_rvalid;
    wire dc_rready;
    wire [31:0] dc_awaddr;
    wire [7:0] dc_awlen;
    wire [2:0] dc_awsize;
    wire [1:0] dc_awburst;
    wire dc_awvalid;
    wire dc_awready;
    wire [63:0] dc_wdata;
    wire [7:0] dc_wstrb;
    wire dc_wlast;
    wire dc_wvalid;
    wire dc_wready;
    wire [1:0] dc_bresp;
    wire dc_bvalid;
    wire dc_bready;

    design_1_wrapper u_mem (
        .cpu_clk               (sys_clk),
        .clk_ref_200           (clk_ref_200),
        .pll_locked            (all_locked),
        .reset                 (CPU_RESETN),
        .init_calib_complete_0 (init_calib_complete),
        .S00_AXI_0_araddr(ic_araddr),
        .S00_AXI_0_arlen(ic_arlen),
        .S00_AXI_0_arsize(ic_arsize),
        .S00_AXI_0_arburst(ic_arburst),
        .S00_AXI_0_arvalid(ic_arvalid),
        .S00_AXI_0_arready(ic_arready),
        .S00_AXI_0_rdata(ic_rdata),
        .S00_AXI_0_rresp(ic_rresp),
        .S00_AXI_0_rlast(ic_rlast),
        .S00_AXI_0_rvalid(ic_rvalid),
        .S00_AXI_0_rready(ic_rready),
        .S00_AXI_0_arcache(4'b0011), .S00_AXI_0_arprot(3'b000), .S00_AXI_0_arlock(1'b0), .S00_AXI_0_arqos(4'b0000),
        .S01_AXI_0_araddr(dc_araddr),
        .S01_AXI_0_arlen(dc_arlen),
        .S01_AXI_0_arsize(dc_arsize),
        .S01_AXI_0_arburst(dc_arburst),
        .S01_AXI_0_arvalid(dc_arvalid),
        .S01_AXI_0_arready(dc_arready),
        .S01_AXI_0_rdata(dc_rdata),
        .S01_AXI_0_rresp(dc_rresp),
        .S01_AXI_0_rlast(dc_rlast),
        .S01_AXI_0_rvalid(dc_rvalid),
        .S01_AXI_0_rready(dc_rready),
        .S01_AXI_0_awaddr(dc_awaddr),
        .S01_AXI_0_awlen(dc_awlen),
        .S01_AXI_0_awsize(dc_awsize),
        .S01_AXI_0_awburst(dc_awburst),
        .S01_AXI_0_awvalid(dc_awvalid),
        .S01_AXI_0_awready(dc_awready),
        .S01_AXI_0_wdata(dc_wdata),
        .S01_AXI_0_wstrb(dc_wstrb),
        .S01_AXI_0_wlast(dc_wlast),
        .S01_AXI_0_wvalid(dc_wvalid),
        .S01_AXI_0_wready(dc_wready),
        .S01_AXI_0_bresp(dc_bresp),
        .S01_AXI_0_bvalid(dc_bvalid),
        .S01_AXI_0_bready(dc_bready),
        .S01_AXI_0_arcache(4'b0011), .S01_AXI_0_arprot(3'b000), .S01_AXI_0_arlock(1'b0), .S01_AXI_0_arqos(4'b0000),
        .S01_AXI_0_awcache(4'b0011), .S01_AXI_0_awprot(3'b000), .S01_AXI_0_awlock(1'b0), .S01_AXI_0_awqos(4'b0000),
        // the instruction cache never writes
        .S00_AXI_0_awaddr(32'd0), .S00_AXI_0_awlen(8'd0), .S00_AXI_0_awsize(3'd0), .S00_AXI_0_awburst(2'd0),
        .S00_AXI_0_awcache(4'd0), .S00_AXI_0_awprot(3'd0), .S00_AXI_0_awlock(1'b0), .S00_AXI_0_awqos(4'd0),
        .S00_AXI_0_awvalid(1'b0), .S00_AXI_0_awready(),
        .S00_AXI_0_wdata(64'd0), .S00_AXI_0_wstrb(8'd0), .S00_AXI_0_wlast(1'b0), .S00_AXI_0_wvalid(1'b0), .S00_AXI_0_wready(),
        .S00_AXI_0_bresp(), .S00_AXI_0_bvalid(), .S00_AXI_0_bready(1'b1),
        .ddr3_sdram_addr(ddr3_sdram_addr),
        .ddr3_sdram_ba(ddr3_sdram_ba),
        .ddr3_sdram_cas_n(ddr3_sdram_cas_n),
        .ddr3_sdram_ck_n(ddr3_sdram_ck_n),
        .ddr3_sdram_ck_p(ddr3_sdram_ck_p),
        .ddr3_sdram_cke(ddr3_sdram_cke),
        .ddr3_sdram_dm(ddr3_sdram_dm),
        .ddr3_sdram_dq(ddr3_sdram_dq),
        .ddr3_sdram_dqs_n(ddr3_sdram_dqs_n),
        .ddr3_sdram_dqs_p(ddr3_sdram_dqs_p),
        .ddr3_sdram_odt(ddr3_sdram_odt),
        .ddr3_sdram_ras_n(ddr3_sdram_ras_n),
        .ddr3_sdram_reset_n(ddr3_sdram_reset_n),
        .ddr3_sdram_we_n(ddr3_sdram_we_n)
    );

    RV32IM54F8SP #(.XLEN(XLEN), .ICACHE_NUM_SETS(512)) cpu (
        .clk(sys_clk),
        .clk_enable(cpu_clk_enable),
        .reset(cpu_reset),
        .UART_busy(tx_busy),
        .timer_interrupt_pending(timer_interrupt),
        .MMIO_read_data(mmio_read_data),
        .instruction_cache_m_axi_araddr(ic_araddr),
        .instruction_cache_m_axi_arlen(ic_arlen),
        .instruction_cache_m_axi_arsize(ic_arsize),
        .instruction_cache_m_axi_arburst(ic_arburst),
        .instruction_cache_m_axi_arvalid(ic_arvalid),
        .instruction_cache_m_axi_arready(ic_arready),
        .instruction_cache_m_axi_rdata(ic_rdata),
        .instruction_cache_m_axi_rresp(ic_rresp),
        .instruction_cache_m_axi_rlast(ic_rlast),
        .instruction_cache_m_axi_rvalid(ic_rvalid),
        .instruction_cache_m_axi_rready(ic_rready),
        .data_cache_m_axi_araddr(dc_araddr),
        .data_cache_m_axi_arlen(dc_arlen),
        .data_cache_m_axi_arsize(dc_arsize),
        .data_cache_m_axi_arburst(dc_arburst),
        .data_cache_m_axi_arvalid(dc_arvalid),
        .data_cache_m_axi_arready(dc_arready),
        .data_cache_m_axi_rdata(dc_rdata),
        .data_cache_m_axi_rresp(dc_rresp),
        .data_cache_m_axi_rlast(dc_rlast),
        .data_cache_m_axi_rvalid(dc_rvalid),
        .data_cache_m_axi_rready(dc_rready),
        .data_cache_m_axi_awaddr(dc_awaddr),
        .data_cache_m_axi_awlen(dc_awlen),
        .data_cache_m_axi_awsize(dc_awsize),
        .data_cache_m_axi_awburst(dc_awburst),
        .data_cache_m_axi_awvalid(dc_awvalid),
        .data_cache_m_axi_awready(dc_awready),
        .data_cache_m_axi_wdata(dc_wdata),
        .data_cache_m_axi_wstrb(dc_wstrb),
        .data_cache_m_axi_wlast(dc_wlast),
        .data_cache_m_axi_wvalid(dc_wvalid),
        .data_cache_m_axi_wready(dc_wready),
        .data_cache_m_axi_bresp(dc_bresp),
        .data_cache_m_axi_bvalid(dc_bvalid),
        .data_cache_m_axi_bready(dc_bready),

        .retire_instruction(retire_instruction),
        .MMIO_data_memory_write_data(cpu_mmio_write_data),
        .MMIO_data_memory_address(cpu_mmio_address),
        .MMIO_data_memory_write_enable(cpu_mmio_write_enable)
    );
 
    // ========================================================================
    // 8. MMIO Interface 
    // ========================================================================
 
    wire       clint_we;
    wire       vram_we;
    wire [11:0] vram_addr;
    wire [7:0]  vram_data;
    wire [7:0]  uart_tx_data;
    wire        uart_tx_start;
    wire [31:0] clint_read_data;
 
    MMIOInterface #(.XLEN(XLEN)) mmio (
        .clk            (sys_clk),
        .clk_enable     (cpu_clk_enable),
        .reset          (cpu_reset),
 
        // CPU bus
        .address        (cpu_mmio_address),
        .write_data     (cpu_mmio_write_data),
        .write_enable   (cpu_mmio_write_enable),
        .mmio_read_data (mmio_read_data),
 
        // UART
        .uart_busy      (tx_busy),
        .uart_tx_data   (uart_tx_data),
        .uart_tx_start  (uart_tx_start),
 
        // CLINT
        .clint_read_data (clint_read_data),
        .clint_we        (clint_we),
 
        // VRAM
        .vram_we    (vram_we),
        .vram_addr  (vram_addr),
        .vram_data  (vram_data),
 
        // Keyboard
        .kb_scancode (kb_scancode_sys),
        .kb_new_data (kb_new_data),
        .kb_ack      (kb_ack)
    );
 
    // ========================================================================
    // 9. CLINT (sys_clk domain)
    // ========================================================================
 
    clint #(
        .CLK_FREQ  (100_000_000),
        .TICK_FREQ (1_000)
    ) clint_inst (
        .clk            (sys_clk),
        .rst            (cpu_reset),
        .write_enable   (clint_we),
        .write_data     (cpu_mmio_write_data),
        .write_address  (cpu_mmio_address),
        .read_address   (cpu_mmio_address),
        .read_data      (clint_read_data),
        .timer_interrupt (timer_interrupt)
    );
 
    // ========================================================================
    // 10. UART TX (sys_clk domain)
    // ========================================================================
 
    UARTTX uart_tx_inst (
        .clk      (sys_clk),
        .reset    (cpu_reset),
        .tx_start (uart_tx_start),
        .tx_data  (uart_tx_data),
        .tx       (uart_tx),
        .tx_busy  (tx_busy)
    );
 
    // ========================================================================
    // 11. Dual-Port VRAM 
    // ========================================================================
 
    wire [6:0]  vga_col;
    wire [4:0]  vga_row;
    wire [7:0]  vram_char_out;
    wire [11:0] vram_read_addr = vga_row * 7'd80 + {5'b0, vga_col};
 
    VRAM vram_inst (
        .clk_a   (sys_clk),
        .we_a    (vram_we),
        .addr_a  (vram_addr),
        .din_a   (vram_data),
 
        .clk_b   (pixel_clk),
        .addr_b  (vram_read_addr),
        .dout_b  (vram_char_out)
    );
 
    // ========================================================================
    // 12. Font ROM
    // ========================================================================
 
    wire [7:0] font_char;
    wire [3:0] font_row_idx;
    wire [7:0] font_bitmap;
 
    font_rom fnt (
        .char   (font_char),
        .row    (font_row_idx),
        .bitmap (font_bitmap)
    );
 
    // ========================================================================
    // 13. VGA Controller (pixel_clk domain)
    // ========================================================================
 
    wire [3:0] vga_r, vga_g, vga_b;
    wire       hsync, vsync;
 
    vga_ctrl vga (
        .clk_25m    (pixel_clk),
        .rst        (pix_reset),
        .buf_col    (vga_col),
        .buf_row    (vga_row),
        .char_out   (vram_char_out),
        .font_char  (font_char),
        .font_row   (font_row_idx),
        .font_bitmap(font_bitmap),
        .hsync      (hsync),
        .vsync      (vsync),
        .vga_r      (vga_r),
        .vga_g      (vga_g),
        .vga_b      (vga_b)
    );
 
    // ========================================================================
    // 14. RGB
    // ========================================================================
 
    wire [7:0] r8 = {vga_r, vga_r};
    wire [7:0] g8 = {vga_g, vga_g};
    wire [7:0] b8 = {vga_b, vga_b};
    wire [23:0] vid_data = {r8, b8, g8};
 
    // ========================================================================
    // 15. Video Active 
    // ========================================================================
 
    reg [9:0] h_cnt, v_cnt;
 
    always @(posedge pixel_clk or posedge pix_reset) begin
        if (pix_reset) begin
            h_cnt <= 0;
            v_cnt <= 0;
        end else begin
            if (h_cnt == 799) begin
                h_cnt <= 0;
                v_cnt <= (v_cnt == 524) ? 0 : v_cnt + 1;
            end else begin
                h_cnt <= h_cnt + 1;
            end
        end
    end
 
    reg video_active;
    always @(posedge pixel_clk) begin
        video_active <= (h_cnt < 640) && (v_cnt < 480);
    end
 
    // ========================================================================
    // 16. rgb2dvi - HDMI TMDS Encoder
    // ========================================================================
 
    rgb2dvi_0 hdmi_encoder (
        .TMDS_Clk_p  (HDMI_TX_CLK_P),
        .TMDS_Clk_n  (HDMI_TX_CLK_N),
        .TMDS_Data_p (HDMI_TX_P),
        .TMDS_Data_n (HDMI_TX_N),
        .vid_pData   (vid_data),
        .vid_pHSync  (hsync),
        .vid_pVSync  (vsync),
        .vid_pVDE    (video_active),
        .PixelClk    (pixel_clk),
        .SerialClk   (serial_clk),
        .aRst        (pix_reset)
    );
 
    // ========================================================================
    // 17. Debug LEDs
    // ========================================================================
 
    assign LED[0]   = cpu_clk_enable;
    assign LED[1]   = timer_interrupt;
    assign LED[2]   = kb_new_data;
    assign LED[3]   = memory_ready;
    assign LED[7:4] = kb_scancode_sys[3:0];
 
endmodule