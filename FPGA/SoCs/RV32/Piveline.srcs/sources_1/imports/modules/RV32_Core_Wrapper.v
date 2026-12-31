/*
 * RV32 Core Wrapper Module
 * - Places RV32IM54F8SP (core + instruction cache + data cache) on the Block Design
 * - instruction_cache_m_axi / data_cache_m_axi are inferred as AXI4 master interfaces by name
 *   instruction_cache_m_axi : read only, SmartConnect S00
 *   data_cache_m_axi : read / write, SmartConnect S01
 * - The caches do not drive LOCK / CACHE / PROT / QOS, so they are tied to constants here
 * - No logic is added; the core behaves the same as when it is instantiated in the SoC TOP
 */

module RV32CoreWrapper #(
    parameter XLEN = 32,
    parameter ICACHE_NUM_SETS = 512, // 2-way x 32B x 512 = 32KB
    parameter ICACHE_EN = 1 // 0 : every DDR fetch bypasses the instruction cache
)(
    // Clock / Reset
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 clk CLK" *)
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF instruction_cache_m_axi:data_cache_m_axi, ASSOCIATED_RESET reset" *)
    input wire clk,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 reset RST" *)
    (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_HIGH" *)
    input wire reset,
    (* X_INTERFACE_IGNORE = "true" *)
    input wire clk_enable,

    // SoC -> Core
    input wire UART_busy,
    input wire timer_interrupt_pending,
    input wire [XLEN-1:0] MMIO_read_data,

    // Core -> SoC
    output wire [XLEN-1:0] MMIO_data_memory_write_data,
    output wire [XLEN-1:0] MMIO_data_memory_address,
    output wire MMIO_data_memory_write_enable,

    // Instruction Cache AXI4 master (read only)
    input wire instruction_cache_m_axi_arready,
    input wire [63:0] instruction_cache_m_axi_rdata,
    input wire [1:0] instruction_cache_m_axi_rresp,
    input wire instruction_cache_m_axi_rlast,
    input wire instruction_cache_m_axi_rvalid,
    output wire [31:0] instruction_cache_m_axi_araddr,
    output wire [7:0] instruction_cache_m_axi_arlen,
    output wire [2:0] instruction_cache_m_axi_arsize,
    output wire [1:0] instruction_cache_m_axi_arburst,
    output wire instruction_cache_m_axi_arlock,
    output wire [3:0] instruction_cache_m_axi_arcache,
    output wire [2:0] instruction_cache_m_axi_arprot,
    output wire [3:0] instruction_cache_m_axi_arqos,
    output wire instruction_cache_m_axi_arvalid,
    output wire instruction_cache_m_axi_rready,

    // Data Cache AXI4 master
    input wire data_cache_m_axi_awready,
    input wire data_cache_m_axi_wready,
    input wire [1:0] data_cache_m_axi_bresp,
    input wire data_cache_m_axi_bvalid,
    input wire data_cache_m_axi_arready,
    input wire [63:0] data_cache_m_axi_rdata,
    input wire [1:0] data_cache_m_axi_rresp,
    input wire data_cache_m_axi_rlast,
    input wire data_cache_m_axi_rvalid,
    output wire [31:0] data_cache_m_axi_awaddr,
    output wire [7:0] data_cache_m_axi_awlen,
    output wire [2:0] data_cache_m_axi_awsize,
    output wire [1:0] data_cache_m_axi_awburst,
    output wire data_cache_m_axi_awlock,
    output wire [3:0] data_cache_m_axi_awcache,
    output wire [2:0] data_cache_m_axi_awprot,
    output wire [3:0] data_cache_m_axi_awqos,
    output wire data_cache_m_axi_awvalid,
    output wire [63:0] data_cache_m_axi_wdata,
    output wire [7:0] data_cache_m_axi_wstrb,
    output wire data_cache_m_axi_wlast,
    output wire data_cache_m_axi_wvalid,
    output wire data_cache_m_axi_bready,
    output wire [31:0] data_cache_m_axi_araddr,
    output wire [7:0] data_cache_m_axi_arlen,
    output wire [2:0] data_cache_m_axi_arsize,
    output wire [1:0] data_cache_m_axi_arburst,
    output wire data_cache_m_axi_arlock,
    output wire [3:0] data_cache_m_axi_arcache,
    output wire [2:0] data_cache_m_axi_arprot,
    output wire [3:0] data_cache_m_axi_arqos,
    output wire data_cache_m_axi_arvalid,
    output wire data_cache_m_axi_rready
);

    // CACHE : normal, non-cacheable, bufferable / PROT : unprivileged, secure, data access
    assign instruction_cache_m_axi_arlock = 1'b0;
    assign instruction_cache_m_axi_arcache = 4'b0011;
    assign instruction_cache_m_axi_arprot = 3'b000;
    assign instruction_cache_m_axi_arqos = 4'b0000;

    assign data_cache_m_axi_awlock = 1'b0;
    assign data_cache_m_axi_awcache = 4'b0011;
    assign data_cache_m_axi_awprot = 3'b000;
    assign data_cache_m_axi_awqos = 4'b0000;
    assign data_cache_m_axi_arlock = 1'b0;
    assign data_cache_m_axi_arcache = 4'b0011;
    assign data_cache_m_axi_arprot = 3'b000;
    assign data_cache_m_axi_arqos = 4'b0000;

    RV32IM54F8SP #(
        .XLEN(XLEN),
        .ICACHE_NUM_SETS(ICACHE_NUM_SETS),
        .ICACHE_EN(ICACHE_EN)
    ) cpu (
        .clk (clk),
        .clk_enable (clk_enable),
        .reset (reset),
        .UART_busy (UART_busy),
        .timer_interrupt_pending (timer_interrupt_pending),
        .MMIO_read_data (MMIO_read_data),
        .instruction_cache_m_axi_arready (instruction_cache_m_axi_arready),
        .instruction_cache_m_axi_rdata (instruction_cache_m_axi_rdata),
        .instruction_cache_m_axi_rresp (instruction_cache_m_axi_rresp),
        .instruction_cache_m_axi_rlast (instruction_cache_m_axi_rlast),
        .instruction_cache_m_axi_rvalid (instruction_cache_m_axi_rvalid),
        .data_cache_m_axi_awready (data_cache_m_axi_awready),
        .data_cache_m_axi_wready (data_cache_m_axi_wready),
        .data_cache_m_axi_bresp (data_cache_m_axi_bresp),
        .data_cache_m_axi_bvalid (data_cache_m_axi_bvalid),
        .data_cache_m_axi_arready (data_cache_m_axi_arready),
        .data_cache_m_axi_rdata (data_cache_m_axi_rdata),
        .data_cache_m_axi_rresp (data_cache_m_axi_rresp),
        .data_cache_m_axi_rlast (data_cache_m_axi_rlast),
        .data_cache_m_axi_rvalid (data_cache_m_axi_rvalid),

        .retire_instruction (),
        .MMIO_data_memory_write_data (MMIO_data_memory_write_data),
        .MMIO_data_memory_address (MMIO_data_memory_address),
        .MMIO_data_memory_write_enable (MMIO_data_memory_write_enable),
        .instruction_cache_m_axi_araddr (instruction_cache_m_axi_araddr),
        .instruction_cache_m_axi_arlen (instruction_cache_m_axi_arlen),
        .instruction_cache_m_axi_arsize (instruction_cache_m_axi_arsize),
        .instruction_cache_m_axi_arburst (instruction_cache_m_axi_arburst),
        .instruction_cache_m_axi_arvalid (instruction_cache_m_axi_arvalid),
        .instruction_cache_m_axi_rready (instruction_cache_m_axi_rready),
        .data_cache_m_axi_awaddr (data_cache_m_axi_awaddr),
        .data_cache_m_axi_awlen (data_cache_m_axi_awlen),
        .data_cache_m_axi_awsize (data_cache_m_axi_awsize),
        .data_cache_m_axi_awburst (data_cache_m_axi_awburst),
        .data_cache_m_axi_awvalid (data_cache_m_axi_awvalid),
        .data_cache_m_axi_wdata (data_cache_m_axi_wdata),
        .data_cache_m_axi_wstrb (data_cache_m_axi_wstrb),
        .data_cache_m_axi_wlast (data_cache_m_axi_wlast),
        .data_cache_m_axi_wvalid (data_cache_m_axi_wvalid),
        .data_cache_m_axi_bready (data_cache_m_axi_bready),
        .data_cache_m_axi_araddr (data_cache_m_axi_araddr),
        .data_cache_m_axi_arlen (data_cache_m_axi_arlen),
        .data_cache_m_axi_arsize (data_cache_m_axi_arsize),
        .data_cache_m_axi_arburst (data_cache_m_axi_arburst),
        .data_cache_m_axi_arvalid (data_cache_m_axi_arvalid),
        .data_cache_m_axi_rready (data_cache_m_axi_rready)
    );

endmodule
