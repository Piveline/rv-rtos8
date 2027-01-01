`include "./branch_funct3.vh"
`include "./itype_funct3.vh"
`include "./load_funct3.vh"
`include "./rtype_funct3.vh"
`include "./rtype_mul_funct3.vh"
`include "./store_funct3.vh"
`include "./opcode.vh"
`include "./csr_funct3.vh"

module InstructionMemory #(
    parameter XLEN = 32
)(
	input clk,
	input clk_enable,
	input pc_stall,
	input read_stall,
    input [XLEN-1:0] pc,
	input [XLEN-1:0] rom_address,

    output reg [31:0] instruction,
	output reg [XLEN-1:0] rom_read_data
);

	(* ram_style = "block" *) reg [31:0] data [0:8191];
	wire rom_access = (rom_address[31:16] == 16'h0000);

	always @(posedge clk) begin
		if (clk_enable && !pc_stall) begin
			instruction <= data[pc[15:2]];
		end
	end

	always @(posedge clk) begin
		if (clk_enable && !read_stall) begin
			// DataMemory already masks rom_read_data with rom_access_r (avoids BRAM RSTRAMB critical path)
			rom_read_data <= data[rom_address[15:2]];
		end
	end
	
	initial begin
		$readmemh("./firmware_RV32_Rheal_ddr.mem", data);
	end

endmodule