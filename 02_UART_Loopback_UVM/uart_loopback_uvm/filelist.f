// ============================================================
//  filelist.f : 02_uart_loop_back
//  이 폴더에서 실행 :
//    vcs -full64 -sverilog -f filelist.f -top tb_uart_loopback_top -debug_access+all -kdb -l comp.log
//    ./simv -l sim.log
// ============================================================

// ---------------- package (먼저 컴파일)
./tb/uart_package.sv

// ---------------- RTL
./rtl/b_tick_gen.sv
./rtl/uart_rx.sv
./rtl/uart_tx.sv
./rtl/fifo.sv
./rtl/02_UART_ASCII_DECODER.sv
./rtl/uart_loopback_top.sv

// ---------------- TB
./tb/tb_uart.sv
