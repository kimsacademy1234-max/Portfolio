`ifndef UART_ENV_SVH
`define UART_ENV_SVH

class uart_env extends uvm_env;
	`uvm_component_utils(uart_env)

	uart_agent_rx  agt_rx;
	uart_agent_tx  agt_tx;
	uart_agent_cmd agt_cmd;
	uart_scb       scb;
	uart_cov       cov;

	function new(string name = "uart_env", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_env", "[BUILD - ENVIRONMENT]", UVM_LOW)
		agt_rx  = uart_agent_rx::type_id::create("agt_rx",   this);
		agt_tx  = uart_agent_tx::type_id::create("agt_tx",   this);
		agt_cmd = uart_agent_cmd::type_id::create("agt_cmd", this);
		scb     = uart_scb::type_id::create("scb",           this);
		cov     = uart_cov::type_id::create("cov",           this);
	endfunction

	function void connect_phase(uvm_phase phase);
		super.connect_phase(phase);
		`uvm_info("uart_env", "[CONNECT - ENV]", UVM_LOW)

		// Scoreboard 연결
		agt_rx.mon_rx.port.connect(scb.imp_rx);
		agt_tx.mon_tx.port.connect(scb.imp_tx);
		agt_cmd.mon_cmd.port.connect(scb.imp_cmd);
		agt_rx.drv.drv_port.connect(scb.imp_drv);

		// Coverage 연결 (analysis port 1:N broadcast)
		agt_rx.mon_rx.port.connect(cov.imp_rx);
		agt_tx.mon_tx.port.connect(cov.imp_tx);
		agt_cmd.mon_cmd.port.connect(cov.imp_cmd);
		agt_rx.drv.drv_port.connect(cov.imp_drv);
	endfunction

endclass

`endif
