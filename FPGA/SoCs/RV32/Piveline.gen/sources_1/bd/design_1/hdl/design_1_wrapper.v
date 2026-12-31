//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Fri Jan  1 03:41:32 2027
//Host        : Lop4 running 64-bit major release  (build 9200)
//Command     : generate_target design_1_wrapper.bd
//Design      : design_1_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module design_1_wrapper
   (MMIO_data_memory_address_0,
    MMIO_data_memory_write_data_0,
    MMIO_data_memory_write_enable_0,
    MMIO_read_data_0,
    UART_busy_0,
    clk_enable_0,
    clk_ref_200,
    cpu_clk,
    ddr3_sdram_addr,
    ddr3_sdram_ba,
    ddr3_sdram_cas_n,
    ddr3_sdram_ck_n,
    ddr3_sdram_ck_p,
    ddr3_sdram_cke,
    ddr3_sdram_dm,
    ddr3_sdram_dq,
    ddr3_sdram_dqs_n,
    ddr3_sdram_dqs_p,
    ddr3_sdram_odt,
    ddr3_sdram_ras_n,
    ddr3_sdram_reset_n,
    ddr3_sdram_we_n,
    init_calib_complete_0,
    pll_locked,
    reset,
    reset_0,
    timer_interrupt_pending_0);
  output [31:0]MMIO_data_memory_address_0;
  output [31:0]MMIO_data_memory_write_data_0;
  output MMIO_data_memory_write_enable_0;
  input [31:0]MMIO_read_data_0;
  input UART_busy_0;
  input clk_enable_0;
  input clk_ref_200;
  input cpu_clk;
  output [14:0]ddr3_sdram_addr;
  output [2:0]ddr3_sdram_ba;
  output ddr3_sdram_cas_n;
  output [0:0]ddr3_sdram_ck_n;
  output [0:0]ddr3_sdram_ck_p;
  output [0:0]ddr3_sdram_cke;
  output [1:0]ddr3_sdram_dm;
  inout [15:0]ddr3_sdram_dq;
  inout [1:0]ddr3_sdram_dqs_n;
  inout [1:0]ddr3_sdram_dqs_p;
  output [0:0]ddr3_sdram_odt;
  output ddr3_sdram_ras_n;
  output ddr3_sdram_reset_n;
  output ddr3_sdram_we_n;
  output init_calib_complete_0;
  input pll_locked;
  input reset;
  input reset_0;
  input timer_interrupt_pending_0;

  wire [31:0]MMIO_data_memory_address_0;
  wire [31:0]MMIO_data_memory_write_data_0;
  wire MMIO_data_memory_write_enable_0;
  wire [31:0]MMIO_read_data_0;
  wire UART_busy_0;
  wire clk_enable_0;
  wire clk_ref_200;
  wire cpu_clk;
  wire [14:0]ddr3_sdram_addr;
  wire [2:0]ddr3_sdram_ba;
  wire ddr3_sdram_cas_n;
  wire [0:0]ddr3_sdram_ck_n;
  wire [0:0]ddr3_sdram_ck_p;
  wire [0:0]ddr3_sdram_cke;
  wire [1:0]ddr3_sdram_dm;
  wire [15:0]ddr3_sdram_dq;
  wire [1:0]ddr3_sdram_dqs_n;
  wire [1:0]ddr3_sdram_dqs_p;
  wire [0:0]ddr3_sdram_odt;
  wire ddr3_sdram_ras_n;
  wire ddr3_sdram_reset_n;
  wire ddr3_sdram_we_n;
  wire init_calib_complete_0;
  wire pll_locked;
  wire reset;
  wire reset_0;
  wire timer_interrupt_pending_0;

  design_1 design_1_i
       (.MMIO_data_memory_address_0(MMIO_data_memory_address_0),
        .MMIO_data_memory_write_data_0(MMIO_data_memory_write_data_0),
        .MMIO_data_memory_write_enable_0(MMIO_data_memory_write_enable_0),
        .MMIO_read_data_0(MMIO_read_data_0),
        .UART_busy_0(UART_busy_0),
        .clk_enable_0(clk_enable_0),
        .clk_ref_200(clk_ref_200),
        .cpu_clk(cpu_clk),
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
        .ddr3_sdram_we_n(ddr3_sdram_we_n),
        .init_calib_complete_0(init_calib_complete_0),
        .pll_locked(pll_locked),
        .reset(reset),
        .reset_0(reset_0),
        .timer_interrupt_pending_0(timer_interrupt_pending_0));
endmodule
