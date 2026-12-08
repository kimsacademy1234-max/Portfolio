// ============================================================
//  filelist.f : UART Loopback + ASCII Decoder UVM Testbench
//  실행 예시 (Makefile 참고):
//    make comp
//    make run TEST=uart_normal_test
// ============================================================

+incdir+./tb

// ---------------- Package & Interface (먼저 컴파일)
./tb/uart_package.sv
./tb/uart_interface.sv

// ---------------- RTL
./rtl/b_tick_gen.sv
./rtl/uart_rx.sv
./rtl/uart_tx.sv
./rtl/fifo.sv
./rtl/02_UART_ASCII_DECODER.sv
./rtl/uart_loopback_top.sv

// ---------------- UVM Testbench Top
./tb/tb_uart.sv
