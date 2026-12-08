`ifndef UART_TESTS_SVH
`define UART_TESTS_SVH

class base_uart_test extends uvm_test;
	`uvm_component_utils(base_uart_test)

	uart_env      env;
	base_uart_seq seq;

	function new(string name = "base_uart_test", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("base_uart_test", "[BUILD - TEST]", UVM_LOW)
		env = uart_env::type_id::create("env", this);
		seq = base_uart_seq::type_id::create("seq", this);
	endfunction

	task run_phase(uvm_phase phase);
		phase.raise_objection(this);
		`uvm_info("base_uart_test", "[TEST_BASE - RUN]", UVM_LOW)
		seq.start(env.agt_rx.uart_sqr);
		#(BAUD_TIME * 10 * 2); // 마지막 rx 바이트가 tx 로 나올 시간 확보 (프레임 2개)
		`uvm_info("uvm_test_", "[TEST_BASE - END]", UVM_LOW)
		phase.drop_objection(this);
	endtask

	function void end_of_elaboration_phase(uvm_phase phase);
		uvm_factory f = uvm_factory::get();
		uvm_root::get().print_topology();
		f.print();
	endfunction

endclass


class uart_fast_test extends base_uart_test;
	`uvm_component_utils(uart_fast_test)

	function new(string name = "uart_fast_test", uvm_component parent);
		super.new(name, parent);
	endfunction

	virtual function void build_phase(uvm_phase phase);
		base_uart_seq::type_id::set_type_override(uart_fast_seq::get_type());
		super.build_phase(phase);
	endfunction

endclass


class uart_burst_test extends base_uart_test;
	`uvm_component_utils(uart_burst_test)

	function new(string name = "uart_burst_test", uvm_component parent);
		super.new(name, parent);
	endfunction

	virtual function void build_phase(uvm_phase phase);
		base_uart_seq::type_id::set_type_override(uart_burst_seq::get_type());
		super.build_phase(phase);
	endfunction

endclass


class uart_normal_test extends base_uart_test;
	`uvm_component_utils(uart_normal_test)

	function new(string name = "uart_normal_test", uvm_component parent);
		super.new(name, parent);
	endfunction

	virtual function void build_phase(uvm_phase phase);
		base_uart_seq::type_id::set_type_override(uart_normal_seq::get_type());
		super.build_phase(phase);
	endfunction

endclass


class uart_slow_test extends base_uart_test;
	`uvm_component_utils(uart_slow_test)

	function new(string name = "uart_slow_test", uvm_component parent);
		super.new(name, parent);
	endfunction

	virtual function void build_phase(uvm_phase phase);
		base_uart_seq::type_id::set_type_override(uart_slow_seq::get_type());
		super.build_phase(phase);
	endfunction

endclass

`endif
