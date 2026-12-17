# 메모리 블록 통합 연결표

통합용 메모리 Block Design(`design_1_integ.tcl`, 클럭 입력 버전)을 SoC TOP(`54F8SP_SoC_TOP.v`)에 넣을 때의 연결 정리.

- 기준 브랜치: `develop` (#51), 캐시 통합은 `feat/data_cache_integration` (RV32)
- 메모리 블록 wrapper: `design_1_wrapper` (포트 85개, AXI ID 신호 없음)
- 주소: S00, S01 모두 0x8000_0000 ~ 0x9FFF_FFFF (512MB), D-cache의 DDR 영역과 같음

---

## 1. 클럭 · 리셋

| wrapper 포트 | 방향 | SoC TOP 신호 | 비고 |
| --- | --- | --- | --- |
| `cpu_clk` | 입력 | `sys_clk` (`clk_wiz_0` `clk_out3`, 100MHz) | 코어·캐시와 같은 클럭. SmartConnect `aclk`, MIG `sys_clk_i`로 들어감 |
| `clk_ref_200` | 입력 | `clk_ref_200` (`clk_wiz_0` `clk_out4`, 200MHz, 새로 추가) | MIG IDELAYCTRL 기준 클럭 |
| `pll_locked` | 입력 | `pll_locked` (`clk_wiz_0` `locked`) | `rst_cpu`의 `dcm_locked` |
| `reset` | 입력 | `CPU_RESETN` | active-low 그대로 (반전하지 않음) |
| `init_calib_complete_0` | 출력 | `MemoryReadySync`의 `init_calib_complete` | 동기화 후 CPU 리셋 해제 조건 |

## 2. S01 ↔ D-cache (`data_cache_m_axi_*`)

| wrapper 포트 | 방향 | D-cache 신호 / 값 |
| --- | --- | --- |
| `S01_AXI_0_awaddr[31:0]` | 입력 | `data_cache_m_axi_awaddr` |
| `S01_AXI_0_awlen[7:0]` | 입력 | `data_cache_m_axi_awlen` |
| `S01_AXI_0_awsize[2:0]` | 입력 | `data_cache_m_axi_awsize` |
| `S01_AXI_0_awburst[1:0]` | 입력 | `data_cache_m_axi_awburst` |
| `S01_AXI_0_awvalid` | 입력 | `data_cache_m_axi_awvalid` |
| `S01_AXI_0_awready` | 출력 | `data_cache_m_axi_awready` |
| `S01_AXI_0_awcache[3:0]` | 입력 | 상수 `4'b0011` |
| `S01_AXI_0_awprot[2:0]` | 입력 | 상수 `3'b000` |
| `S01_AXI_0_awlock[0:0]` | 입력 | 상수 `1'b0` |
| `S01_AXI_0_awqos[3:0]` | 입력 | 상수 `4'b0000` |
| `S01_AXI_0_wdata[63:0]` | 입력 | `data_cache_m_axi_wdata` |
| `S01_AXI_0_wstrb[7:0]` | 입력 | `data_cache_m_axi_wstrb` |
| `S01_AXI_0_wlast` | 입력 | `data_cache_m_axi_wlast` |
| `S01_AXI_0_wvalid` | 입력 | `data_cache_m_axi_wvalid` |
| `S01_AXI_0_wready` | 출력 | `data_cache_m_axi_wready` |
| `S01_AXI_0_bresp[1:0]` | 출력 | `data_cache_m_axi_bresp` |
| `S01_AXI_0_bvalid` | 출력 | `data_cache_m_axi_bvalid` |
| `S01_AXI_0_bready` | 입력 | `data_cache_m_axi_bready` |
| `S01_AXI_0_araddr[31:0]` | 입력 | `data_cache_m_axi_araddr` |
| `S01_AXI_0_arlen[7:0]` | 입력 | `data_cache_m_axi_arlen` |
| `S01_AXI_0_arsize[2:0]` | 입력 | `data_cache_m_axi_arsize` |
| `S01_AXI_0_arburst[1:0]` | 입력 | `data_cache_m_axi_arburst` |
| `S01_AXI_0_arvalid` | 입력 | `data_cache_m_axi_arvalid` |
| `S01_AXI_0_arready` | 출력 | `data_cache_m_axi_arready` |
| `S01_AXI_0_arcache[3:0]` | 입력 | 상수 `4'b0011` |
| `S01_AXI_0_arprot[2:0]` | 입력 | 상수 `3'b000` |
| `S01_AXI_0_arlock[0:0]` | 입력 | 상수 `1'b0` |
| `S01_AXI_0_arqos[3:0]` | 입력 | 상수 `4'b0000` |
| `S01_AXI_0_rdata[63:0]` | 출력 | `data_cache_m_axi_rdata` |
| `S01_AXI_0_rresp[1:0]` | 출력 | `data_cache_m_axi_rresp` |
| `S01_AXI_0_rlast` | 출력 | `data_cache_m_axi_rlast` |
| `S01_AXI_0_rvalid` | 출력 | `data_cache_m_axi_rvalid` |
| `S01_AXI_0_rready` | 입력 | `data_cache_m_axi_rready` |

상수값의 의미
- `cache = 4'b0011`: Normal, Non-cacheable, Bufferable. Xilinx IP에 주는 일반적인 기본값 (테스트벤치에서도 사용)
- `prot = 3'b000`: 일반(비특권), 보안, 데이터 접근
- `lock = 0`: 일반 접근 (배타적 접근 없음)
- `qos = 0`: 우선순위 지정 없음

## 3. S00 ↔ I-cache (`InstructionCache`의 `m_axi_*`)

I-cache는 읽기 전용이라 AR, R 채널만 있다. I-cache가 코어에 들어오기 전까지는 S00 전체를 "아무 요청도 하지 않음" 상태로 묶어 둔다.

| wrapper 포트 | I-cache 연결 후 | I-cache 연결 전 |
| --- | --- | --- |
| `S00_AXI_0_araddr[31:0]` | `m_axi_araddr` | `32'd0` |
| `S00_AXI_0_arlen[7:0]` | `m_axi_arlen` | `8'd0` |
| `S00_AXI_0_arsize[2:0]` | `m_axi_arsize` | `3'd0` |
| `S00_AXI_0_arburst[1:0]` | `m_axi_arburst` | `2'd0` |
| `S00_AXI_0_arvalid` | `m_axi_arvalid` | `1'b0` |
| `S00_AXI_0_arready` | `m_axi_arready` | 연결 안 함 |
| `S00_AXI_0_rdata[63:0]` | `m_axi_rdata` | 연결 안 함 |
| `S00_AXI_0_rlast` | `m_axi_rlast` | 연결 안 함 |
| `S00_AXI_0_rvalid` | `m_axi_rvalid` | 연결 안 함 |
| `S00_AXI_0_rresp[1:0]` | 연결 안 함 (I-cache에 없음) | 연결 안 함 |
| `S00_AXI_0_rready` | `m_axi_rready` | `1'b1` |
| `S00_AXI_0_ar{cache,prot,lock,qos}` | 상수 (S01과 같음) | 상수 (S01과 같음) |
| `S00_AXI_0_aw*`, `S00_AXI_0_w*` 입력 | 0 (`awvalid = 0`, `wvalid = 0`) | 0 |
| `S00_AXI_0_bready` | `1'b1` | `1'b1` |
| `S00_AXI_0_awready`, `wready`, `bresp`, `bvalid` 출력 | 연결 안 함 | 연결 안 함 |

## 4. DDR3 핀

`ddr3_sdram_*` 15개(addr, ba, cas_n, ck_n, ck_p, cke, dm, dq, dqs_n, dqs_p, odt, ras_n, reset_n, we_n)는 SoC TOP의 최상위 포트로 그대로 끌어낸다. 핀 위치와 I/O 규격은 MIG IP가 만드는 제약 파일이 지정하므로 XDC에 따로 적지 않는다. 최상위 포트 이름은 바꿔도 되지만 wrapper와 1:1로 연결해야 한다.

## 5. SoC TOP 변경 예시 (RV32, 초안)

```verilog
// (1) clk_wiz_0: clk_out4 200MHz 추가 (IP 설정에서 출력 추가 후)
wire clk_ref_200;

clk_wiz_0 pll_inst (
    .clk_in1  (CLK100MHZ),
    .clk_out1 (pixel_clk),
    .clk_out2 (serial_clk),
    .clk_out3 (sys_clk),
    .clk_out4 (clk_ref_200),
    .reset    (~CPU_RESETN),
    .locked   (pll_locked)
);

// (2) DDR3 보정 완료를 sys_clk로 동기화
wire mem_init_calib_complete;
wire memory_ready;

MemoryReadySync mem_ready_sync (
    .clk                 (sys_clk),
    .pll_locked          (pll_locked),
    .init_calib_complete (mem_init_calib_complete),
    .memory_ready        (memory_ready)
);

// (3) 보정이 끝날 때까지 CPU를 리셋에 묶어 둠
//     기존 sys_reset 대신 cpu_reset을 cpu_clk_enable 생성과 코어 reset에 사용
wire cpu_reset = sys_reset | ~memory_ready;

// (4) 메모리 블록
design_1_wrapper u_mem (
    .cpu_clk     (sys_clk),
    .clk_ref_200 (clk_ref_200),
    .pll_locked  (pll_locked),
    .reset       (CPU_RESETN),
    .init_calib_complete_0 (mem_init_calib_complete),

    // S01 <-> D-cache (2번 표)
    .S01_AXI_0_awaddr  (data_cache_m_axi_awaddr),
    // ... 나머지 S01 신호
    .S01_AXI_0_awcache (4'b0011),
    .S01_AXI_0_awprot  (3'b000),
    .S01_AXI_0_awlock  (1'b0),
    .S01_AXI_0_awqos   (4'b0000),
    // ... ar 쪽 상수도 동일

    // S00: I-cache 연결 전 묶어 두기 (3번 표)
    .S00_AXI_0_arvalid (1'b0),
    .S00_AXI_0_awvalid (1'b0),
    .S00_AXI_0_wvalid  (1'b0),
    .S00_AXI_0_rready  (1'b1),
    .S00_AXI_0_bready  (1'b1),
    // ... 나머지 S00 입력은 0

    // DDR3 핀 (4번)
    .ddr3_sdram_addr (ddr3_sdram_addr),
    // ... 나머지 ddr3_sdram_*
);
```

## 6. 회의에서 확인할 것

- 통합 방식: 위처럼 RTL TOP에 wrapper 인스턴스 (권장) / 전체 Block Design
- `cpu_reset`을 코어 외 다른 블록(MMIO, CLINT 등)에도 적용할지, 코어만 적용할지
- I-cache 연결 시점과 그 전까지 명령어를 BRAM(`Instruction_Memory`)에서 가져오는지
- 부팅 시 DDR3에 코드·데이터를 어떻게 올릴지 (DDR3는 전원 인가 시 비어 있음)
- RV64 TOP(`72F8SP_SoC_TOP.v`)도 같은 방식으로 할지
