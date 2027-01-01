# RV32 SoC 타이밍 개선 패치 기록 (Timing Closure Log)

- **대상 프로젝트**: `FPGA/SoCs/RV32/Piveline.xpr` (`xc7a200t-sbg484-1`, Vivado 2025.2)
- **목표**: `sys_clk` (`clk_out3_clk_wiz_0`, 100 MHz) 도메인 Setup Timing Violation 해소 및 Methodology 경고 정리

---

## 1. 수정 전 구현(Impl) 리포트 분석

기준 리포트:
- `Piveline.runs/impl_1/RV32IM54F8SPSoCTOP_timing_summary_postroute_physopted.rpt`
- `Piveline.runs/impl_1/RV32IM54F8SPSoCTOP_methodology_drc_routed.rpt`

### 1.1 타이밍 요약
| 항목 | 값 | 비고 |
|---|---:|---|
| **WNS (Setup)** | **-3.302 ns** | `clk_out3_clk_wiz_0` (100 MHz, 10.0 ns) 단일 도메인 |
| **TNS (Setup)** | **-10,850.226 ns** | Failing Endpoints: **5,069 / 55,873** |
| WHS / THS (Hold) | +0.031 ns / 0.000 ns | 전 도메인 MET |
| WPWS / TPWS (PW) | 0.000 ns / 0.000 ns | 전 도메인 MET |
| DDR3 / MIG 도메인 | 전부 MET | `clk_pll_i` WNS `+1.568 ns`, `clk_out1_clk_wiz_1` WNS `+1.759 ns` |
| `pixel_clk → sys_clk` | +0.765 ns (228 endpoints) | XDC CDC 제약 오타로 인해 불필요하게 타이트하게 검사됨 |

### 1.2 크리티컬 패스 원인
`TIMING-16` 상위 1,000건의 출발점을 집계한 결과 **100% 캐시에서 출발**했습니다.
- `cpu/instruction_pc_reg` / `cpu/instruction_cache`: **904건** (최악 `-3.302 ns`, Logic Level 15~16, 경로 지연 12.6~13.2 ns, **route 비중 74~76%**)
- `cpu/data_cache`: **96건** (최악 `-3.030 ns`)

최악 경로의 세부 구성 (~13.2 ns):
1. **전반부 (~6.5~7.1 ns)**: `instruction_pc` / `state` → `active_addr` MUX (`fo=96`) → **512-entry 비동기 읽기 `tag_ram_w0/w1`** (Distributed RAM + MUXF7 + MUXF8 + LUT6) → 18-bit 비교기 (`CARRY4`×2) → `fetch_hit` / `cpu_busy` (및 `lru_bit` `fo=553`)
2. **후반부 (~5.5~6.1 ns)**: `instruction_cache_cpu_busy` → `trap_hold` → `TrapController` 조합 FSM → `CSRFile` / `HazardUnit` / `ControlUnit`(`pc_stall`) → `data_memory/WEA`, `instruction_memory/ENARDEN`, `csr_read_out_reg/D`, `ex_ex2_register/R`, `clint/CE`

### 1.3 주요 Methodology DRC 경고
| Rule | 건수 | 원인 |
|---|---:|---|
| `SYNTH-5` | 216 | `tag_ram_w0/w1` 비동기 읽기로 Distributed RAM 강제 매핑 |
| `DPIR-1` | 111 | `Multiplier_WORD`의 DSP 입력/중간 레지스터에 비동기 리셋 연결 |
| `LUTAR-1` | 11 | `cpu_reset = sys_reset \| ~memory_ready` 및 `all_locked` LUT 출력이 비동기 `CLR` 구동 |
| `TIMING-47` | 2 | XDC에서 `CLK100MHZ`(입력 클럭)와 `clk_out1` 사이에 `set_false_path` 설정 |
| `TIMING-18` | 11 | `CPU_RESETN`, `LED[7:0]`, `uart_tx` 등 저속 비동기 포트 I/O 제약 누락 |
| `SYNTH-6` | 33 | 1-cycle BRAM 읽기를 위해 출력 레지스터 미사용 (의도된 구조, 무시 가능) |

---

## 2. Constraint (XDC) 수정 내역

대상 파일: `Piveline.srcs/constrs_1/imports/new/gmc_keyboard_lab01.xdc`

1. **잘못된 `CLK100MHZ ↔ clk_out1` `set_false_path` 제거 및 `ps2_cdc_fifo` 핀 단위 `set_max_delay -datapath_only` 적용**
   - 기존 `[get_ports CLK100MHZ]`는 PLL 입력 클럭이라 `sys_clk`(`pll_inst/clk_out3`)에 적용되지 않아 `TIMING-47` 경고가 발생하고, 정작 `cdc_fifo/mem_reg → cpu/EXR_*` 경로 228개가 그대로 타이밍 검사되고 있었습니다.
   - `clk_pix`(`pll_inst/clk_out1`)와 `clk_sys`(`pll_inst/clk_out3`) 사이의 Gray-code 동기화기(`wr_gray_rd_sync1_reg`, `rd_gray_wr_sync1_reg`) 및 `cdc_fifo/mem_reg*` 경로만 `set_max_delay -datapath_only 10.0`으로 명시했습니다.
2. **비동기 저속 I/O 포트 `set_false_path` 추가**
   - `CPU_RESETN`, `PS2_CLK`, `PS2_DATA`, `LED[*]`, `uart_tx`에 `set_false_path`를 추가했습니다.

---

## 3. RTL 수정 내역 (방법 A: 100 MHz 유지)

모든 RTL 수정은 `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/` 경로에 적용되었으며, **기존 파이프라인 및 캐시 동작 사이클을 1사이클도 변경하지 않습니다.**

### 3.1 `Instruction_Cache.v` — Tag/Valid 동기식 읽기 + LRU RAM화
- **문제**: `data_ram_w0/w1`은 이미 이전 사이클(`fetch_advance || state == STATE_RELOOKUP`)에 동기식으로 읽어 `read_data_w0/w1`에 저장하는 반면, `tag_ram_w0/w1`과 `valid_w0/w1`은 현재 사이클에 비동기로 읽어 크리티컬 패스 앞단에 ~4 ns를 추가하고 있었음. 또한 512-bit FF 배열인 `lru_bit`가 `fo=553` 팬아웃을 유발함.
- **수정**:
  - `tag_ram_w0/w1`에 `(* ram_style = "distributed" *)` 명시 후 `data_ram`과 동일한 `clk_enable && ram_read_enable` 시점에 `read_tag_w0/w1`, `read_valid_w0/w1`을 FF로 동기 캡처.
  - `STATE_FENCE` 시 `read_valid_w0/w1 <= 1'b0`으로 클리어하여 FENCE.I 이후 stale hit 방지.
  - `hit_w0/w1` 비교 시 `active_addr` MUX(`a_tag`)를 거치지 않고 `cpu_req_addr` 태그(`req_tag`)와 직접 비교.
  - `lru_bit` (512 FF + async reset)를 리셋 없는 `(* ram_style = "distributed" *) reg lru_ram [0:NUM_SETS-1]`로 변경하여 `fo=553` 팬아웃 제거 (`target_way_comb`는 양 way 모두 valid인 경우에만 LRU를 참조하며, 그 전에 반드시 refill 시 LRU가 기록되므로 리셋 불필요).
- **기대 효과**: 크리티컬 패스 약 **3.5~4.0 ns 단축**, `lru_bit` 팬아웃 및 라우팅 혼잡 대폭 감소.

### 3.2 `Data_Cache.v` — Tag/Meta 동기식 읽기 (Write-Bypass 포함)
- **문제**: `Instruction_Cache`와 동일하게 `data_ram`은 동기식인데 `tag_ram_w0/w1` 및 `meta_ram`은 비동기 읽기를 사용하여 `-3.030 ns` 경로(96건) 발생.
- **수정**:
  - `tag_ram_w0/w1`에 `(* ram_style = "distributed" *)` 명시.
  - `tag_read_enable = (state == STATE_RELOOKUP) || mem_advance` 시점에 `read_tag_w0/w1` 및 `read_meta`를 FF로 동기 캡처.
  - `read_meta` 정합성 보장:
    - `STATE_INIT` 동안 `read_meta <= 5'b00000` 유지 (초기화 직후 stale 값 방지).
    - 동일 set 백투백 접근 시 `meta_we && (meta_widx == tag_read_idx)` write-bypass 적용.
    - 2-phase store hit의 1번째 사이클(`mem_advance == 0` && `meta_we && state == STATE_IDLE`)에서도 `read_meta <= meta_wdata` 갱신하여 dirty 비트 유실 방지.
  - `STATE_IDLE`의 `hit_w0/w1`, `victim_tag_comb`, `mem_need_fsm`, `store_hit_write`는 `read_tag_w0/w1`, `read_meta`, `cpu_req_addr`만 직접 참조 (`STATE_SCAN`은 기존 `meta_ram`/`tag_ram` 사용).
- **기대 효과**: `data_cache` 출발 `-3.030 ns` 경로 해소.

### 3.3 `Multiplier_WORD.v` — DSP48E1 레지스터 패킹 허용 (`DPIR-1` 해소)
- **문제**: `abs_A_s1`, `abs_B_s1`, `prod_unsigned_s2`가 비동기 리셋(`posedge reset`) 블록에 포함되어 DSP48E1 내부 레지스터로 병합되지 못함 (`DPIR-1` 111건, `TIMING-16` 135건).
- **수정**: `stage`, `mul_busy`, `result_sign_s1/s2`, `prod_high/low`만 비동기 리셋 블록에 유지하고, 데이터패스 파이프라인 레지스터(`abs_A_s1`, `abs_B_s1`, `prod_unsigned_s2`)는 리셋 없는 `always @(posedge clk)` 블록으로 분리.

### 3.4 `54F8SP_SoC_TOP.v` & `Memory_Ready_Sync.v` — 조합 리셋 제거 (`LUTAR-1` 해소)
- **문제**: `cpu_reset = sys_reset | ~memory_ready`와 `all_locked = pll_locked & ref_locked`가 조합 LUT 출력으로 비동기 `CLR` 핀을 직접 구동 (`LUTAR-1` 11건, 글리치 위험).
- **수정**:
  - `54F8SP_SoC_TOP.v`: `cpu_reset`을 `sys_clk` FF 1단(`cpu_reset_reg`, `posedge sys_reset`으로 비동기 셋)으로 레지스터링.
  - `Memory_Ready_Sync.v`: `calib_sync` 리셋을 동기식(`always @(posedge clk) if (!pll_locked)`)으로 변경하고 초기값 `2'b00` 지정.

### 3.5 `ps2_cdc_fifo.v` — CDC 동기화기 속성 추가
- `wr_gray_rd_sync1/2`, `rd_gray_wr_sync1/2`에 `(* ASYNC_REG = "TRUE" *)` 속성 추가.

---

## 4. 시뮬레이션 검증 결과 (`iverilog` / `vvp`)

패치된 `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/` 파일들을 기존 테스트벤치로 직접 컴파일·검증했습니다.

| 테스트벤치 | 설정 | 결과 | 비고 |
|---|---|---|---|
| `Data_Cache_tb` | `NSETS=512`, `CACHE_EN=1` | **PASS: 37 / FAIL: 0** | Directed + 10,000 random ops + FENCE.I/INVAL |
| `Data_Cache_tb` | `NSETS=16`, `CACHE_EN=1` | **PASS: 37 / FAIL: 0** | Conflict-heavy 10,000 random ops |
| `Data_Cache_tb` | `NSETS=16`, `CACHE_EN=0` | **PASS / FAIL: 0** | Bypass 모드 검증 |
| `Instruction_cache_tb` | `NUM_SETS=512`, `CACHE_EN=1` | **PASS: 43 / FAIL: 0** | 81,789 fetches, 레퍼런스 모델 불일치 0건 |
| `Instruction_cache_tb` | `NUM_SETS=16`, `CACHE_EN=1` | **PASS: 43 / FAIL: 0** | 81,789 fetches, 불일치 0건 |
| `Instruction_cache_tb` | `NUM_SETS=16`, `CACHE_EN=0` | **PASS: 36 / FAIL: 0** | 81,656 fetches, bypass 모드 검증 |
| `RV32IM54F_8SP_dual_cache_tb` | 코어 + I$/D$ 동시 미스 | **PASS: 5 / FAIL: 0** | 18,296 cycles, both-busy 198 cycles |
| `RV32IM54F_8SP_data_cache_tb` | 코어 + D$ 통합 (3 rounds) | **원본 RTL과 100% 동일** | `hit` 페널티 0사이클(`310`/`297` 일치), `irq` 3건은 원본 RTL 기존 실패와 동일 |
| `Multiplier_WORD` (자체 TB) | Directed 6 + Random 200 | **PASS / FAIL: 0** | Signed/Unsigned 전 조합 검증 |

---

## 5. 후속 작업 및 참고 사항

1. **Vivado 재실행**: `synth_1` → `impl_1` 재실행 후 아래 항목 확인
   - `clk_out3_clk_wiz_0` WNS / TNS 및 Failing Endpoints
   - `Report Methodology`에서 `SYNTH-5`, `DPIR-1`, `LUTAR-1`, `TIMING-47` 해소 여부
2. **소폭 음수 슬랙이 남을 경우의 대안**:
   - **옵션 1**: 새 timing summary의 최악 경로 확인 후 `trap_hold` / `HazardUnit` 경로 추가 최적화
   - **옵션 2**: `clk_wiz_0`의 미사용 `clk_out4`를 활성화(예: 75~80 MHz)해 CPU + MMIO/CLINT/UART + SmartConnect `aclk`만 분리 (단, `clk_out3` 100 MHz는 MIG `sys_clk_i`와 `clk_wiz_1` 전용 유지, `clint.CLK_FREQ` 및 `UART_TX.BAUD_DIV` 조정 필요)
3. **소스 동기화 참고**: 본 패치는 `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/`에만 적용되었으며 `RTL/RV32/modules/`는 수정하지 않았습니다. 구현 결과 확인 후 필요 시 `RTL/RV32/modules/`로 반영하세요.

---

## 6. 2차 패치 (`.mem` 교체 후 `-0.147 ns` 71개 경로 해소)

`.mem`을 `firmware_RV32_Rheal_ddr.mem`으로 교체해 재구현한 결과 `WNS = -0.147 ns` (`TNS = -4.454 ns`, 71 endpoints)가 발생했고, 상위 10개 경로를 분석해 5개 파일에 추가 패치를 적용했습니다.

| 대상 파일 | 해소 경로 | 수정 내용 |
|---|---|---|
| `IF_IO_Register.v` | Path #1~#6 (`-0.147 ns`, `est_target_reg[*]/R`) | `est_target <= branch_target`를 `flush`/`IF_IO_stall` 체인에서 분리해 `if (branch_estimation)`으로 직접 캡처 (`est_pending=1`인 동안 `branch_estimation=0`이므로 동작 동일) |
| `Instruction_Memory.v` | Path #7, #8, #10 (`-0.140 ns`, `instruction_reg_*/RSTRAMB`) | 중복 `if (rom_access) ... else rom_read_data <= 0` 제거 (`DataMemory`가 `rom_access_r`로 이미 마스킹하므로 BRAM `RSTRAMB` 경로 제거) |
| `MMIO_Interface.v` | Path #9 (`-0.114 ns`, `MEM_alu_result → EX_src_B`) | `mmio_read_data` 읽기 MUX를 32비트 주소 비교기 대신 4비트(`address[28]`, `address[17:16]`, `address[2]`)로 단순화 (`RV32IM54F_8SP`가 `mmio_hit_reg`로 이미 영역 필터링; 쓰기 경로는 32비트 유지) |
| `RV32IM54F_8SP.v` | `dc_write_pending → CSRFile`, `DataMemory/WEA` | ① `dc_write_pending`에서 불필요한 `MEM_memory_read`/`mem_misaligned` 제거 ② `data_memory_address`가 통합 `write_done` 대신 `data_memory_write_done`만 참조하도록 분리 |
| `Data_Cache.v` | `data_ram/DIADI[*]` (`fo=62`) | `data_waddr`/`data_wdata` MUX를 `store_hit_write` 대신 `(state == STATE_IDLE)`로 단순화 (`data_we_w0/w1`이 쓰기를 이미 게이팅) |

- **2차 패치 시뮬레이션 검증**: `Data_Cache_tb` (PASS 37/0), `RV32IM54F_8SP_dual_cache_tb` (PASS 5/0, 18,296 cycles 동일), `RV32IM54F_8SP_data_cache_tb` (원본과 1사이클 단위 동일), `MMIO_Interface` 문법 검사 통과.

### 최종 Vivado 구현(Post-Route PhysOpt) 결과
| 항목 | 수정 전 | 1차 패치 후 | **2차 패치 후 (최종)** |
|---|---:|---:|---:|
| **WNS (Setup)** | `-3.302 ns` | `-0.001 ns` | **`+0.047 ns` (MET)** |
| **TNS (Setup)** | `-10,850.226 ns` | `-0.001 ns` | **`0.000 ns` (MET)** |
| **Failing Endpoints** | `5,069` | `1` | **`0 / 56,097`** |
| **WHS / THS (Hold)** | `+0.031 ns / 0` | `+0.023 ns / 0` | **`+0.037 ns / 0.000 ns` (MET)** |
| **WPWS / TPWS** | `0.000 ns / 0` | `0.000 ns / 0` | **`0.000 ns / 0.000 ns` (MET)** |

