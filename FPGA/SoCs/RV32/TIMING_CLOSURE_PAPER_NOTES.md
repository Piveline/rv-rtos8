# RV32IM 8-Stage Pipelined SoC (with L1 I$/D$ & DDR3) 100 MHz FPGA Timing Closure — 전체 분석·사고 흐름 및 최적화 기록

> **문서 목적**: 논문 작성(Implementation / Timing Closure / Evaluation / Architecture 섹션)에 바로 활용할 수 있도록, 초기 타이밍 위반 진단부터 설계 의사결정(트레이드오프 검토), 1·2차 RTL 및 XDC 최적화, 정합성 엣지 케이스 증명, 시뮬레이션 검증, ROM-to-DDR3 부트스트랩 분석, 최종 정량 결과까지 전 과정을 사고의 흐름대로 빠짐없이 정리한 기술 기록입니다.

---

## 1. 타겟 시스템 및 구현 환경

| 항목 | 사양 |
|---|---|
| **타겟 FPGA / 보드** | Xilinx Artix-7 `XC7A200T-1SBG484C` (Speed Grade `-1`) / Digilent Nexys Video |
| **EDA 툴** | AMD/Xilinx Vivado v.2025.2 (Linux x86_64) |
| **합성 / 구현 전략** | `synth_1`: Flow_PerfOptimized_high / `impl_1`: `Performance_ExplorePostRoutePhysOpt` (`phys_opt_design` 및 `post_route_phys_opt_design` `AggressiveExplore`) |
| **프로세서 코어** | `RV32IM54F8SP` — 8-Stage Pipeline (IF–IO–ID–EXR–EX–EX2/BR–MEM–WB), Branch Predictor, M-Extension (3-stage DSP Multiplier + Divider), CSR/Trap/CLINT |
| **메모리 계층** | - Boot ROM (`InstructionMemory`, `0x0000_0000`, 32 KB BRAM)<br>- On-Chip RAM (`DataMemory`, `0x1000_0000`, 64 KB Byte-banked BRAM)<br>- L1 I-Cache (`0x8000_0000~0x9FFF_FFFF`, 32 KB, 2-Way, 32B Line, 512 Sets, True LRU, AXI4 64-bit)<br>- L1 D-Cache (`0x8000_0000~0x9FFF_FFFF`, 32 KB, 2-Way, 32B Line, 512 Sets, True LRU, Write-Back/Write-Allocate, AXI4 64-bit)<br>- External DDR3 SDRAM (MIG 7-Series + AXI SmartConnect, 400 MHz PHY / 100 MHz UI) |
| **주변장치** | MMIO Interface (CLINT 1 ms Timer, UART TX 115200 bps, Dual-Port Text VRAM 80×30 + VGA/HDMI TMDS via `rgb2dvi`, PS/2 Keyboard + Async Gray-code CDC FIFO) |
| **클럭 도메인 구성** | `CLK100MHZ` (100 MHz 입력) → `clk_wiz_0` 생성:<br>- `clk_out1` (`pixel_clk`): 25 MHz (40.0 ns)<br>- `clk_out2` (`serial_clk`): 125 MHz (8.0 ns, HDMI TMDS)<br>- `clk_out3` (`sys_clk`): **100 MHz (10.0 ns)** — CPU, I$/D$, MMIO, SmartConnect `aclk`, MIG `sys_clk_i`, `clk_wiz_1` 입력<br>→ `clk_wiz_1`: `clk_ref_200` 200 MHz (MIG IDELAYCTRL)<br>→ MIG PLL: `ui_clk` (`clk_pll_i`) 100 MHz, `mem_refclk` 400 MHz, `freq_refclk` 800 MHz |

---

## 2. 0단계: 초기 구현 리포트 진단 및 근본 원인 규명

### 2.1 초기 구현 상태 (Baseline, 캐시·DDR3 통합 직후)
- **Setup Timing**: **WNS = `-3.302 ns`**, **TNS = `-10,850.226 ns`**, **Failing Endpoints = `5,069 / 55,873`**
  - 환산 유효 동작 주파수: $F_{\max} \approx \frac{1}{10.0 + 3.302\text{ ns}} \approx \mathbf{75.2\text{ MHz}}$ (목표 100 MHz 대비 -24.8% 미달)
- **Hold / Pulse Width Timing**: WHS = `+0.031 ns` (THS = `0.000 ns`), WPWS = `0.000 ns` (TPWS = `0.000 ns`) — **모두 MET**
- **클럭 도메인별 분해 (사고 과정 1: 문제 범위 격리)**:
  - `clk_out1_clk_wiz_0` (25 MHz): WNS `+27.823 ns` (0 failing)
  - `clk_out1_clk_wiz_1` (200 MHz): WNS `+1.759 ns` (0 failing)
  - `clk_pll_i` (MIG UI 100 MHz): WNS `+1.568 ns` (0 failing)
  - MIG PHY/ISERDES/OSERDES 전 클럭: 0 failing
  - **`clk_out3_clk_wiz_0` (CPU 100 MHz) 단일 Intra-Clock 도메인에만 5,069개 위반 100% 집중**
  - **결론**: DDR3/MIG나 CDC가 아니라 **CPU 코어 + 캐시 단일 클럭 내부의 조합 지연**이 문제의 본질.

### 2.2 실패 경로 전수 분석 (사고 과정 2: 5,069개 경로의 공통 병목 추출)
단순히 최악 10개 경로만 보지 않고, `report_methodology`의 `TIMING-16` (Large Setup Violation, 상한 1,000건) 전체를 출발 모듈(Source)과 도착 모듈(Destination) 기준으로 집계했다.

| 출발점 (Source Module) | `TIMING-16` 건수 (1,000건 중) | 최악 Slack | 비고 |
|---|---:|---:|---|
| `cpu/instruction_pc_reg[5]` | **689건** | `-3.458 ns` (routed) / `-3.302 ns` (physopt) | I-Cache 인덱스 주소 |
| `cpu/instruction_cache/state_reg` | **215건** | `-3.299 ns` | I-Cache FSM 상태 (`active_addr` MUX 선택) |
| `cpu/data_cache/state_reg` | **96건** | `-3.030 ns` | D-Cache FSM 상태 (`active_addr` MUX 선택) |
| 기타 모듈 | **0건** | — | — |

**핵심 발견**: 1,000건 중 **100%가 I-Cache 또는 D-Cache의 태그 조회 경로에서 출발**하고 있었다.

#### 최악 경로(Path #1, `-3.302 ns`, Logic Level 15, 총 Data Path Delay `12.592 ns`) 해부
- Logic Delay: `3.248 ns` (25.8%) / **Route Delay: `9.344 ns` (74.2%)**
- 경로를 전반부와 후반부로 나누어 지연을 측정:

```text
[전반부: 약 6.5 ~ 7.1 ns — 10 ns 주기의 65~71%를 태그 히트 판정만으로 소진]
instruction_pc_reg / state_reg (FDCE, 0.456 ns)
  ─▶ LUT5: active_addr = fetch_check_state ? cpu_req_addr : latched_addr (fo=96, route 1.27 ns)
  ─▶ RAMS64E + MUXF7 + MUXF8 + LUT6: 512-entry 비동기 읽기 tag_ram_w0/w1 (Distributed LUTRAM)
  ─▶ LUT6 + CARRY4 × 2: 18-bit Tag 비교기 (tag_ram[a_idx] == a_tag)
  ─▶ LUT6/LUT4: hit_w0/w1, fetch_hit, cpu_busy (lru_bit[511]_i_2 팬아웃 fo=553!)

[후반부: 약 5.5 ~ 6.1 ns — 캐시 스톨이 트랩·해저드·CSR·메모리 제어로 전파]
instruction_cache_cpu_busy
  ─▶ trap_hold = instruction_cache_cpu_busy || data_cache_fence_i_req
  ─▶ TrapController 조합 FSM (trap_done, trap_csr_access, csr_trap_address)
  ─▶ HazardUnit / ControlUnit (IF_IO_stall..EX_MEM_stall, pc_stall, EX_EX2_flush)
  ─▶ 도착점: data_memory/WEA (-3.302 ns), instruction_memory/ENARDEN (-3.299 ns),
            csr_file/csr_read_out_reg/D (-3.299 ns, 386건), ex_ex2_register/R (-3.276 ns),
            clint/mtime_reg/CE, alu/multiplier_word/CE 등
```

### 2.3 동반된 Methodology DRC 및 XDC 결함 진단
| Rule | 초기 건수 | 진단 내용 |
|---|---:|---|
| `SYNTH-5` | 216 | `tag_ram_w0/w1` (I$/D$ 각 512×18 bit)이 비동기 읽기로 기술되어 BRAM 추론 불가 → Distributed RAM 강제 매핑 |
| `DPIR-1` | 111 | `Multiplier_WORD`의 `abs_A_s1`, `abs_B_s1`, `prod_unsigned_s2`가 비동기 리셋(`posedge reset`)을 사용해 DSP48E1 내부 파이프라인 레지스터(동기 리셋 전용)로 병합 불가 |
| `LUTAR-1` | 11 | `cpu_reset = sys_reset \| ~memory_ready`와 `all_locked = pll_locked & ref_locked`가 조합 LUT 출력을 3,181개 FF의 비동기 `CLR`에 직접 연결 (글리치 리셋 위험) |
| `TIMING-47` | 2 | XDC에서 `[get_ports CLK100MHZ]`와 `pll_inst/clk_out1` 사이에 `set_false_path` 선언 (오타: 입력 클럭 `CLK100MHZ`를 `sys_clk`로 착각) → 정작 `pixel_clk → sys_clk` CDC 경로 228개(`ps2_cdc_fifo/mem_reg → cpu/EXR_*`)가 `WNS = +0.765 ns`로 불필요하게 빡빡하게 검사됨 |
| `TIMING-18` | 11 | `CPU_RESETN`, `LED[7:0]`, `uart_tx` 등 저속 비동기 포트 I/O 제약 미지정 |
| `SYNTH-6` | 33 | 1-cycle BRAM 읽기를 위해 출력 레지스터(`DO_REG`)를 의도적으로 미사용 (정상, 무시 가능) |

---

## 3. 설계 공간 탐색 및 전략적 의사결정 (사고 과정 3)

초기 진단을 바탕으로 가능한 해결 접근법 3가지를 비교 검토했다.

### 대안 1: XDC Constraint 예외(`set_false_path` / `set_multicycle_path`)만으로 해결? → **기각**
- **검토 결과**: `TIMING-47`과 `TIMING-18`을 수정해도 이는 이미 MET 상태인 `pixel_clk ↔ sys_clk` (`+0.765 ns`)와 저속 I/O만 정리할 뿐, `-3.302 ns` 위반 5,069건은 **전부 실제 1-cycle CPU 제어/스톨 경로**이다.
- 여기에 `set_false_path`나 `set_multicycle_path`를 걸면 STA 숫자만 통과할 뿐 실제 보드에서 캐시 미스/히트 전환 시 파이프라인 레지스터가 깨져 하드웨어 오동작이 발생한다.
- 또한 Vivado `phys_opt_design -directive Explore`를 이미 적용한 상태에서 `-3.466 ns → -3.302 ns`(0.164 ns 개선)에 그쳤으므로, 구현 전략 변경만으로도 3.3 ns 극복은 불가능하다.

### 대안 2: CPU 클럭 주파수 하향 (예: 100 MHz → 66.7~70 MHz) → **보류 (Fallback)**
- **주의점 발견**: `sys_clk`(`clk_wiz_0/clk_out3`, 100 MHz)은 CPU뿐 아니라 **`u_mem` 내 MIG `sys_clk_i` (100 MHz 고정 요구)**와 **`clk_wiz_1` (`clk_ref_200` 생성)**에도 동시에 공급된다. 따라서 `clk_out3` 주파수만 낮추면 DDR3 PHY가 깨진다.
- 주파수를 낮추려면 `clk_wiz_0`의 미사용 `clk_out4`를 별도 생성해 CPU + 주변장치 + SmartConnect `aclk`에만 공급하고(`SmartConnect`는 `aclk ↔ ui_clk` 비동기 CDC 지원), `clint.CLK_FREQ` 및 `UART_TX.BAUD_DIV`를 재조정해야 한다.
- 성능(100 MHz 목표)을 유지하면서 해결할 수 있는지 RTL 최적화를 우선 검토하기로 결정.

### 대안 3: Zero-Cycle-Penalty RTL 미세 구조 최적화 (100 MHz 유지) → **채택 (방법 A)**
- **핵심 통찰**: `Instruction_Cache.v`와 `Data_Cache.v`의 `data_ram_w0/w1`은 **이미 1사이클 전(`fetch_advance` / `mem_advance` 또는 `STATE_RELOOKUP`)에 다음 접근 주소(`lookup_address`)로 동기식 읽기**를 수행해 `read_data_w0/w1`에 담아두고 있었다!
- 그럼에도 **`tag_ram_w0/w1`만 현재 사이클에 비동기 읽기**를 하고 있었기 때문에, 데이터 배열과 태그 배열의 타이밍 구조가 불균형했다.
- **결론**: `tag_ram` 및 메타데이터(`valid`/`meta`)도 `data_ram`과 **정확히 동일한 엣지에서 동기식 읽기로 전환**하면, **파이프라인 레이턴시(CPI)를 단 1사이클도 늘리지 않고** 크리티컬 패스 전반부 **3.5~4.0 ns**를 통째로 제거할 수 있다.

---

## 4. 1차 패치: 캐시 동기식 태그 읽기 + XDC/DRC 정리

### 4.1 핵심 설계 선택: Tag RAM을 BRAM vs Distributed RAM + Output FF?
Artix-7 `-1` 스피드 그레이드 기준 타이밍 계산:
- **기존 (Async 512×18 Distributed RAM + `active_addr` MUX)**:
  `FDCE(0.46) + LUT5(0.12) + net(fo=96, 1.27) + RAMS64E(0.12) + MUXF7(0.24) + MUXF8(0.10) + LUT6(0.32) + routes` $\approx \mathbf{4.5\text{ ns}}$ (비교기 진입 전)
- **옵션 A (Synchronous BRAM `RAMB18E1`, `DO_REG=0`)**:
  BRAM `CLK → DO` 지연이 약 **`2.45 ns`** → 비교기 진입 전 약 2.45 ns (약 2.0 ns 단축)
- **옵션 B (Distributed RAM + 출력 레지스터 `FDRE`, 채택)**:
  - 이전 사이클(IF 또는 EX2 단계, 타이밍 여유 충분)에 `lookup_idx`로 LUTRAM을 읽어 클럭 엣지에 일반 `FDRE`(`read_tag_w0/w1`)에 캡처.
  - 다음 사이클(IO 또는 MEM 단계, 크리티컬 패스) 시작 시 **`FDRE CLK → Q = 0.456 ns`**에서 바로 18-bit 비교기로 진입!
  - BRAM 대비 **~2.0 ns 추가 이득**, 기존 대비 **~3.5~4.0 ns 단축**.
  - `(* ram_style = "distributed" *)`를 명시함으로써 `SYNTH-5` 경고 216건도 동시에 제거.

### 4.2 `Instruction_Cache.v` 패치 및 정합성 증명
1. **동기식 Tag/Valid 캡처**:
   - `ram_read_enable = fetch_advance || (state == STATE_RELOOKUP)`, `tag_read_idx = (state == STATE_RELOOKUP) ? a_idx : lookup_idx`.
   - `data_ram_w0/w1`과 동일한 `always @(posedge clk)`에서 `read_tag_w0/w1 <= tag_ram_w0/w1[tag_read_idx]`, 별도 리셋 블록에서 `read_valid_w0/w1 <= valid_w0/w1[tag_read_idx]` 캡처.
2. **`active_addr` MUX 제거**:
   - `hit_w0/w1`, `fetch_hit`는 `STATE_IDLE`/`STATE_FENCE_WAIT`에서만 유효(`active_addr == cpu_req_addr`)하므로 `req_tag = cpu_req_addr[31:5+INDEX_BITS]`와 직접 비교.
3. **`lru_bit` 팬아웃(`fo=553`) 제거**:
   - 기존 512-bit 비동기 리셋 FF 벡터 `lru_bit`를 리셋 없는 `(* ram_style = "distributed" *) reg lru_ram [0:NUM_SETS-1]`으로 교체.
   - **안전성 증명**: `target_way_comb = read_valid_w0 ? (read_valid_w1 ? lru_ram[req_idx] : 1'b1) : 1'b0`이므로 양 way가 모두 valid일 때만 LRU를 읽는다. 두 번째 way가 valid가 되는 시점(`STATE_ALLOC_R` 마지막 beat)에 반드시 `lru_ram[a_idx] <= ~latched_target_way`가 먼저 기록되므로, 초기화되지 않은 값을 읽는 경우는 구조적으로 불가능하다.
4. **엣지 케이스 검증**:
   - **리셋 직후**: `reset` 시 `read_valid_w0/w1 <= 0`으로 클리어 → `read_tag`에 X/쓰레기 값이 있어도 무조건 Miss.
   - **Refill 완료 후**: `STATE_ALLOC_R` 마지막 beat에서 `tag_ram`/`valid` 갱신 → 반드시 `STATE_RELOOKUP` 진입 → `ram_read_enable = 1`로 새 `data`/`tag`/`valid`를 동시 재로딩 → 다음 사이클 `STATE_IDLE`에서 Hit.
   - **FENCE.I 무효화**: `STATE_FENCE` 중 `valid_w0/w1` 전체 클리어와 동시에 `read_valid_w0/w1 <= 0` 강제 클리어 → FENCE.I 직후 출력단에 남아있던 명령어가 stale hit하는 문제 원천 차단.

### 4.3 `Data_Cache.v` 패치 및 정합성 증명 (3가지 핵심 엣지 케이스)
`DataCache`는 Write-Back + 2-Phase Store Hit + `STATE_INIT` + `STATE_SCAN`이 있어 `InstructionCache`보다 엣지 케이스가 까다롭다. 사고 과정에서 아래 3가지를 사전에 포착해 반영했다:

1. **엣지 케이스 A — `STATE_INIT` 중 `mem_advance` 발생 시 Stale `read_meta`**:
   - 리셋 후 512사이클 동안 `STATE_INIT`이 `meta_ram`을 0으로 초기화한다. 초기화 완료 전 `mem_advance`가 발생하면 아직 0으로 지워지지 않은 엔트리가 `read_meta`에 들어갈 수 있고, `STATE_INIT → STATE_IDLE` 전환 시 `STATE_RELOOKUP`을 거치지 않는다.
   - **해결**: `if (state == STATE_INIT) read_meta <= 5'b00000;` — 초기화가 끝나는 시점에 `meta_ram` 전체가 0이므로 `read_meta`도 정확히 일치 (추가 사이클 0).
2. **엣지 케이스 B — 동일 Set 백투백(Back-to-Back) 접근 시 `meta_ram` Write-Read 충돌**:
   - 사이클 $T$에 MEM의 Hit 명령어가 `meta_ram[S]`(LRU/Dirty)를 갱신(`meta_we=1`)하는 바로 그 엣지에, EX2의 다음 명령어도 같은 set `S`로 진입(`mem_advance=1`, `lookup_idx == mem_idx`)할 수 있다.
   - **해결**: 1줄 Write-Bypass 추가:
     `wire [4:0] meta_read_next = (meta_we && (meta_widx == tag_read_idx)) ? meta_wdata : meta_ram[tag_read_idx];`
3. **엣지 케이스 C — 2-Phase Store Hit의 1번째 사이클 Dirty 비트 유실 방지**:
   - Store Hit의 1번째 MEM 사이클에서는 `store_hit_write=1`, `meta_we=1`(dirty=1 기록), `cpu_store_done=0` → `mem_advance=0`이다. 이때 `read_meta`를 갱신하지 않으면, 2번째 MEM 사이클(`store_written=1`)의 `meta_we`가 옛날 `read_meta`(dirty=0)를 기반으로 덮어써 dirty 비트가 사라진다!
   - **해결**: `else if (meta_we && (state == STATE_IDLE)) read_meta <= meta_wdata;`를 추가해 스톨 중에도 `read_meta`를 항상 최신 상태로 유지.
4. **`STATE_SCAN` (FENCE.I / INVAL) 분리**:
   - `STATE_IDLE`의 Hit/Victim 판정은 전부 `read_tag_w0/w1`, `read_meta`, `cpu_req_addr`만 직접 참조하고, `STATE_SCAN`만 기존 `meta_ram[scan_set]` / `tag_ram[scan_set]`을 사용하며, 스캔 종료 시 기존처럼 `STATE_RELOOKUP`을 거쳐 `read_tag`/`read_meta`를 자동 재로딩한다.

### 4.4 부가 RTL 및 XDC 패치 (Methodology 경고 해소)
- **`Multiplier_WORD.v` (`DPIR-1` 111건 해소)**: `abs_A_s1`, `abs_B_s1`, `prod_unsigned_s2`를 비동기 리셋 블록에서 분리해 리셋 없는 `always @(posedge clk)`로 이동 → DSP48E1 내부 파이프라인 레지스터 자동 패킹 (`stage`/`mul_busy` 제어 레지스터는 기존 비동기 리셋 유지).
- **`54F8SP_SoC_TOP.v` & `Memory_Ready_Sync.v` (`LUTAR-1` 11건 → 1건(MIG 내부))**: `cpu_reset = sys_reset | ~memory_ready`를 `sys_clk` FF 1단(`cpu_reset_reg`, `posedge sys_reset`으로 비동기 셋)으로 레지스터링하고, `MemoryReadySync`의 `calib_sync` 리셋을 동기식으로 변경.
- **`ps2_cdc_fifo.v`**: `wr_gray_rd_sync1/2`, `rd_gray_wr_sync1/2`에 `(* ASYNC_REG = "TRUE" *)` 속성 추가.
- **`gmc_keyboard_lab01.xdc` (`TIMING-47` 2→0, `TIMING-18` 11→1)**:
  - 잘못된 `CLK100MHZ ↔ pll_inst/clk_out1` `set_false_path` 제거.
  - `clk_pix` (`pll_inst/clk_out1`) ↔ `clk_sys` (`pll_inst/clk_out3`) 간 `ps2_cdc_fifo` Gray-code 동기화기 핀 및 payload(`cdc_fifo/mem_reg*`)에만 핀 단위 `set_max_delay -datapath_only 10.0` 적용.
  - 저속 비동기 I/O 포트(`CPU_RESETN`, `PS2_CLK`, `PS2_DATA`, `LED[*]`, `uart_tx`)에 `set_false_path` 적용.

### 4.5 1차 패치 결과
- **WNS**: `-3.302 ns` → **`-0.001 ns`** (**+3.301 ns 단축!**)
- **TNS**: `-10,850.226 ns` → **`-0.001 ns`**
- **Failing Endpoints**: **`5,069` → `1`**
- **Methodology DRC**: `DPIR-1` 111→**0**, `SYNTH-5` 216→**4** (`lru_ram` 의도적 LUTRAM), `LUTAR-1` 11→**1** (MIG IP 내부), `TIMING-47` 2→**0**, `TIMING-18` 11→**1** (MIG `ddr3_sdram_reset_n`), `TIMING-16` 1,000→**0**.
- *(참고: 열린 Implemented Design 메모리상에서 `phys_opt_design -directive AggressiveExplore` 1회 추가 실행만으로 WNS = `+0.001 ns`, 0 failing endpoints 즉시 달성 확인. 단, `.mem` 교체 시 재합성이 필요하며 마진이 1 ps로 극도로 얇아 배치 시드 변화에 취약함을 확인.)*

---

## 5. 2차 패치: DDR 펌웨어(`.mem`) 교체 후 노출된 잔여 경로 근본 해소

### 5.1 `.mem` 교체 및 ROM-to-DDR3 부트스트랩 구조 검증
실제 보드 검증용 펌웨어(`firmware_RV32_Rheal_ddr.mem`)를 `Instruction_Memory.v`에 연결해 재합성하기 전, 용량 및 부팅 구조를 기계어 수준에서 검증했다:
1. **용량 검증**: 디스크상 파일 크기는 ~56 KB이지만 ASCII 16진수 포맷(4B 워드 = 8 hex + `\n` = 9B)이므로 실제 내용은 **6,302워드 = 25,208 bytes (~24.6 KB)**이며, 32 KB(8,192워드) `InstructionMemory`에 **7.5 KB 여유**를 두고 적재됨을 확인.
2. **부트스트랩 동작 (실제 기계어 디스어셈블리 확인)**:
   - 외부 DDR3는 휘발성이므로 비트스트림에 초기값을 구울 수 없음 → Boot ROM(`0x0000_0000`, 96B 스텁)이 부팅 직후 실행.
   - `0x0000_0060 ~ 0x0000_6274` (25,112B)를 `lw`(InstructionMemory `rom_read_data` 포트) → `sw`(D-Cache 경유 DDR3 `0x8000_0000 ~ 0x8000_6218`)로 복사.
   - `0x8008_0000`부터 32B 간격 1,024회 더미 `lw`로 32 KB D-Cache dirty 라인 강제 write-back 후 **`fence.i`** 실행(하드웨어 D$ clean + I$ invalidate).
   - `jr 0x8000_0000`으로 DDR3 점프 → 이후부터 PC가 `0x8000_xxxx` 영역에 진입하여 I-Cache가 DDR3에서 FreeRTOS 본체(`sp=0x8010_0000`, `mtvec=0x8000_3500`, `.bss=0x8000_6220~0x8000_AE88`)를 fetch 및 실행.

### 5.2 `.mem` 교체 후 발생한 잔여 위반 진단 (`WNS = -0.147 ns`, 71 endpoints)
1차 패치 후 마진이 `+0.001 ns`로 얇았기 때문에, `.mem` 내용 변경에 따른 배치 시드 변화로 **`WNS = -0.147 ns` (`TNS = -4.454 ns`, 71 failing endpoints)**가 나타났다. 1차 패치 직후의 상위 10개 경로(`-0.001 ~ +0.021 ns`)와 `.mem` 교체 후의 상위 10개 경로(`-0.147 ~ -0.105 ns`)를 모두 해부한 결과, **총 5개의 불필요한 조합 의존성(False Structural Coupling)**이 남아있음이 드러났다.

| # | 노출된 최악 경로 | 원인 (불필요한 조합 결합) | 적용한 외과적 RTL 수정 (동작·사이클 100% 동일) |
|---|---|---|---|
| **1** | `IF_IO_Register/est_target_reg[24..31]/R`<br>(`-0.147 ns`, Path #1~#6) | `est_target <= branch_target`가 `if (flush \|\| (jump && !IF_IO_stall) \|\| branch_prediction_miss)` 분기 안에 묶여 있어, I-Cache → TrapController → D-Cache → `IF_IO_stall` 경로가 32비트 FF의 동기 리셋/인에이블에 직결됨 | `est_target` 캡처를 `if (branch_estimation)` 단일 조건으로 분리. (`est_pending=1`인 동안 `IO_instruction`이 NOP으로 유지되어 `branch_estimation=0`이 보장되므로 수학적 동치) |
| **2** | `InstructionMemory/instruction_reg_*/RSTRAMB`<br>(`-0.140 ns`, Path #7, #8, #10) | `rom_read_data`의 `if (rom_access) ... else rom_read_data <= 0` 구문이 BRAM 동기 리셋 핀 `RSTRAMB`를 생성하고 `EX_MEM_stall`과 결합됨 | `else rom_read_data <= 0` 제거 (`DataMemory.v`가 이미 `rom_access_r ? rom_read_data : 0`으로 마스킹하므로 완전 중복) |
| **3** | `MEM_alu_result → MMIO → EX_src_B_reg[1]/D`<br>(`-0.114 ns`, Path #9) | 코어가 이미 EX2에서 `mmio_hit_reg`를 사전 디코딩했음에도, `MMIO_Interface`가 MEM에서 32비트 전체 주소 비교기(5단 LUT)를 다시 수행해 포워딩 경로에 직렬 삽입됨 | 쓰기(`clint_we`, `uart_tx_start`, `vram_we`, `kb_ack`)는 32비트 디코딩 유지, 읽기(`mmio_read_data`, `mmio_hit_reg=1`일 때만 선택)만 4비트(`address[28]`, `address[17:16]`, `address[2]`) 디코딩으로 단순화 (5단 → 1단 LUT) |
| **4** | `MEM_memory_read → dc_write_pending → CSRFile`<br>(`-0.001 ns`, 1차 Path #1/#2/#7/#9)<br>& `DataMemory/WEA` (`+0.003 ns`, 1차 Path #3) | ① Store 전용인 `dc_write_pending`이 `data_cache_access`를 거쳐 `MEM_memory_read`와 `mem_misaligned`를 `fi_trigger → trap_hold → CSRFile`로 끌어들임<br>② Non-DDR 전용인 `data_memory_address`가 `DataCache`까지 합쳐진 `write_done`을 참조함 | ① `dc_write_pending = MEM_memory_write && mem_ddr_region && data_cache_write_pending`<br>② `data_memory_address` 조건의 `!write_done` → `!data_memory_write_done`으로 분리 |
| **5** | `Data_Cache/data_ram_w0/w1/DIADI[*]`<br>(`+0.005 ns`, 1차 Path #4/#5/#6/#8/#10) | `data_waddr`/`data_wdata`가 `if (store_hit_write)` 안에 있어 `I-Cache → trap_hold → trap_done → store_hit_write` 신호가 64비트 BRAM 데이터 입력 전체(`fo=62`, +2.3 ns)에 팬아웃됨 | `data_we_w0/w1`이 이미 BRAM 쓰기를 게이팅하므로 `data_waddr`/`data_wdata`는 `(state == STATE_IDLE)` 1비트 조건으로만 MUX |

추가로 Vivado `impl_1`의 `phys_opt_design` 및 `post_route_phys_opt_design` Directive를 `Explore` → **`AggressiveExplore`**로 프로젝트(`Piveline.xpr`)에 영구 설정하여 `.mem` 변경 시에도 추가 최적화 단계가 자동 실행되도록 했다.

---

## 6. 기능 동치성 및 사이클 정확도 검증 (`iverilog` / `vvp`)

1·2차 패치 적용 후 `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/`의 실제 합성 소스 전체를 기존 단위·통합 테스트벤치로 회귀 검증했다.

| 테스트벤치 | 검증 범위 | 결과 | 비고 |
|---|---|---|---|
| `Data_Cache_tb` (`NSETS=512`, `16`, `CACHE_EN=0`) | Directed + 각 10,000 conflict-heavy random ops + FENCE.I / INVAL + AXI 프로토콜 모니터 | **전부 PASS (`FAIL: 0`)** | 3개 구성 모두 shadow memory 100% 일치 |
| `Instruction_cache_tb` (`NUM_SETS=512`, `16`, `CACHE_EN=0`) | Directed + 각 80,000+ random fetches + FENCE.I + SLVERR/RLAST + `clk_enable` 토글 | **전부 PASS (`FAIL: 0`)** | 총 **245,000+ fetches**, 레퍼런스 모델 불일치 0건 |
| `RV32IM54F_8SP_dual_cache_tb` | 코어 + I-Cache + D-Cache 동시 미스 (60-cycle DDR latency) | **PASS: 5 / FAIL: 0** | 정확히 `18,296 cycles`, both-busy `198 cycles` 일치 |
| `RV32IM54F_8SP_data_cache_tb` | 코어 + D-Cache 통합 3 rounds (랜덤 AXI + `DummyDDRMemory` + 히트 사이클 비교) | **원본 RTL과 1사이클 단위 완전 동일** | BRAM 대비 D$ Hit 오버헤드 **0 cycles** (`310`/`297` 일치) |
| `Multiplier_WORD` 전용 TB | Signed/Unsigned 엣지 케이스 + 200 random ops | **PASS (`FAIL: 0`)** | DSP 리셋 분리 후 연산 결과 100% 일치 |

---

## 7. 최종 정량 평가 결과 (논문 표 작성용)

### 7.1 단계별 타이밍 클로저 추이 (`clk_out3_clk_wiz_0` = 100 MHz, Period = 10.0 ns)

| 지표 | Baseline (수정 전) | 1차 패치 후 | 1차 + `.mem` 교체 | **2차 패치 후 (최종)** | 총 개선량 |
|---|---:|---:|---:|---:|---:|
| **WNS (Setup)** | `-3.302 ns` | `-0.001 ns` | `-0.147 ns` | **`+0.047 ns` (MET)** | **+3.349 ns** |
| **TNS (Setup)** | `-10,850.226 ns` | `-0.001 ns` | `-4.454 ns` | **`0.000 ns` (MET)** | **+10,850.226 ns** |
| **Failing Endpoints** | `5,069 / 55,873` | `1 / 56,176` | `71 / 56,173` | **`0 / 56,097`** | **-5,069 (-100%)** |
| **달성 $F_{\max}$ (추정)** | `75.2 MHz` | `99.99 MHz` | `98.55 MHz` | **`100.47 MHz`** | **+25.3 MHz (+33.6%)** |
| **WHS / THS (Hold)** | `+0.031 ns / 0` | `+0.023 ns / 0` | `+0.010 ns / 0` | **`+0.037 ns / 0.000 ns`** | 전 구간 MET |
| **최악 경로 Logic Levels** | `15 ~ 16` | `10 ~ 11` | `11 ~ 12` | **`11 ~ 12`** (`9.355 ns`) | `-3 ~ 4 levels` |
| **파이프라인 CPI 패널티** | 기준 | **0 cycles** | **0 cycles** | **0 cycles** | **성능 손실 없음** |

### 7.2 FPGA 자원 사용량 변화 (XC7A200T-1SBG484C, Placed Utilization)

타이밍 개선뿐만 아니라, 512-bit `lru_bit` FF의 LUTRAM화, DSP 레지스터 패킹, 중복 조합 디코딩 제거 덕분에 **전체 LUT·FF·Slice 자원 사용량도 동시에 감소**했다.

| 자원 항목 | Available | Baseline (수정 전) | **최종 (2차 패치 후)** | 증감 |
|---|---:|---:|---:|---:|
| **Slice LUTs** | 133,800 | `18,710` (13.98%) | **`17,704` (13.23%)** | **-1,006 (-5.4%)** |
| ↳ LUT as Logic | 133,800 | `16,544` (12.36%) | **`15,170` (11.34%)** | **-1,374 (-8.3%)** |
| ↳ LUT as Distributed RAM | 46,200 | `1,922` | `2,290` | +368 (`lru_ram` + explicit `tag_ram`) |
| ↳ LUT as Shift Register | 46,200 | `244` | `244` | 0 |
| **Slice Registers (FFs)** | 267,600 | `14,940` (5.58%) | **`14,419` (5.39%)** | **-521 (-3.5%)** |
| ↳ Async-Reset FFs | — | `3,181` | **`2,534`** | **-647 (-20.3%)** |
| **Occupied Slices** | 33,450 | `6,429` (19.22%) | **`6,227` (18.62%)** | **-202 (-3.1%)** |
| **F7 / F8 Muxes** | 66,900 / 33,450 | `760` / `169` | **`395` / `72`** | **-48.0% / -57.4%** |
| **Block RAM (`RAMB36E1`)** | 365 | `33` (9.04%) | **`33` (9.04%)** | **0 (추가 BRAM 없음)** |
| **DSP (`DSP48E1`)** | 740 | `4` (0.54%) | **`4` (0.54%)** | **0 (내부 레지스터 패킹 완료)** |

### 7.3 Methodology DRC 개선 요약

| DRC Rule | 설명 | 수정 전 | **최종** | 비고 |
|---|---|---:|---:|---|
| `TIMING-16` | Large setup violation (>1 ns) | 1,000 | **0** | 완전 해소 |
| `SYNTH-5` | Distributed RAM due to timing | 216 | **4** | `lru_ram` 의도적 LUTRAM 4개만 잔존 |
| `DPIR-1` | DSP async reset blocks packing | 111 | **0** | 완전 해소 |
| `LUTAR-1` | LUT drives async reset | 11 | **1** | MIG IP 내부(`u_iodelay_ctrl`) 1건만 잔존 |
| `TIMING-47` | False path on synchronous clocks | 2 | **0** | 완전 해소 |
| `TIMING-18` | Missing input/output delay | 11 | **1** | MIG `ddr3_sdram_reset_n` 1건만 잔존 |

---

## 8. 논문 서술 시 강조할 수 있는 핵심 기여(Takeaways)

1. **Zero-CPI-Penalty Cache Tag Synchronization**: 1-cycle 동기식 BRAM 데이터 배열을 사용하는 FPGA L1 캐시에서 태그/메타데이터 배열만 비동기 읽기로 남겨둘 경우, 512-set 규모의 Distributed RAM MUX 트리와 고팬아웃(LRU `fo=553`)이 파이프라인 제어 경로(`trap_hold`/`HazardUnit`)와 직렬 결합해 최대 주파수를 25% 이상 저하시킨다. 데이터 배열과 동일한 파이프라인 엣지에서 태그·메타데이터를 **Distributed RAM + 출력 FF (`FDRE`)**로 동기 캡처함으로써, BRAM `CLK→DO` 지연(`~2.45 ns`)을 회피(`0.456 ns`)하면서도 **추가 사이클 페널티(0 CPI overhead) 및 추가 BRAM 없이 `+3.30 ns`의 타이밍 이득**을 달성했다.
2. **Write-Bypass 및 상태별 정합성 보장**: Write-Back / 2-Phase Store / `STATE_INIT` / `FENCE.I`를 지원하는 L1 캐시에서 동기식 메타데이터 읽기 도입 시 발생하는 3대 코히런시 엣지 케이스(초기화 중 stale read, 동일 set 백투백 write-read hazard, 2-phase store 중 dirty 유실)를 추가 사이클 없이 조합 write-bypass와 상태 기반 갱신으로 해결하고 24만+ 랜덤 시뮬레이션으로 검증했다.
3. **Structural False Coupling 제거를 통한 Tail-Latency 클로저**: 1차 최적화 후 남은 `-0.147 ns` 구간에서는 `IF_IO_Register`, `InstructionMemory`, `MMIO_Interface`, `DataCache`, `RV32IM54F_8SP`의 불필요한 제어/주소 결합(예: `store_hit_write`의 64-bit BRAM 데이터 팬아웃, 사전 디코딩된 MMIO의 32-bit 중복 비교, 중복 BRAM `RSTRAMB`)을 제거해 **LUT -5.4%, FF -3.5%, F7/F8 MUX -48~57% 절감과 동시에 100 MHz 클로저(WNS `+0.047 ns`, 0 violations)**를 달성했다.

---

## 9. 관련 커밋 및 수정 파일 목록

- **Git Branch / Commit**: `feat/ddr_integration` — `05bb39d` (`[FPGA] Close 100MHz timing (WNS -3.302ns -> +0.047ns) and fix XDC/methodology warnings`)
- **수정 파일**:
  - `FPGA/SoCs/RV32/Piveline.srcs/constrs_1/imports/new/gmc_keyboard_lab01.xdc`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/Instruction_Cache.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/Data_Cache.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/Multiplier_WORD.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/54F8SP_SoC_TOP.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/Memory_Ready_Sync.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/ps2_cdc_fifo.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/IF_IO_Register.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/Instruction_Memory.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/MMIO_Interface.v`
  - `FPGA/SoCs/RV32/Piveline.srcs/sources_1/imports/modules/RV32IM54F_8SP.v`
  - `FPGA/SoCs/RV32/Piveline.xpr`
