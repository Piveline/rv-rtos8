//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Fri Jan  1 04:44:06 2027
//Host        : Lop4 running 64-bit major release  (build 9200)
//Command     : generate_target design_1_wrapper.bd
//Design      : design_1_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module design_1_wrapper
   (clk_enable_0,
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
    kb_ack_0,
    kb_new_data_0,
    kb_scancode_0,
    pll_locked,
    reset,
    reset_0,
    timer_interrupt_0,
    tx_0,
    vram_addr_0,
    vram_data_0,
    vram_we_0);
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
  output kb_ack_0;
  input kb_new_data_0;
  input [7:0]kb_scancode_0;
  input pll_locked;
  input reset;
  input reset_0;
  output timer_interrupt_0;
  output tx_0;
  output [11:0]vram_addr_0;
  output [7:0]vram_data_0;
  output vram_we_0;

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
  wire kb_ack_0;
  wire kb_new_data_0;
  wire [7:0]kb_scancode_0;
  wire pll_locked;
  wire reset;
  wire reset_0;
  wire timer_interrupt_0;
  wire tx_0;
  wire [11:0]vram_addr_0;
  wire [7:0]vram_data_0;
  wire vram_we_0;

  design_1 design_1_i
       (.clk_enable_0(clk_enable_0),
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
        .kb_ack_0(kb_ack_0),
        .kb_new_data_0(kb_new_data_0),
        .kb_scancode_0(kb_scancode_0),
        .pll_locked(pll_locked),
        .reset(reset),
        .reset_0(reset_0),
        .timer_interrupt_0(timer_interrupt_0),
        .tx_0(tx_0),
        .vram_addr_0(vram_addr_0),
        .vram_data_0(vram_data_0),
        .vram_we_0(vram_we_0));
endmodule
