`timescale 1ns/1ps

`include "uvm_macros.svh"
import uvm_pkg::*;
import uart_package::*;

`include "seq/uart_seq_item.svh"
`include "seq/uart_sequences.svh"
`include "agent/uart_driver.svh"
`include "agent/uart_monitors.svh"
`include "agent/uart_agents.svh"
`include "env/uart_scoreboard.svh"
`include "env/uart_coverage.svh"
`include "env/uart_env.svh"
`include "tests/uart_tests.svh"


module tb_uart;
	logic clk = 0;
	uart_interface uart_if(clk);

	always #5 clk = ~clk;

	uart_loopback_top dut (
		.i_clk       (clk              ),
		.i_rst       (uart_if.rst      ),
		.i_rx        (uart_if.rx       ),
		.o_tx        (uart_if.tx       ),
		.o_error     (uart_if.error    ),
		.o_handshake (uart_if.handshake),
		.o_get       (uart_if.get      ),
		.o_btn       (uart_if.btn      ),
		.o_set       (uart_if.set      ),
		.o_off_set   (uart_if.off_set  ),
		.o_mode      (uart_if.mode     ),
		.o_auto      (uart_if.auto     )
	);

	initial begin
		$fsdbDumpfile("novas.fsdb");
		$fsdbDumpvars(0, tb_uart, "+mda");
	end

	initial begin
		uvm_config_db #(virtual uart_interface)::set(null, "*", "uart_vif", uart_if);

		// 로그 시간(%t) 표시 단위 : us, 소수점 3자리 (예: @ 992.450 us)
		$timeformat(-6, 3, " us", 0);

		run_test();
		$finish;
	end

endmodule
