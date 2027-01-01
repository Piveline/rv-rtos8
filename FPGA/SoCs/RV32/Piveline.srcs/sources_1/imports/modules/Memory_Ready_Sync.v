/*
 * Memory Ready Synchronizer
 * - Holds the CPU in reset until the PLL is locked and the DDR3 calibration is done
 * - init_calib_complete comes from the MIG ui_clk domain, so it is passed
 *   through a 2-FF synchronizer into the sys_clk domain before use
 * - memory_ready = 1 : DDR3 can be accessed through the AXI ports
 */

module MemoryReadySync (
    input wire clk,                  // sys_clk (100MHz, same clock as the core and caches)
    input wire pll_locked,           // clk_wiz_0 locked (asynchronous reset, active-low)
    input wire init_calib_complete,  // from design_1_wrapper (MIG ui_clk domain)
    output wire memory_ready
);

    (* ASYNC_REG = "TRUE" *) reg [1:0] calib_sync = 2'b00;

    // Synchronous reset on pll_locked avoids LUT-driven async CLR (LUTAR-1)
    always @(posedge clk) begin
        if (!pll_locked) begin
            calib_sync <= 2'b00;
        end
        else begin
            calib_sync <= {calib_sync[0], init_calib_complete};
        end
    end

    assign memory_ready = calib_sync[1];

endmodule
