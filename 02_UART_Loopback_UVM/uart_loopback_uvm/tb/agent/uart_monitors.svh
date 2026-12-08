`ifndef UART_MONITORS_SVH
`define UART_MONITORS_SVH

class uart_rx_monitor extends uvm_monitor;
	`uvm_component_utils(uart_rx_monitor)
	virtual uart_interface uart_vif;

	uvm_analysis_port #(uart_seq_item) port;

	function new(string name = "uart_rx_monitor", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		if (!uvm_config_db #(virtual uart_interface)::get(this, "", "uart_vif", uart_vif)) begin
			`uvm_fatal(get_name(), "unable to access interface")
		end
		`uvm_info(get_type_name(), $sformatf("[BUILD-%4s]", get_type_name()), UVM_LOW)
		port = new("port", this);
	endfunction

	virtual task uart_collector(uart_seq_item item, output bit [7:0] expect_data);
		#(BAUD_TIME / 2);
		item.rx = uart_vif.rx;
		for (int i = 0; i < 8; i++) begin
			#(BAUD_TIME);
			expect_data[i] = uart_vif.rx;
			item.rx = uart_vif.rx;
		end
		#(BAUD_TIME);
	endtask

	// ---------------- interval 측정
	//   driver : 프레임 사이에 interval * 10 clk (clk = 10 ns -> 1 단위 = 100 ns) 동안 idle
	//   간격 = (이번 start bit 시작) - (이전 start bit 시작) - (프레임 1개 길이 10 bit)
	localparam longint INTERVAL_UNIT_NS = 100;

	time last_start;               // 이전 프레임 start bit 하강 시각
	bit  has_last = 0;             // 첫 프레임은 이전 프레임이 없음 -> check_interval = -1

	task run_phase(uvm_phase phase);
		uart_seq_item seq_item;
		time    start_t;
		longint gap_ns;

		forever begin
			seq_item = uart_seq_item::type_id::create($sformatf("%4s", get_type_name()));
			wait(!uart_vif.rx);
			start_t = $time;                 // start bit 하강 시각 (ns)

			if (has_last) begin
				gap_ns = longint'(start_t - last_start) - longint'(BAUD_TIME * 10);
				seq_item.check_interval = (gap_ns + INTERVAL_UNIT_NS / 2) / INTERVAL_UNIT_NS;
			end
			else
				seq_item.check_interval = -1;

			last_start = start_t;
			has_last   = 1;

			uart_collector(seq_item, seq_item.rx_data);
			`uvm_info("MON_RX", $sformatf("rx=%02h \"%s\" iv=%0d", seq_item.rx_data, b2str(seq_item.rx_data), seq_item.check_interval), UVM_LOW)
			port.write(seq_item);
		end
	endtask

endclass


class uart_tx_monitor extends uart_rx_monitor;
	`uvm_component_utils(uart_tx_monitor)

	function new(string name = "uart_tx_monitor", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
	endfunction

	virtual task uart_collector(uart_seq_item item, output bit [7:0] expect_data);
		#(BAUD_TIME / 2);
		item.tx = uart_vif.tx;
		for (int i = 0; i < 8; i++) begin
			#(BAUD_TIME);
			expect_data[i] = uart_vif.tx;
			item.tx = uart_vif.tx;
		end
		#(BAUD_TIME);
	endtask

	task run_phase(uvm_phase phase);
		uart_seq_item seq_item;
		forever begin
			seq_item = uart_seq_item::type_id::create($sformatf("%4s", get_type_name()));
			wait(!uart_vif.tx);
			uart_collector(seq_item, seq_item.tx_data);
			`uvm_info("MON_TX", $sformatf("tx=%02h \"%s\"", seq_item.tx_data, b2str(seq_item.tx_data)), UVM_LOW)
			port.write(seq_item);
		end
	endtask

endclass


class uart_cmd_monitor extends uvm_monitor;
	`uvm_component_utils(uart_cmd_monitor)
	virtual uart_interface uart_vif;

	uvm_analysis_port #(uart_seq_item) port;

	function new(string name = "uart_cmd_monitor", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		if (!uvm_config_db #(virtual uart_interface)::get(this, "", "uart_vif", uart_vif)) begin
			`uvm_fatal(get_name(), "unable to access interface")
		end
		`uvm_info(get_type_name(), $sformatf("[BUILD-%4s]", get_type_name()), UVM_LOW)
		port = new("port", this);
	endfunction

	task run_phase(uvm_phase phase);
		uart_seq_item seq_item;
		forever begin
			seq_item = uart_seq_item::type_id::create($sformatf("%4s", get_type_name()));

			@(negedge uart_vif.clk);
			if ((uart_vif.handshake) || (uart_vif.error)) begin
				seq_item.handshake = uart_vif.handshake;
				seq_item.error     = uart_vif.error;
				seq_item.get       = uart_vif.get;
				seq_item.mode      = uart_vif.mode;
				seq_item.auto      = uart_vif.auto;
				seq_item.btn       = uart_vif.btn;
				seq_item.off_set   = uart_vif.off_set;
				seq_item.set       = uart_vif.set;
				`uvm_info("MON_CMD", $sformatf("hs=%0b err=%0b | get=%0b set=%0b btn=%0b mode=%0b auto=%0b off=%0b",
					seq_item.handshake, seq_item.error, seq_item.get, seq_item.set, seq_item.btn,
					seq_item.mode, seq_item.auto, seq_item.off_set), UVM_LOW)
				port.write(seq_item);
			end
		end
	endtask

endclass

`endif
