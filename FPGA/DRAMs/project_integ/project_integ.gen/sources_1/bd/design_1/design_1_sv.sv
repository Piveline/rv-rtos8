// Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
// Copyright 2022-2026 Advanced Micro Devices, Inc. All Rights Reserved.
// -------------------------------------------------------------------------------
// This file contains confidential and proprietary information
// of AMD and is protected under U.S. and international copyright
// and other intellectual property laws.
//
// DISCLAIMER
// This disclaimer is not a license and does not grant any
// rights to the materials distributed herewith. Except as
// otherwise provided in a valid license issued to you by
// AMD, and to the maximum extent permitted by applicable
// law: (1) THESE MATERIALS ARE MADE AVAILABLE "AS IS" AND
// WITH ALL FAULTS, AND AMD HEREBY DISCLAIMS ALL WARRANTIES
// AND CONDITIONS, EXPRESS, IMPLIED, OR STATUTORY, INCLUDING
// BUT NOT LIMITED TO WARRANTIES OF MERCHANTABILITY, NON-
// INFRINGEMENT, OR FITNESS FOR ANY PARTICULAR PURPOSE; and
// (2) AMD shall not be liable (whether in contract or tort,
// including negligence, or under any other theory of
// liability) for any loss or damage of any kind or nature
// related to, arising under or in connection with these
// materials, including for any direct, or any indirect,
// special, incidental, or consequential loss or damage
// (including loss of data, profits, goodwill, or any type of
// loss or damage suffered as a result of any action brought
// by a third party) even if such damage or loss was
// reasonably foreseeable or AMD had been advised of the
// possibility of the same.
//
// CRITICAL APPLICATIONS
// AMD products are not designed or intended to be fail-
// safe, or for use in any application requiring fail-safe
// performance, such as life-support or safety devices or
// systems, Class III medical devices, nuclear facilities,
// applications related to the deployment of airbags, or any
// other applications that could lead to death, personal
// injury, or severe property or environmental damage
// (individually and collectively, "Critical
// Applications"). Customer assumes the sole risk and
// liability of any use of AMD products in Critical
// Applications, subject only to applicable laws and
// regulations governing limitations on product liability.
//
// THIS COPYRIGHT NOTICE AND DISCLAIMER MUST BE RETAINED AS
// PART OF THIS FILE AT ALL TIMES.
//
// DO NOT MODIFY THIS FILE.

// MODULE VLNV: amd.com:blockdesign:design_1:1.0

`timescale 1ps / 1ps

`include "vivado_interfaces.svh"

module design_1_sv (
  (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S00_AXI_0" *)
  (* X_INTERFACE_MODE = "slave S00_AXI_0" *)
  (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME S00_AXI_0, DATA_WIDTH 64, PROTOCOL AXI4, FREQ_HZ 100000000, ID_WIDTH 0, ADDR_WIDTH 32, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 1, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 1, NUM_WRITE_OUTSTANDING 1, MAX_BURST_LENGTH 256, PHASE 0.0, CLK_DOMAIN design_1_cpu_clk, NUM_READ_THREADS 1, NUM_WRITE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
  vivado_aximm_v1_0.slave S00_AXI_0,
  (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S01_AXI_0" *)
  (* X_INTERFACE_MODE = "slave S01_AXI_0" *)
  (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME S01_AXI_0, DATA_WIDTH 64, PROTOCOL AXI4, FREQ_HZ 100000000, ID_WIDTH 0, ADDR_WIDTH 32, AWUSER_WIDTH 0, ARUSER_WIDTH 0, WUSER_WIDTH 0, RUSER_WIDTH 0, BUSER_WIDTH 0, READ_WRITE_MODE READ_WRITE, HAS_BURST 1, HAS_LOCK 1, HAS_PROT 1, HAS_CACHE 1, HAS_QOS 1, HAS_REGION 1, HAS_WSTRB 1, HAS_BRESP 1, HAS_RRESP 1, SUPPORTS_NARROW_BURST 1, NUM_READ_OUTSTANDING 1, NUM_WRITE_OUTSTANDING 1, MAX_BURST_LENGTH 256, PHASE 0.0, CLK_DOMAIN design_1_cpu_clk, NUM_READ_THREADS 1, NUM_WRITE_THREADS 1, RUSER_BITS_PER_BYTE 0, WUSER_BITS_PER_BYTE 0, INSERT_VIP 0" *)
  vivado_aximm_v1_0.slave S01_AXI_0,
  (* X_INTERFACE_IGNORE = "true" *)
  inout wire [15:0] ddr3_sdram_dq,
  (* X_INTERFACE_IGNORE = "true" *)
  inout wire [1:0] ddr3_sdram_dqs_p,
  (* X_INTERFACE_IGNORE = "true" *)
  inout wire [1:0] ddr3_sdram_dqs_n,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [14:0] ddr3_sdram_addr,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [2:0] ddr3_sdram_ba,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire ddr3_sdram_ras_n,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire ddr3_sdram_cas_n,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire ddr3_sdram_we_n,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire ddr3_sdram_reset_n,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [0:0] ddr3_sdram_ck_p,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [0:0] ddr3_sdram_ck_n,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [0:0] ddr3_sdram_cke,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [1:0] ddr3_sdram_dm,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire [0:0] ddr3_sdram_odt,
  (* X_INTERFACE_IGNORE = "true" *)
  input wire reset,
  (* X_INTERFACE_IGNORE = "true" *)
  output wire init_calib_complete_0,
  (* X_INTERFACE_IGNORE = "true" *)
  input wire cpu_clk,
  (* X_INTERFACE_IGNORE = "true" *)
  input wire clk_ref_200,
  (* X_INTERFACE_IGNORE = "true" *)
  input wire pll_locked
);

  // interface wire assignments
  assign S00_AXI_0.BID = 0;
  assign S00_AXI_0.BUSER = 0;
  assign S00_AXI_0.RID = 0;
  assign S00_AXI_0.RUSER = 0;
  assign S01_AXI_0.BID = 0;
  assign S01_AXI_0.BUSER = 0;
  assign S01_AXI_0.RID = 0;
  assign S01_AXI_0.RUSER = 0;

  design_1 inst (
    .ddr3_sdram_dq(ddr3_sdram_dq),
    .ddr3_sdram_dqs_p(ddr3_sdram_dqs_p),
    .ddr3_sdram_dqs_n(ddr3_sdram_dqs_n),
    .ddr3_sdram_addr(ddr3_sdram_addr),
    .ddr3_sdram_ba(ddr3_sdram_ba),
    .ddr3_sdram_ras_n(ddr3_sdram_ras_n),
    .ddr3_sdram_cas_n(ddr3_sdram_cas_n),
    .ddr3_sdram_we_n(ddr3_sdram_we_n),
    .ddr3_sdram_reset_n(ddr3_sdram_reset_n),
    .ddr3_sdram_ck_p(ddr3_sdram_ck_p),
    .ddr3_sdram_ck_n(ddr3_sdram_ck_n),
    .ddr3_sdram_cke(ddr3_sdram_cke),
    .ddr3_sdram_dm(ddr3_sdram_dm),
    .ddr3_sdram_odt(ddr3_sdram_odt),
    .S00_AXI_0_awaddr(S00_AXI_0.AWADDR),
    .S00_AXI_0_awlen(S00_AXI_0.AWLEN),
    .S00_AXI_0_awsize(S00_AXI_0.AWSIZE),
    .S00_AXI_0_awburst(S00_AXI_0.AWBURST),
    .S00_AXI_0_awlock(S00_AXI_0.AWLOCK),
    .S00_AXI_0_awcache(S00_AXI_0.AWCACHE),
    .S00_AXI_0_awprot(S00_AXI_0.AWPROT),
    .S00_AXI_0_awqos(S00_AXI_0.AWQOS),
    .S00_AXI_0_awvalid(S00_AXI_0.AWVALID),
    .S00_AXI_0_awready(S00_AXI_0.AWREADY),
    .S00_AXI_0_wdata(S00_AXI_0.WDATA),
    .S00_AXI_0_wstrb(S00_AXI_0.WSTRB),
    .S00_AXI_0_wlast(S00_AXI_0.WLAST),
    .S00_AXI_0_wvalid(S00_AXI_0.WVALID),
    .S00_AXI_0_wready(S00_AXI_0.WREADY),
    .S00_AXI_0_bresp(S00_AXI_0.BRESP),
    .S00_AXI_0_bvalid(S00_AXI_0.BVALID),
    .S00_AXI_0_bready(S00_AXI_0.BREADY),
    .S00_AXI_0_araddr(S00_AXI_0.ARADDR),
    .S00_AXI_0_arlen(S00_AXI_0.ARLEN),
    .S00_AXI_0_arsize(S00_AXI_0.ARSIZE),
    .S00_AXI_0_arburst(S00_AXI_0.ARBURST),
    .S00_AXI_0_arlock(S00_AXI_0.ARLOCK),
    .S00_AXI_0_arcache(S00_AXI_0.ARCACHE),
    .S00_AXI_0_arprot(S00_AXI_0.ARPROT),
    .S00_AXI_0_arqos(S00_AXI_0.ARQOS),
    .S00_AXI_0_arvalid(S00_AXI_0.ARVALID),
    .S00_AXI_0_arready(S00_AXI_0.ARREADY),
    .S00_AXI_0_rdata(S00_AXI_0.RDATA),
    .S00_AXI_0_rresp(S00_AXI_0.RRESP),
    .S00_AXI_0_rlast(S00_AXI_0.RLAST),
    .S00_AXI_0_rvalid(S00_AXI_0.RVALID),
    .S00_AXI_0_rready(S00_AXI_0.RREADY),
    .S01_AXI_0_awaddr(S01_AXI_0.AWADDR),
    .S01_AXI_0_awlen(S01_AXI_0.AWLEN),
    .S01_AXI_0_awsize(S01_AXI_0.AWSIZE),
    .S01_AXI_0_awburst(S01_AXI_0.AWBURST),
    .S01_AXI_0_awlock(S01_AXI_0.AWLOCK),
    .S01_AXI_0_awcache(S01_AXI_0.AWCACHE),
    .S01_AXI_0_awprot(S01_AXI_0.AWPROT),
    .S01_AXI_0_awqos(S01_AXI_0.AWQOS),
    .S01_AXI_0_awvalid(S01_AXI_0.AWVALID),
    .S01_AXI_0_awready(S01_AXI_0.AWREADY),
    .S01_AXI_0_wdata(S01_AXI_0.WDATA),
    .S01_AXI_0_wstrb(S01_AXI_0.WSTRB),
    .S01_AXI_0_wlast(S01_AXI_0.WLAST),
    .S01_AXI_0_wvalid(S01_AXI_0.WVALID),
    .S01_AXI_0_wready(S01_AXI_0.WREADY),
    .S01_AXI_0_bresp(S01_AXI_0.BRESP),
    .S01_AXI_0_bvalid(S01_AXI_0.BVALID),
    .S01_AXI_0_bready(S01_AXI_0.BREADY),
    .S01_AXI_0_araddr(S01_AXI_0.ARADDR),
    .S01_AXI_0_arlen(S01_AXI_0.ARLEN),
    .S01_AXI_0_arsize(S01_AXI_0.ARSIZE),
    .S01_AXI_0_arburst(S01_AXI_0.ARBURST),
    .S01_AXI_0_arlock(S01_AXI_0.ARLOCK),
    .S01_AXI_0_arcache(S01_AXI_0.ARCACHE),
    .S01_AXI_0_arprot(S01_AXI_0.ARPROT),
    .S01_AXI_0_arqos(S01_AXI_0.ARQOS),
    .S01_AXI_0_arvalid(S01_AXI_0.ARVALID),
    .S01_AXI_0_arready(S01_AXI_0.ARREADY),
    .S01_AXI_0_rdata(S01_AXI_0.RDATA),
    .S01_AXI_0_rresp(S01_AXI_0.RRESP),
    .S01_AXI_0_rlast(S01_AXI_0.RLAST),
    .S01_AXI_0_rvalid(S01_AXI_0.RVALID),
    .S01_AXI_0_rready(S01_AXI_0.RREADY),
    .reset(reset),
    .init_calib_complete_0(init_calib_complete_0),
    .cpu_clk(cpu_clk),
    .clk_ref_200(clk_ref_200),
    .pll_locked(pll_locked)
  );

endmodule
