`ifndef UART_SEQ_ITEM_SVH
`define UART_SEQ_ITEM_SVH

class uart_seq_item extends uvm_sequence_item;

	bit rst;
	bit rx;
	rand bit [7:0]      rx_data;
	rand bit [7:0]      interval;   // range 0~65 (unit: 10 clk = 100 ns)
	rand kind_e         kind;
	rand int unsigned   baud_x10;   // 보드레이트 오차 % x 10 : 0 ~ 100, 5 간격 -> 0.0 ~ 10.0 % (0.5 % 간격)
	                                //   방향은 kind (FASTER = 비트 짧게, SLOWER = 비트 길게)

	logic [7:0] tx_data;
	logic tx;
	logic error;
	logic handshake;
	logic auto;
	logic get;
	logic btn;
	logic set;
	logic off_set;
	logic mode;

	longint check_interval;

	constraint c_rx_data {
		rx_data inside {[0:255]};
	}

	constraint c_kind_baud {
		kind dist {FASTER :/ 1, SLOWER :/ 1, NORMAL :/ 8};
	}

	// 오차 크기 : 0.0 ~ 10.0 % 중 0.5 % 간격(21 단계) 균등, NORMAL 이면 0 %
	constraint c_baud_x10 {
		baud_x10 inside {[0:100]};
		baud_x10 % 5 == 0;
		(kind == NORMAL) -> (baud_x10 == 0);
		solve kind before baud_x10;
	}

	constraint c_interval {
		interval inside {[0:65]};
	}

	`uvm_object_utils_begin(uart_seq_item)
		`uvm_field_int (rx_data,  UVM_ALL_ON)
		`uvm_field_enum(kind_e, kind, UVM_ALL_ON)
		`uvm_field_int (baud_x10, UVM_ALL_ON)
		`uvm_field_int (interval, UVM_ALL_ON)
	`uvm_object_utils_end

	function new(string name = "uart_seq_item");
		super.new(name);
	endfunction

endclass

`endif
