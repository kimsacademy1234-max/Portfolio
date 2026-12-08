# UVM 시뮬레이션 결과 요약

Synopsys VCS W-2024.09-SP1 + UVM 1.2 환경에서 실행한 5개 테스트의 스코어보드 및 기능 커버리지 요약입니다.

## 테스트별 요약

| 로그 파일 | 테스트 | Loopback (PASS / Driven) | 명령 판독 (pass / err_pass / fail) | 기능 커버리지 (주요) | UVM_ERROR |
|---|---|---:|---|---:|---:|
| [01_random_test.log](01_random_test.log) | `base_uart_test` | 996 / 1,243 *(오차 프레임은 tolerance 집계)* | Tolerance 모드 (FASTER ≤ 4.5%, SLOWER ≤ 6.0% 무결함) | **6개 covergroup 전부 100.00%** | 0 |
| [02_normal_test.log](02_normal_test.log) | `uart_normal_test` | **1,239 / 1,239** | 182건 (`142 / 40 / 0`) | `cg_baud` 제외 5개 **100.00%** | 0 |
| [03_fast_test.log](03_fast_test.log) | `uart_fast_test` | FASTER 0.0~10.0% 측정 | Tolerance 모드 (**4.5%까지 0 fail, 5.0% 첫 fail**) | `cg_byte`, `cg_out` 100.00% | 0 |
| [04_slow_test.log](04_slow_test.log) | `uart_slow_test` | SLOWER 0.0~10.0% 측정 | Tolerance 모드 (**6.0%까지 0 fail, 6.5% 첫 fail**) | `cg_byte`, `cg_out` 100.00% | 0 |
| [05_burst_test.log](05_burst_test.log) | burst (`interval = 0`)* | **1,240 / 1,240** | 188건 (`133 / 55 / 0`) | `cg_interval` 1.52% (1/66 bin), 나머지 4개 100.00% | 0 |

\* `05_burst_test.log`는 `uart_burst_test` 클래스를 분리하기 직전에 `interval = 0` burst 시퀀스를 적용해 실행한 로그로, 로그 헤더의 테스트 클래스명이 `uart_slow_test`로 출력되어 있으나 실제 자극은 NORMAL baud + `interval = 0` 연속 전송(`cg_interval = 1.52%` = 66개 bin 중 `0`만 hit, `SCB_LOOP` 1,240/1,240 PASS)입니다. 현재 코드에서는 `uart_burst_test`로 분리되어 있습니다.

## 기능 커버리지 상세 (`01_random_test.log` / `02_normal_test.log`)

| covergroup | 측정 대상 | `base_uart_test` (random) | `uart_normal_test` |
|---|---|---:|---:|
| `cg_interval` | 프레임 간격 0 ~ 65 (66 bins) | **100.00%** | **100.00%** |
| `cg_byte` | `/`, CR, LF, 공백, 소문자, 대문자, 숫자 | **100.00%** | **100.00%** |
| `cg_out` | 명령별 handshake 6종 + error | **100.00%** | **100.00%** |
| `cg_cmd` | valid/invalid × handshake/error, 명령 6종 × CR/LF | **100.00%** | **100.00%** |
| `cg_err` | RX 관측 기반 오류 10종 × DUT 결과 | **100.00%** | **100.00%** |
| `cg_baud` | baud 오차 방향(FASTER/SLOWER) × 0.0~10.0% (42 bins) | **100.00%** | 0.00% *(NORMAL 전용)* |
