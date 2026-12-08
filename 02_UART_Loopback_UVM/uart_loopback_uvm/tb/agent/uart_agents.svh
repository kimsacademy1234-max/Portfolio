`ifndef UART_AGENTS_SVH
`define UART_AGENTS_SVH

class uart_agent_rx extends uvm_agent;
	`uvm_component_utils(uart_agent_rx)

	uart_driver                    drv;
	uart_rx_monitor                mon_rx;
	uvm_sequencer #(uart_seq_item) uart_sqr;

	function new(string name = "uart_agent_rx", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_agent_rx", "[BUILD - AGENT[RX]]", UVM_LOW)
		drv      = uart_driver::type_id::create("drv", this);
		mon_rx   = uart_rx_monitor::type_id::create("mon_rx", this);
		uart_sqr = uvm_sequencer#(uart_seq_item)::type_id::create("sqr", this);
	endfunction

	function void connect_phase(uvm_phase phase);
		super.connect_phase(phase);
		`uvm_info("uart_agent_rx", "[CONNECT - AGENT[RX]]", UVM_LOW)
		drv.seq_item_port.connect(uart_sqr.seq_item_export);
	endfunction

endclass


class uart_agent_tx extends uvm_agent;
	`uvm_component_utils(uart_agent_tx)

	uart_tx_monitor mon_tx;

	function new(string name = "uart_agent_tx", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_agent_tx", "[BUILD - AGENT[TX]]", UVM_LOW)
		mon_tx = uart_tx_monitor::type_id::create("mon_tx", this);
	endfunction

endclass


class uart_agent_cmd extends uvm_agent;
	`uvm_component_utils(uart_agent_cmd)

	uart_cmd_monitor mon_cmd;

	function new(string name = "uart_agent_cmd", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_agent_cmd", "[BUILD - AGENT[CMD]]", UVM_LOW)
		mon_cmd = uart_cmd_monitor::type_id::create("mon_cmd", this);
	endfunction

endclass

`endif
