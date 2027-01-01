## ============================================================================
## Nexys Video - RV32IM72F8SP SoC Constraints
## ============================================================================
## Board: Digilent Nexys Video (Xilinx Artix-7 XC7A200T-1SBG484C)
## Verified against Digilent official Master XDC
## ============================================================================

## --------------------------------------------------------------------------
## 100 MHz System Clock
## --------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN R4 IOSTANDARD LVCMOS33} [get_ports CLK100MHZ]
# [removed] clk_wiz_0 IP already defines the CLK100MHZ input clock (avoids Constraints 18-1055/18-1056)
# create_clock -period 10.000 -name sys_clk_pin -waveform {0.000 5.000} [get_ports CLK100MHZ]

## --------------------------------------------------------------------------
## Reset Button (active-low)
## --------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN G4 IOSTANDARD LVCMOS15} [get_ports CPU_RESETN]

## --------------------------------------------------------------------------
## HDMI TX
## --------------------------------------------------------------------------
## Clock
set_property -dict {PACKAGE_PIN T1 IOSTANDARD TMDS_33} [get_ports HDMI_TX_CLK_P]
set_property -dict {PACKAGE_PIN U1 IOSTANDARD TMDS_33} [get_ports HDMI_TX_CLK_N]

## Data Channel 0
set_property -dict {PACKAGE_PIN W1  IOSTANDARD TMDS_33} [get_ports {HDMI_TX_P[0]}]
set_property -dict {PACKAGE_PIN Y1  IOSTANDARD TMDS_33} [get_ports {HDMI_TX_N[0]}]

## Data Channel 1
set_property -dict {PACKAGE_PIN AA1 IOSTANDARD TMDS_33} [get_ports {HDMI_TX_P[1]}]
set_property -dict {PACKAGE_PIN AB1 IOSTANDARD TMDS_33} [get_ports {HDMI_TX_N[1]}]

## Data Channel 2
set_property -dict {PACKAGE_PIN AB3 IOSTANDARD TMDS_33} [get_ports {HDMI_TX_P[2]}]
set_property -dict {PACKAGE_PIN AB2 IOSTANDARD TMDS_33} [get_ports {HDMI_TX_N[2]}]

## --------------------------------------------------------------------------
## PS/2 Keyboard
## --------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN W17 IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports PS2_CLK]
set_property -dict {PACKAGE_PIN N13 IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports PS2_DATA]

## --------------------------------------------------------------------------
## UART TX
## --------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN AA19 IOSTANDARD LVCMOS33} [get_ports uart_tx]

## --------------------------------------------------------------------------
## LEDs
## --------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN T14 IOSTANDARD LVCMOS25} [get_ports {LED[0]}]
set_property -dict {PACKAGE_PIN T15 IOSTANDARD LVCMOS25} [get_ports {LED[1]}]
set_property -dict {PACKAGE_PIN T16 IOSTANDARD LVCMOS25} [get_ports {LED[2]}]
set_property -dict {PACKAGE_PIN U16 IOSTANDARD LVCMOS25} [get_ports {LED[3]}]
set_property -dict {PACKAGE_PIN V15 IOSTANDARD LVCMOS25} [get_ports {LED[4]}]
set_property -dict {PACKAGE_PIN W16 IOSTANDARD LVCMOS25} [get_ports {LED[5]}]
set_property -dict {PACKAGE_PIN W15 IOSTANDARD LVCMOS25} [get_ports {LED[6]}]
set_property -dict {PACKAGE_PIN Y13 IOSTANDARD LVCMOS25} [get_ports {LED[7]}]

## --------------------------------------------------------------------------
## CDC False Path (pixel ↔ sys 클럭 도메인 간 동기화된 경로)
## --------------------------------------------------------------------------
## set_false_path -from [get_clocks -of_objects [get_pins pll_inst/clk_out1]] -to [get_clocks -of_objects [get_ports CLK100MHZ]]
## set_false_path -from [get_clocks -of_objects [get_ports CLK100MHZ]] -to [get_clocks -of_objects [get_pins pll_inst/clk_out1]]
# [get_ports CLK100MHZ]는 pll_inst 입력 클럭이지 sys_clk(pll_inst/clk_out3)이 아닙니다.
# 결과적으로 ① TIMING-47 경고 2건이 발생하고, ② 정작 pixel_clk(clk_out1) → sys_clk(clk_out3) 구간의 cdc_fifo/mem_reg → cpu/EXR_* 경로 228개가 그대로 타이밍 검사되어 WNS = +0.765 ns로 빡빡하게 placer/router 리소스를 소모하고 있습니다.

set clk_pix [get_clocks -of_objects [get_pins pll_inst/clk_out1]]
set clk_sys [get_clocks -of_objects [get_pins pll_inst/clk_out3]]

# ps2_cdc_fifo Gray-code pointer synchronizers
set_max_delay -datapath_only -from $clk_pix -to [get_pins cdc_fifo/wr_gray_rd_sync1_reg[*]/D] 10.0
set_max_delay -datapath_only -from $clk_sys -to [get_pins cdc_fifo/rd_gray_wr_sync1_reg[*]/D] 10.0

# ps2_cdc_fifo payload (rd_empty 해제 후에만 read되므로 CDC 경로 제한)
set_max_delay -datapath_only -from [get_cells -hier -filter {NAME =~ cdc_fifo/mem_reg*}] -to $clk_sys 10.0

## --------------------------------------------------------------------------
## Configuration
## --------------------------------------------------------------------------
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE 33 [current_design]
set_property CONFIG_MODE SPIx4 [current_design]
set_false_path -to [get_pins mem_ready_sync/calib_sync_reg[0]/D]
set_false_path -from [get_ports {CPU_RESETN PS2_CLK PS2_DATA}]
set_false_path -to   [get_ports {LED[*] uart_tx PS2_CLK PS2_DATA}]