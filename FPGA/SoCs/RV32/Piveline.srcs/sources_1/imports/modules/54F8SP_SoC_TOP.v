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
    wire cpu_reset = sys_reset | ~memory_ready;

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
    // 7. CPU Core + Memory Block Design (sys_clk domain)
    // ========================================================================
 
    wire [XLEN-1:0] cpu_mmio_address;
    wire [XLEN-1:0] cpu_mmio_write_data;
    wire            cpu_mmio_write_enable;
    wire            timer_interrupt;
    wire [XLEN-1:0] mmio_read_data;
 
    // Block Design : core + caches + SmartConnect + MIG
    design_1_wrapper block_design (
        // Memory
        .cpu_clk(sys_clk),
        .clk_ref_200(clk_ref_200),
        .pll_locked(all_locked),
        .reset(CPU_RESETN),
        .init_calib_complete_0(init_calib_complete),

        // Core
        .clk_enable_0(cpu_clk_enable),
        .reset_0(cpu_reset),
        .UART_busy_0(tx_busy),
        .timer_interrupt_pending_0(timer_interrupt),
        .MMIO_read_data_0(mmio_read_data),
        .MMIO_data_memory_write_data_0(cpu_mmio_write_data),
        .MMIO_data_memory_address_0(cpu_mmio_address),
        .MMIO_data_memory_write_enable_0(cpu_mmio_write_enable),

        // DDR3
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