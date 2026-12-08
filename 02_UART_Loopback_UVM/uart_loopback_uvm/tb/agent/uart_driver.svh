`ifndef UART_DRIVER_SVH
`define UART_DRIVER_SVH

class uart_driver extends uvm_driver #(uart_seq_item);
	`uvm_component_utils(uart_driver)
	uart_seq_item seq_item;
	virtual uart_interface uart_vif;

	// 보낸 프레임 정보 (데이터 / kind / 오차) -> scb, cov
	//   모니터는 라인만 보므로 오차 % 를 알 수 없음 -> driver 가 직접 알림
	uvm_analysis_port #(uart_seq_item) drv_port;

	function new(string name = "uart_driver", uvm_component parent);
		super.new(name, parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		drv_port = new("drv_port", this);
		if (!uvm_config_db #(virtual uart_interface)::get(this, "", "uart_vif", uart_vif)) begin
			`uvm_fatal(get_name(), "unable to access interface")
		end
		`uvm_info("uvm_driver", "[BUILD - DRIVER]", UVM_LOW)
	endfunction

	bit [7:0] b_rx_data;
	shortreal PER_FACTOR;

	task sender(virtual uart_interface vif, uart_seq_item item);
		b_rx_data = item.rx_data;
		kind_f(item, PER_FACTOR);

		@(negedge vif.clk); // 프레임 시작을 negedge에 정렬 -> DUT(posedge 샘플)와 race 방지
		for (int i = 0; i < 10; i++) begin
			if (!i) begin
				vif.rx = 0;
				item.rx = vif.rx;
				#(BAUD_TIME * PER_FACTOR);
			end
			else if (i > 0 && i < 9) begin
				vif.rx = b_rx_data[0];
				item.rx = vif.rx;
				#(BAUD_TIME * PER_FACTOR);
				b_rx_data = {1'b0, b_rx_data[7:1]};
			end
			else begin
				vif.rx = 1;
				item.rx = vif.rx;
				#(BAUD_TIME * PER_FACTOR);
			end
		end
	endtask

	task kind_f(uart_seq_item item, output shortreal factor);
		// 비트 폭 배율 : FASTER -> 1 - pct/100, SLOWER -> 1 + pct/100, NORMAL -> 1
		if      (item.kind == FASTER) factor = 1 - item.baud_x10 / 1000.0;
		else if (item.kind == SLOWER) factor = 1 + item.baud_x10 / 1000.0;
		else                          factor = 1;
	endtask

	task preset();
		uart_vif.rx  = 1;
		uart_vif.rst = 1;
		repeat(2) @(negedge uart_vif.clk);
		uart_vif.rst = 0;
	endtask

	task run_phase(uvm_phase phase);
		preset();

		forever begin
			seq_item_port.get_next_item(seq_item);
			repeat(seq_item.interval * 10) begin
				uart_vif.rx = 1;
				@(negedge uart_vif.clk);
			end
			drv_port.write(seq_item);          // 프레임 "시작" 시점에 알림 (DUT 출력보다 먼저 scb 에 도착)
			sender(uart_vif, seq_item);

			// 오차 프레임 뒤에는 idle 을 더 줘서 DUT / 모니터가 프레임마다 다시 동기화되게 함
			//   -> 프레임 1 개 단위로 허용 오차 측정 (앞 프레임의 어긋남이 다음 프레임에 누적되지 않음)
			if (seq_item.kind != NORMAL) begin
				uart_vif.rx = 1;
				#(BAUD_TIME * TOL_GUARD_BITS);
			end

			`uvm_info("DRV", $sformatf("[FRAME_DONE] rx=%02h \"%s\" iv=%0d kind=%s(%0.1f%%)",
				seq_item.rx_data, b2str(seq_item.rx_data), seq_item.interval, seq_item.kind.name(), seq_item.baud_x10/10.0), UVM_LOW)
			seq_item_port.item_done();
		end
	endtask

endclass

`endif
