`timescale 1ns/1ps

`include "uvm_macros.svh"
import uvm_pkg::*;
import uart_package::*;


interface uart_interface(input clk);

	logic rst;
	logic rx;
	logic tx;
	logic error;
	logic handshake;
	logic get;
	logic btn;
	logic set;
	logic off_set;
	logic mode;
	logic auto;

endinterface 




class uart_seq_item extends uvm_sequence_item;       
	

    bit rst;
	bit rx;
	rand bit [7:0] rx_data;
	rand bit [7:0] interval; // range 0~65 clk unit 10 clk 
	rand kind_e kind;
	rand int unsigned baud_x10;  // 보드레이트 오차 % x 10 : 0 ~ 100, 5 간격 → 0.0 ~ 10.0 % (0.5 % 간격)
	                             //   방향은 kind (FASTER = 비트 짧게, SLOWER = 비트 길게)
	// space / CR·LF 관련 필드는 uart_cmd_seq 로 이동 (item 은 byte 1개만 표현)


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
			rx_data inside{[0:255]};
	}


	constraint c_kind_baud { 
			kind dist {FASTER :/ 1 , SLOWER :/ 1, NORMAL :/ 8};  
	}

	// 오차 크기 : 0.0 ~ 10.0 % 중 0.5 % 간격(21 단계) 균등, NORMAL 이면 0 %
	constraint c_baud_x10 {
			baud_x10 inside {[0:100]};
			baud_x10 % 5 == 0;
			(kind == NORMAL) -> (baud_x10 == 0);
			solve kind before baud_x10;
	}



	
	constraint c_interval { 
			interval inside{[0:65]};

	}
	`uvm_object_utils_begin(uart_seq_item)
	`uvm_field_int (rx_data,UVM_ALL_ON)       // *UVM_ALL_ON 기능 - print/copy/compare 가 wdata를 다룰 수 있도록 등록 
	`uvm_field_enum(kind_e,kind,UVM_ALL_ON)
	`uvm_field_int(baud_x10,UVM_ALL_ON)
	`uvm_field_int(interval,UVM_ALL_ON)
	`uvm_object_utils_end


	function new(string name = "uart_seq_item");		
		super.new(name);

	endfunction
	

//	function void debug_print(string name);
//
//			`uvm_info(name,$sformatf("rst = %0d, rx = %0d, rx_data = %0d , rx_done = %0d, kind = %0s,interval = %d" ,rst,rx,rx_data,
//			rx_done, kind.name(),interval),UVM_MEDIUM)  // sformatf -> string 안에 자료형 값을 넣고 싶을때 -> 출력은 string
//
//	endfunction


endclass


//  시나리오별 시퀀스 상속 부모 : base_uart_seq

//01 모두 random 


//////////////////////////////////////// 명령어 시퀀스 ////////////////////////////////////////
// 명령 1개 = "/" + 명령어 + " " + CR/LF  를 byte 큐로 만든 뒤 1 byte 씩 item 으로 전송
// (item 은 1 byte 그대로 → driver / mon_rx / mon_tx / loopback scb 수정 없음)
class base_uart_seq extends uvm_sequence #(uart_seq_item);
		`uvm_object_utils(base_uart_seq)

		// ---------------- 명령 1개를 결정하는 랜덤 필드
		rand cmd_e     cmd;
		rand bit       space_en;       // 0 이면 공백 누락
		rand term_e    term;
		rand err_e     err_kind;
		rand bit [2:0] err_pos;        // 망가뜨릴 명령어 글자 위치 (0 = 첫 글자)
		rand bit [7:0] err_char;       // TYPO / EXTRA 에 쓸 글자
		rand bit [7:0] garbage[];      // ERR_GARBAGE 일 때 보낼 바이트

		bit       is_last;             // 마지막 명령 표시 (body 에서 설정)
		bit [7:0] cmd_bytes[$];        // build_bytes() 결과 = 실제로 보낼 바이트 열


		function new(string name = "base_uart_seq"); super.new(name); endfunction


		// ---------------- constraint
		// 정상 70% / 에러 30% (에러 9종 균등)
		constraint c_err_kind {
			err_kind dist { ERR_NONE := 70, [ERR_NO_SLASH:ERR_GARBAGE] :/ 30 };
		}

		// 마지막 명령은 DUT 출력이 다음 명령에 의존하는 경우를 뺌
		//   TERM_MISS : 다음 '/' 가 와야 error 가 나옴
		//   GARBAGE   : 디코더가 중간 상태로 끝날 수 있음
		constraint c_last {
			is_last -> !(err_kind inside {ERR_TERM_MISS, ERR_GARBAGE});
		}

		constraint c_space {
			space_en == (err_kind != ERR_SPACE_MISS);
		}

		constraint c_term {
			if (err_kind == ERR_TERM_MISS) term == TERM_NONE;
			else                           term dist { TERM_CR := 40, TERM_LF := 40, TERM_CRLF := 20 };
		}

		// 명령어 글자 수 : auto = 4, 나머지 = 3  (EXTRA 는 맨 뒤에도 넣을 수 있게 +1)
		constraint c_err_pos {
			if (cmd == CMD_AUTO) err_pos < 4 + (err_kind == ERR_CHAR_EXTRA);
			else                 err_pos < 3 + (err_kind == ERR_CHAR_EXTRA);
		}

		// 어떤 명령어에도 안 쓰이는 소문자만 사용 → 교체/추가해도 다른 유효 명령이 되지 않음
		//   (명령어에 쓰이는 글자 : g e t s b n m o d a u f)
		//   VCS 는 constraint 안의 "c" 같은 문자열 리터럴을 지원 안 함 → ASCII 코드로 씀
		constraint c_err_char {
			err_char inside {8'h63, [8'h68:8'h6C], [8'h70:8'h72], [8'h76:8'h7A]};
			//               c      h i j k l      p q r          v w x y z
		}

		constraint c_garbage {
			garbage.size() inside {[1:7]};
		}

		constraint c_order {
			solve err_kind before term, space_en;
			solve cmd, err_kind before err_pos;
		}


		// ---------------- 명령어 → 문자열
		function string cmd_name(cmd_e c);
			case (c)
				CMD_GET  : return "get";
				CMD_SET  : return "set";
				CMD_BTN  : return "btn";
				CMD_MOD  : return "mod";
				CMD_AUTO : return "auto";
				CMD_OFF  : return "off";
			endcase
			return "";
		endfunction


		// ---------------- 랜덤 필드 → cmd_bytes 큐
		function void build_bytes();
			string    name;
			bit [7:0] word[$];          // 명령어 글자만 ("get")

			cmd_bytes.delete();

			if (err_kind == ERR_GARBAGE) begin
				foreach (garbage[i]) cmd_bytes.push_back(garbage[i]);
				return;
			end

			// 1. 명령어 글자
			name = cmd_name(cmd);
			for (int i = 0; i < name.len(); i++) word.push_back(name[i]);

			// 2. 글자 단위 에러
			case (err_kind)
				ERR_CHAR_MISS  : word.delete(err_pos);
				ERR_CHAR_EXTRA : word.insert(err_pos, err_char);
				ERR_TYPO       : word[err_pos] = err_char;
				ERR_UPPER      : word[err_pos] = word[err_pos] - 8'h20;   // 'a'(61) → 'A'(41)
				default        : ;
			endcase

			// 3. "/" + 명령어 + 공백 + CR/LF
			if (err_kind != ERR_NO_SLASH)    cmd_bytes.push_back("/");
			foreach (word[i])                cmd_bytes.push_back(word[i]);
			if (space_en)                    cmd_bytes.push_back(" ");
			if (err_kind == ERR_SPACE_EXTRA) cmd_bytes.push_back(" ");

			case (term)
				TERM_CR   : cmd_bytes.push_back(ASCII_CR);
				TERM_LF   : cmd_bytes.push_back(ASCII_LF);
				TERM_CRLF : begin cmd_bytes.push_back(ASCII_CR); cmd_bytes.push_back(ASCII_LF); end
				default   : ;
			endcase
		endfunction


		// ---------------- 로그용 : 보이지 않는 글자를 기호로 바꿔서 출력
		function string bytes_str();
			string s = "";
			foreach (cmd_bytes[i]) begin
				if      (cmd_bytes[i] == ASCII_CR) s = {s, "\\r"};
				else if (cmd_bytes[i] == ASCII_LF) s = {s, "\\n"};
				else if (cmd_bytes[i] == " ")      s = {s, "<sp>"};
				else if (cmd_bytes[i] inside {[8'h21:8'h7E]}) s = {s, string'(cmd_bytes[i])};
				else                               s = {s, $sformatf("<%02h>", cmd_bytes[i])};
			end
			return s;
		endfunction

		// byte 1개 랜덤화 : 자식 시퀀스는 이 함수만 오버라이드해서 kind(baud) / interval 을 바꿈
		//   item, data 를 인자로 받음 (body 의 지역변수 item / foreach 변수 i 는 함수 안에서 안 보임)
		virtual function void item_random(uart_seq_item item, bit [7:0] data);
			if (!item.randomize() with { rx_data == local::data; })
				`uvm_fatal("SEQ", "byte randomize fail")
		endfunction



		task body();
			uart_seq_item item;

			for (int n = 0; n < CMD_NUM; n++) begin
				is_last = (n == CMD_NUM - 1);
				if (!this.randomize())
					`uvm_fatal("SEQ", "cmd randomize fail")

				build_bytes();
				`uvm_info("SEQ", $sformatf("[CMD %0d/%0d] %-8s %-15s : \"%s\"",
					n+1, CMD_NUM, cmd.name(), err_kind.name(), bytes_str()), UVM_LOW)

				// byte 마다 새 item (같은 핸들 재사용 X)
				foreach (cmd_bytes[i]) begin
					item = uart_seq_item::type_id::create($sformatf("cmd%0d_b%0d", n, i));
					start_item(item);
					item_random(item, cmd_bytes[i]);
					finish_item(item);
				end
			end
		endtask

endclass



//////////////////////////////// base 상속///////////////////////////////////////////////////////
class uart_fast_seq extends base_uart_seq;
		`uvm_object_utils(uart_fast_seq)
		function new(string name = "uart_fast_seq"); super.new(name); endfunction
		
		virtual function void item_random(uart_seq_item item, bit [7:0] data);
			if (!item.randomize() with { rx_data == local::data; kind == FASTER; })
					`uvm_fatal("SEQ", "Fast Frame randomize fail")
		endfunction 
		
endclass


class uart_normal_seq extends base_uart_seq;
		`uvm_object_utils(uart_normal_seq)
		function new(string name = "uart_normal_seq"); super.new(name); endfunction
		
		virtual function void item_random(uart_seq_item item, bit [7:0] data);
			if (!item.randomize() with { rx_data == local::data; kind == NORMAL;})
					`uvm_fatal("SEQ", "Slow Frame randomize fail")
		endfunction 
endclass



class uart_slow_seq extends base_uart_seq;
		`uvm_object_utils(uart_slow_seq)
		function new(string name = "uart_slow_seq"); super.new(name); endfunction
		
		virtual function void item_random(uart_seq_item item, bit [7:0] data);
			if (!item.randomize() with { rx_data == local::data; kind == SLOWER; })
					`uvm_fatal("SEQ", "Slow Frame randomize fail")
		endfunction 
endclass




// 바이트 사이 간격 0 → 연속 전송
class uart_burst_seq extends base_uart_seq;
		`uvm_object_utils(uart_burst_seq)
		function new(string name = "uart_burst_seq"); super.new(name); endfunction

		virtual function void item_random(uart_seq_item item, bit [7:0] data);
			if (!item.randomize() with { rx_data == local::data; kind == NORMAL; interval == '0; })
					`uvm_fatal("SEQ", "Burst Frame randomize fail")
		endfunction
endclass
		


/////////////////////////////////////////////////////////////////////////////////////////////////////////




class uart_driver extends uvm_driver #(uart_seq_item);
		`uvm_component_utils(uart_driver)  // 등록
		uart_seq_item seq_item;
		virtual uart_interface uart_vif;


		function new(string name = "uart_driver", uvm_component parent);
			super.new(name, parent);
		endfunction



		// 보낸 프레임 정보 (데이터 / kind / 오차) → scb, cov
		//   모니터는 라인만 보므로 오차 % 를 알 수 없음 → driver 가 직접 알려줌
		uvm_analysis_port #(uart_seq_item) drv_port;

		function void build_phase(uvm_phase phase); 
			super.build_phase(phase);
			drv_port = new("drv_port", this);
			if(!uvm_config_db #(virtual uart_interface)::get(this,"","uart_vif",uart_vif))begin
				`uvm_fatal(get_name(),"unable to access  interface") //get_name() - 현재 인스턴스 이름 
			end
			
			`uvm_info("uvm_driver","[BUILD - DRIVER]",UVM_LOW)
		endfunction

		bit[7:0] b_rx_data;
		shortreal PER_FACTOR; 

		task sender(virtual uart_interface vif,uart_seq_item item);
				
				b_rx_data = item.rx_data;
				kind_f(item,PER_FACTOR);

				@(negedge vif.clk); // 프레임 시작을 negedge에 정렬 → DUT(posedge 샘플)와 race 방지
				for(int i= 0; i<10;i++)begin
					if(!i)begin
						vif.rx = 0;
						item.rx = vif.rx;
						//item.debug_print("=> DRIVER");
						#(BAUD_TIME*PER_FACTOR);

					end

					else if(i>0 && i<9)begin
						vif.rx = b_rx_data[0];
						item.rx = vif.rx;
						//item.debug_print("=> DRIVER");
						#(BAUD_TIME*PER_FACTOR);
						b_rx_data = {1'b0,b_rx_data[7:1]};
					end

					else begin
						vif.rx = 1;
						item.rx = vif.rx;
						//item.debug_print("=> DRIVER");
						#(BAUD_TIME*PER_FACTOR);
					end
	
				end
			
		endtask

		task kind_f(uart_seq_item item, output shortreal factor);
			
				// 비트 폭 배율 : FASTER → 1 - pct/100, SLOWER → 1 + pct/100, NORMAL → 1
				if(item.kind == FASTER)      factor = 1 - item.baud_x10/1000.0;
				else if(item.kind == SLOWER) factor = 1 + item.baud_x10/1000.0;
				else                         factor = 1;
		
		endtask 
		
		task preset();
			uart_vif.rx  = 1; 
			uart_vif.rst = 1;
			repeat(2)@(negedge uart_vif.clk);
			uart_vif.rst = 0;

		endtask

		task run_phase(uvm_phase phase);

				preset();
			
			forever begin
				seq_item_port.get_next_item(seq_item);// 시퀀스에서 아이템 전달 받음 
				repeat(seq_item.interval*10)begin
					uart_vif.rx = 1;
					@(negedge uart_vif.clk);
				end
				drv_port.write(seq_item);          // 프레임 "시작" 시점에 알림 (DUT 출력보다 먼저 scb 에 도착하도록)
				sender(uart_vif,seq_item);

				// 오차 프레임 뒤에는 idle 을 더 줘서 DUT / 모니터가 프레임마다 다시 동기화되게 함
				//   → 프레임 1 개 단위로 허용 오차 측정 (앞 프레임의 어긋남이 다음 프레임에 누적되지 않음)
				if (seq_item.kind != NORMAL) begin
					uart_vif.rx = 1;
					#(BAUD_TIME*TOL_GUARD_BITS);
				end

				`uvm_info("DRV", $sformatf("[FRAME_DONE] rx=%02h \"%s\" iv=%0d kind=%s(%0.1f%%)",
					seq_item.rx_data, b2str(seq_item.rx_data), seq_item.interval, seq_item.kind.name(), seq_item.baud_x10/10.0), UVM_LOW)
				seq_item_port.item_done();
			
			end
			

		endtask


endclass

/////////////////////////monitor////////////////////////////////////


class uart_rx_monitor extends uvm_monitor;
		`uvm_component_utils(uart_rx_monitor)
		virtual uart_interface uart_vif;

		uvm_analysis_port #(uart_seq_item) port;  // 

		

		function new(string name = "uart_rx_monitor", uvm_component parent);
			super.new(name, parent);
		endfunction


		function void build_phase(uvm_phase phase);  
			
			super.build_phase(phase);	

			if(!uvm_config_db #(virtual uart_interface)::get(this,"","uart_vif",uart_vif))begin
				`uvm_fatal(get_name(),"unable to access  interface") //get_name() - 현재 인스턴스 이름 
			end

			`uvm_info(get_type_name(),$sformatf("[BUILD-%4s]",get_type_name()),UVM_LOW)
			
			port = new("port",this);

		endfunction

		//mon_in run task

		//1. rx 수집 : 

		virtual task uart_collector(uart_seq_item item,output bit [7:0] expect_data);

			#(BAUD_TIME/2);
				item.rx = uart_vif.rx;
				//item.debug_print("=> MON_IN");
			for(int i=0; i<8; i++)begin

				#(BAUD_TIME);
				expect_data[i] = uart_vif.rx;
				item.rx = uart_vif.rx;
				//item.debug_print("=> MON_IN");
			end
		
			#(BAUD_TIME);

		endtask
		
		//2. frame_period 계산
		//3. excute scb, cov write_in(seq_item) 




		// ---------------- interval 측정
		//   driver : 프레임 사이에 interval * 10 clk (clk = 10 ns → 1 단위 = 100 ns) 동안 idle
		//   간격 = (이번 start bit 시작) - (이전 start bit 시작) - (프레임 1개 길이 10 bit)
		//   ※ 시작 시각은 collector 전에 저장 (collector 가 끝난 9.5 bit 시점에 저장하면 0.5 bit 어긋남)
		//   ※ NORMAL 속도 기준. FASTER/SLOWER 프레임은 길이가 달라서 값이 맞지 않음
		localparam longint INTERVAL_UNIT_NS = 100;

		time last_start;               // 이전 프레임 start bit 하강 시각
		bit  has_last = 0;             // 첫 프레임은 이전 프레임이 없음 → check_interval = -1

		task run_phase(uvm_phase phase);
			uart_seq_item seq_item;
			time    start_t;
			longint gap_ns;

			forever begin
				seq_item = uart_seq_item::type_id::create($sformatf("%4s",get_type_name())); //
				wait(!uart_vif.rx);
				start_t = $time;                 // start bit 하강 시각 (ns)

				if (has_last) begin
					gap_ns = longint'(start_t - last_start) - longint'(BAUD_TIME*10);
					seq_item.check_interval = (gap_ns + INTERVAL_UNIT_NS/2) / INTERVAL_UNIT_NS;   // 반올림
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



	function new (string name = "uart_tx_monitor",uvm_component parent);
			super.new(name,parent);
	endfunction

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
	endfunction


	
		virtual task uart_collector(uart_seq_item item,output bit [7:0] expect_data);

			#(BAUD_TIME/2);
				item.tx = uart_vif.tx;
				//item.debug_print("=> MON_IN");
			for(int i=0; i<8; i++)begin

				#(BAUD_TIME);
				expect_data[i] = uart_vif.tx;
				item.tx = uart_vif.tx;
				//item.debug_print("=> MON_IN");
			end
		
			#(BAUD_TIME);

		endtask


		task run_phase(uvm_phase phase);
			uart_seq_item seq_item; 
			forever begin
				seq_item = uart_seq_item::type_id::create($sformatf("%4s",get_type_name())); //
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

		uvm_analysis_port #(uart_seq_item) port;  // 

		

		function new(string name = "uart_cmd_monitor", uvm_component parent);
			super.new(name, parent);
		endfunction

		function void build_phase(uvm_phase phase);  
			
			super.build_phase(phase);	

			if(!uvm_config_db #(virtual uart_interface)::get(this,"","uart_vif",uart_vif))begin
				`uvm_fatal(get_name(),"unable to access  interface") //get_name() - 현재 인스턴스 이름 
			end

			`uvm_info(get_type_name(),$sformatf("[BUILD-%4s]",get_type_name()),UVM_LOW)
			
			port = new("port",this);

		endfunction


		task run_phase(uvm_phase phase);
	
			uart_seq_item seq_item;
			forever begin 
			seq_item = uart_seq_item::type_id::create($sformatf("%4s",get_type_name())); //
		
			@(negedge uart_vif.clk);
			if((uart_vif.handshake)||(uart_vif.error))begin;
			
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


///////////////////////////////////////////////// AGENT ////////////////////////////////////////////////////////////////////////////

class uart_agent_rx extends uvm_agent;
		`uvm_component_utils(uart_agent_rx)

		uart_driver 	drv;
		uart_rx_monitor	mon_rx;
		uvm_sequencer #(uart_seq_item) uart_sqr;

		function new(string name = "uart_agent_rx", uvm_component parent);
			super.new(name, parent);
		endfunction


		function void build_phase(uvm_phase phase);  
			super.build_phase(phase);
			`uvm_info("uart_agent_rx","[BUILD - AGENT[RX]]",UVM_LOW)
			
			drv = uart_driver::type_id::create("drv",this); //(name, parent)
			mon_rx = uart_rx_monitor::type_id::create("mon_rx",this); //(name, parent)
			uart_sqr = uvm_sequencer#(uart_seq_item)::type_id::create("sqr",this);

		endfunction

		function void connect_phase(uvm_phase phase);
			super.connect_phase(phase);

			`uvm_info("uart_agent_rx","[CONNECT - AGENT[RX]]",UVM_LOW)
			
			drv.seq_item_port.connect(uart_sqr.seq_item_export); // export 시퀀스의 export 아이템을 드라이버의 포트에 연결
								//드라이버의 port를 시퀀서의 export와 연결한다.


		endfunction

endclass


class uart_agent_tx extends uvm_agent;
		`uvm_component_utils(uart_agent_tx)

		uart_tx_monitor	mon_tx;

		function new(string name = "uart_agent_tx", uvm_component parent);
			super.new(name, parent);
		endfunction


		function void build_phase(uvm_phase phase);  
			super.build_phase(phase);
			`uvm_info("uart_agent_tx","[BUILD - AGENT[TX]]",UVM_LOW)
			
			mon_tx = uart_tx_monitor::type_id::create("mon_tx",this); //(name, parent)

		endfunction


endclass



class uart_agent_cmd extends uvm_agent;
		`uvm_component_utils(uart_agent_cmd)

		uart_cmd_monitor	mon_cmd;

		function new(string name = "uart_agent_cmd", uvm_component parent);
			super.new(name, parent);
		endfunction


		function void build_phase(uvm_phase phase);  
			super.build_phase(phase);
			`uvm_info("uart_agent_cmd","[BUILD - AGENT[CMD]]",UVM_LOW)
			
			mon_cmd = uart_cmd_monitor::type_id::create("mon_cmd",this); //(name, parent)

		endfunction


endclass





/////////////////////////////////////////////////////////////////////////////////////////////////////////








class uart_scb extends uvm_scoreboard;
	`uvm_component_utils(uart_scb)
	
	uvm_analysis_imp_tx #(uart_seq_item,uart_scb) imp_tx;
	uvm_analysis_imp_rx #(uart_seq_item,uart_scb) imp_rx;
	uvm_analysis_imp_cmd #(uart_seq_item,uart_scb) imp_cmd;
	uvm_analysis_imp_drv #(uart_seq_item,uart_scb) imp_drv;


	function new(string name = "uart_scb", uvm_component parent);
		super.new(name,parent);
	endfunction
	

	function void build_phase(uvm_phase phase);
		super.build_phase(phase);
		`uvm_info("uart_scb","[BUILD - SCOREBOARD]",UVM_LOW)
		imp_tx = new("imp_tx",this);
		imp_rx = new("imp_rx",this);
		imp_cmd = new("imp_cmd",this);
		imp_drv = new("imp_drv",this);

		foreach (CMD_GOLDEN[k]) hs_cnt[k] = 0;     // init per-command handshake counters to 0

	endfunction


	byte_q_t    cmd_expect_data;       // rx bytes collected from "/"
	byte_q_t    cmd_prev_q;            // 종단 없이 끝난 이전 명령 (ERR_TERM_MISS) : 다음 "/" 때문에 늦게 오는 error 를 기다림


	logic [7:0] rx_data;
	int rx_write;



	int command_pass       ;   // valid cmd   -> DUT handshake + matching cmd signal
	int command_error_pass ;   // invalid cmd -> DUT error (correct error is also a pass)
	int command_fail       ;   // neither of the above (real failure)
	int cmd_total ;

	int hs_cnt [bit [5:0]];            // DUT output count : handshakes per cmd (key = same one-hot as CMD_GOLDEN)
	int err_cnt;                       // DUT output count : errors


	// one-hot key -> display name ("/get " -> "/get")
	function string cmd_label(bit [5:0] k);
		string s;
		if (!CMD_GOLDEN.exists(k)) return (k == '0) ? "none" : $sformatf("%06b", k);
		s = CMD_GOLDEN[k];
		return s.substr(0, s.len()-2);
	endfunction


	// judge on every decoder output (handshake / error)
	//   expected result comes only from the collected rx queue, not from DUT output
	virtual function void write_cmd(uart_seq_item t);
		bit [5:0] act_cmd;
		bit [5:0] exp_cmd = '0;
		bit       valid   = 0;         // queue holds a valid command
		bit       ok;
		bit       from_prev = 0;       // 이번 출력이 이전 명령 (cmd_prev_q) 의 결과인지
		byte_q_t  q;                   // 판정할 바이트 열

		act_cmd = {t.get, t.set, t.btn, t.mode, t.auto, t.off_set};

		// count DUT outputs
		if (t.handshake && CMD_GOLDEN.exists(act_cmd)) hs_cnt[act_cmd]++;
		if (t.error)                                   err_cnt++;

		// tolerance mode : bytes can be broken on purpose -> command judging is not meaningful
		if (tol_mode) begin
			cmd_tol_skip++;
			cmd_expect_data.delete();
			cmd_prev_q.delete();
			return;
		end
		cmd_total++;

		// 0. 판정 대상 고르기
		//    "/auto<sp>" 처럼 종단 없이 끝난 명령의 error 는 다음 명령의 "/" 를 받은 뒤에 옴
		//    → 그 error 는 이전 명령 (cmd_prev_q) 으로 판정하고, 새 명령 큐 ("/") 는 그대로 둠
		if (cmd_prev_q.size() != 0 && t.error) begin
			q         = cmd_prev_q;
			from_prev = 1;
			cmd_prev_q.delete();
		end
		else q = cmd_expect_data;

		// 1. expected : search golden table for queue == "/" + cmd + " " + (CR | LF)
		if (q.size() >= 2 && q[$] inside {ASCII_CR, ASCII_LF})
			foreach (CMD_GOLDEN[k])
				if (q[0:$-1] == str2q(CMD_GOLDEN[k])) begin
					valid   = 1;
					exp_cmd = k;
				end

		// 2. compare with DUT output
		if (valid) ok = t.handshake && !t.error && (act_cmd == exp_cmd);   // valid cmd -> handshake + exactly the matching cmd
		else       ok = t.error && !t.handshake && (act_cmd == '0);        // invalid cmd -> error only

		if (ok && valid) begin                     // valid cmd   -> correct output
			command_pass++;
			`uvm_info("SCB_CMD", $sformatf("PASS       : rx = \"%s\" -> handshake + %s",
				q2str(q), cmd_label(act_cmd)), UVM_LOW)
		end
		else if (ok) begin                         // invalid cmd -> error output
			command_error_pass++;
			`uvm_info("SCB_CMD", $sformatf("ERROR_PASS : rx = \"%s\" -> error", q2str(q)), UVM_LOW)
		end
		else begin
			command_fail++;
			`uvm_error("SCB_CMD", $sformatf("CMD FAIL : rx = \"%s\" | exp = %s | act = handshake %0b, error %0b, cmd %s",
				q2str(q),
				valid ? {"handshake + ", cmd_label(exp_cmd)} : "error",
				t.handshake, t.error, cmd_label(act_cmd)))
		end

		if (!from_prev) cmd_expect_data.delete();      // done -> ready for next command (이전 명령 판정이면 새 큐 유지)
	endfunction



	virtual function void write_rx(uart_seq_item t);
		// stort expect_data for pass / fail
		rx_write ++;

		// "/" 다음 바이트까지 error 가 안 왔으면 → 종단 없는 명령에 DUT 가 error 를 안 낸 것
		if (cmd_prev_q.size() != 0) begin
			if (!tol_mode) begin
				cmd_total++;
				command_fail++;
				`uvm_error("SCB_CMD", $sformatf("CMD FAIL : rx = \"%s\" | exp = error | act = no output",
					q2str(cmd_prev_q)))
			end
			cmd_prev_q.delete();
		end

		if(t.rx_data == "/") begin
			// 종단 없이 끝난 명령 ("/" 로 시작, CR/LF 로 안 끝남) 은 결과가 늦게 오므로 보관
			if (cmd_expect_data.size() != 0 && cmd_expect_data[0] == "/" &&
			    !(cmd_expect_data[$] inside {ASCII_CR, ASCII_LF}))
				cmd_prev_q = cmd_expect_data;
			cmd_expect_data.delete();
		end
		cmd_expect_data.push_back(t.rx_data);
		
		rx_data = t.rx_data; 
	
	endfunction
	
	int total_cnt,pass_cnt, fail_cnt;
	int tx_write;
	int drv_write;

	// ---------------- loopback expected = what the driver actually sent (not mon_rx)
	//   mon_rx samples at nominal timing, so with baud error it can misread / mis-count frames.
	//   DUT tx always runs at nominal baud -> mon_tx is reliable.
	drv_frame_t drv_q[$];

	// ---------------- tolerance (baud error) result per error step
	//   index = baud_x10 / 5 -> 0 .. 20  (0.0 % .. 10.0 %, 0.5 % step)
	//   [0] = FASTER, [1] = SLOWER.  NOT counted in pass_cnt / fail_cnt (test PASS/FAIL)
	int  tol_pass [2][21];
	int  tol_fail [2][21];
	bit  tol_mode;                     // at least one baud-error frame was driven
	int  cmd_tol_skip;                 // decoder events skipped in tolerance mode

	function int tol_dir(kind_e k);
		return (k == FASTER) ? 0 : 1;
	endfunction

	virtual function void write_drv(uart_seq_item t);
		drv_frame_t f;
		f.data     = t.rx_data;
		f.kind     = t.kind;
		f.baud_x10 = t.baud_x10;
		drv_q.push_back(f);
		drv_write++;
		if (t.kind != NORMAL) tol_mode = 1;
	endfunction

	virtual function void write_tx(uart_seq_item t);
		drv_frame_t f;
		bit         ok;
		tx_write++;
		total_cnt++;

		if (drv_q.size() == 0) begin               // tx byte that was never driven
			fail_cnt++;
			`uvm_error("SCB_LOOP",$sformatf("FAIL : unexpected tx = %02h (no driven frame)",t.tx_data))
			return;
		end

		f  = drv_q.pop_front();
		ok = (f.data == t.tx_data);

		if (f.kind == NORMAL) begin                // normal frame -> real check
			if (ok) begin
				pass_cnt++;
				`uvm_info("SCB_LOOP", $sformatf("PASS : exp = %02h , act = %02h", f.data, t.tx_data), UVM_MEDIUM)
			end
			else begin
				fail_cnt++;
				`uvm_error("SCB_LOOP",$sformatf("FAIL : exp = %02h , act = %02h",f.data,t.tx_data))
			end
		end
		else begin                                 // baud-error frame -> tolerance table only
			if (ok) tol_pass[tol_dir(f.kind)][f.baud_x10/5]++;
			else    tol_fail[tol_dir(f.kind)][f.baud_x10/5]++;
			`uvm_info("SCB_TOL", $sformatf("%-4s : %s %4.1f %% exp = %02h , act = %02h",
				ok ? "PASS" : "FAIL", f.kind.name(), f.baud_x10/10.0, f.data, t.tx_data), ok ? UVM_MEDIUM : UVM_LOW)
		end
	endfunction


	// frames driven but never echoed on tx
	//   normal frame -> error,  baud-error frame -> counted as tolerance fail
	function void check_phase(uvm_phase phase);
		int normal_missing = 0;
		super.check_phase(phase);
		foreach (drv_q[i]) begin
			if (drv_q[i].kind == NORMAL) normal_missing++;
			else tol_fail[tol_dir(drv_q[i].kind)][drv_q[i].baud_x10/5]++;
		end
		if (normal_missing != 0) begin
			fail_cnt += normal_missing;
			`uvm_error("SCB_LOOP",$sformatf("%0d normal byte(s) not received on tx", normal_missing))
		end
	endfunction


	// tolerance table + largest error (from 0 %) with no fail
	function string tol_report();
		string s, col[2], lim[2];
		int    max_ok[2], first_fail[2];
		s = "";
		for (int d = 0; d < 2; d++) begin
			max_ok[d]     = -1;
			first_fail[d] = -1;
			for (int i = 0; i <= 20; i++) begin
				if (tol_pass[d][i] + tol_fail[d][i] == 0) continue;
				if (tol_fail[d][i] != 0) begin first_fail[d] = i; break; end
				max_ok[d] = i;
			end
		end
		s = {s, " [TOLERANCE]  baud error vs loopback result (not in PASS/FAIL)\n"};
		s = {s, "    error  |   FASTER (pass/fail)  |   SLOWER (pass/fail)\n"};
		for (int i = 0; i <= 20; i++) begin
			if (tol_pass[0][i] + tol_fail[0][i] + tol_pass[1][i] + tol_fail[1][i] == 0) continue;
			for (int d = 0; d < 2; d++)
				col[d] = (tol_pass[d][i] + tol_fail[d][i] == 0) ? "        -          " :
				          $sformatf("%5d / %-5d %-6s", tol_pass[d][i], tol_fail[d][i], (tol_fail[d][i] == 0) ? "OK" : "FAIL");
			s = {s, $sformatf("   %5.1f %% |  %s  |  %s\n", i*0.5, col[0], col[1])};
		end
		for (int d = 0; d < 2; d++)
			lim[d] = (max_ok[d] < 0) ? "-" : $sformatf("%0.1f %%", max_ok[d]*0.5);
		s = {s, $sformatf("   no-fail up to : FASTER %s , SLOWER %s\n", lim[0], lim[1])};
		for (int d = 0; d < 2; d++)
			lim[d] = (first_fail[d] < 0) ? "-" : $sformatf("%0.1f %%", first_fail[d]*0.5);
		s = {s, $sformatf("   first fail at : FASTER %s , SLOWER %s\n", lim[0], lim[1])};
		s = {s, $sformatf("   decoder events not judged (tolerance mode) : %0d\n", cmd_tol_skip)};
		return s;
	endfunction




	function void report_phase(uvm_phase phase);
		string s;
		bit    loop_ok;
		bit    cmd_ok;

		super.report_phase(phase);

		loop_ok = (fail_cnt == 0);
		cmd_ok  = (command_fail == 0);

		s = "\n";
		s = {s, "==================================================\n"};
		s = {s, "                 UART SCOREBOARD\n"};
		s = {s, "==================================================\n"};
		s = {s, $sformatf(" [LOOPBACK]  driven  : %5d    tx byte : %5d    (mon_rx : %0d)\n", drv_write, tx_write, rx_write)};
		s = {s, $sformatf("             pass    : %5d    fail    : %5d   -> %s\n",
		                  pass_cnt, fail_cnt, loop_ok ? "PASS" : "FAIL")};
		s = {s, "--------------------------------------------------\n"};
		s = {s, $sformatf(" [COMMAND]   judged  : %5d\n", cmd_total)};
		s = {s, $sformatf("             command_pass       : %5d   (valid cmd   -> handshake)\n", command_pass)};
		s = {s, $sformatf("             command_error_pass : %5d   (invalid cmd -> error)\n",   command_error_pass)};
		s = {s, $sformatf("             command_fail       : %5d   -> %s\n",
		                  command_fail, cmd_ok ? "PASS" : "FAIL")};
		s = {s, "--------------------------------------------------\n"};
		s = {s, " [DUT OUTPUT]\n"};
		foreach (CMD_GOLDEN[k])
			s = {s, $sformatf("             %-7s : %5d\n", cmd_label(k), hs_cnt[k])};
		s = {s, $sformatf("             %-7s : %5d\n", "error", err_cnt)};
		if (tol_mode) begin
			s = {s, "--------------------------------------------------\n"};
			s = {s, tol_report()};
		end
		s = {s, "==================================================\n"};
		s = {s, $sformatf(" RESULT : %s\n", (loop_ok && cmd_ok) ? "*** TEST PASSED ***" : "*** TEST FAILED ***")};
		s = {s, "=================================================="};

		`uvm_info(get_type_name(), s, UVM_NONE)
	endfunction


endclass	


//
//

// 모니터 3개 → imp 3개 (uvm_subscriber 는 입력이 1개뿐이라 uvm_component 사용)
//   imp 타입은 uart_package 의 `uvm_analysis_imp_decl(_rx/_tx/_cmd) 를 scb 와 같이 씀
class uart_cov extends uvm_component;

		`uvm_component_utils(uart_cov)

		uvm_analysis_imp_tx  #(uart_seq_item,uart_cov) imp_tx;
		uvm_analysis_imp_rx  #(uart_seq_item,uart_cov) imp_rx;
		uvm_analysis_imp_cmd #(uart_seq_item,uart_cov) imp_cmd;
		uvm_analysis_imp_drv #(uart_seq_item,uart_cov) imp_drv;

		// ---------------- 5. 보드레이트 오차 (driver 가 보낸 프레임)
		//   방향 2 (FASTER / SLOWER) x 오차 21 단계 (0.0 ~ 10.0 %, 0.5 %) = 42 칸
		//   NORMAL 프레임은 샘플하지 않음
		covergroup cg_baud with function sample(kind_e k, int unsigned x10);
			option.per_instance = 1;
			cp_dir : coverpoint k   { bins faster = {FASTER}; bins slower = {SLOWER}; }
			cp_err : coverpoint x10 { bins pct[] = {0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95, 100}; }
			x_dir_err : cross cp_dir, cp_err;
		endgroup

		virtual function void write_drv(uart_seq_item t);
			if (t.kind != NORMAL) cg_baud.sample(t.kind, t.baud_x10);
		endfunction

		byte_q_t cmd_q;                    // "/" 부터 모은 rx 바이트 (scb 와 같은 규칙)
		byte_q_t cmd_prev_q;               // 종단 없이 끝난 이전 명령 (늦게 오는 error 대기, scb 와 같은 규칙)




		//----------------- 0.interval
		covergroup cg_interval with function sample(longint check_interval);
			option.per_instance = 1; 
			cp_interval : coverpoint check_interval {
					bins interval [] = {[0:65]}; 
			}
		endgroup








		// ---------------- 1. 바이트 종류 (mon_rx / mon_tx)
		covergroup cg_byte with function sample(bit [7:0] b);
			option.per_instance = 1;
			cp_byte : coverpoint b {
				bins slash = {8'h2F};
				bins cr    = {8'h0D};
				bins lf    = {8'h0A};
				bins space = {8'h20};
				bins lower = {[8'h61:8'h7A]};
				bins upper = {[8'h41:8'h5A]};
				bins digit = {[8'h30:8'h39]};
				bins other = default;          // default 는 커버리지 % 계산에서 제외
			}
		endgroup



		// ---------------- 2. DUT 디코더 출력 (mon_cmd)
		covergroup cg_out with function sample(bit hs, bit err, bit [5:0] out);
			option.per_instance = 1;
			cp_hs_cmd : coverpoint out iff (hs) {
				bins get  = {6'b100000};
				bins set  = {6'b010000};
				bins btn  = {6'b001000};
				bins mode = {6'b000100};
				bins auto = {6'b000010};
				bins off  = {6'b000001};
			}
			cp_err : coverpoint err { bins error = {1}; }
		endgroup

		// ---------------- 3. 명령 단위 (rx 큐 파싱 + DUT 결과)
		//   valid   : 큐가 "/" + 명령어 + " " + (CR|LF) 인지
		//   hs      : DUT 결과 (1 = handshake, 0 = error)
		//   exp_cmd : valid 일 때 어떤 명령인지 (CMD_GOLDEN 과 같은 one-hot)
		//   sp_cnt  : 큐 안의 공백 개수 / last : 판독 시점의 마지막 바이트
		covergroup cg_cmd with function sample(bit valid, bit hs, bit [5:0] exp_cmd, int sp_cnt, bit [7:0] last);
			option.per_instance = 1;

			cp_valid  : coverpoint valid { bins valid = {1}; bins invalid = {0}; }
			cp_result : coverpoint hs    { bins handshake = {1}; bins error = {0}; }

			// 정상 → handshake, 오류 → error 두 경우가 모두 나왔는지
			//   반대 조합은 DUT 버그 (scb 가 fail 로 잡음) → 커버리지 목표에서 제외
			x_valid_result : cross cp_valid, cp_result {
				ignore_bins dut_bug = (binsof(cp_valid.valid)   && binsof(cp_result.error)) ||
				                      (binsof(cp_valid.invalid) && binsof(cp_result.handshake));
			}

			cp_cmd : coverpoint exp_cmd iff (valid) {
				bins get  = {6'b100000};
				bins set  = {6'b010000};
				bins btn  = {6'b001000};
				bins mode = {6'b000100};
				bins auto = {6'b000010};
				bins off  = {6'b000001};
			}

			cp_space : coverpoint sp_cnt {
				bins none     = {0};               // 공백 누락
				bins one      = {1};               // 정상
				bins two_plus = {[2:$]};           // 공백 초과
			}

			cp_term : coverpoint last {
				bins cr    = {ASCII_CR};
				bins lf    = {ASCII_LF};
				bins other = default;              // 종단 전에 에러가 난 경우
			}

			// 명령 6종 × CR / LF
			x_cmd_term : cross cp_cmd, cp_term;
		endgroup


		// ---------------- 4. 오류 종류 (rx 바이트로 분류, classify_cmd) × DUT 결과
		//   res : 0 = 출력 없음, 1 = handshake, 2 = error
		//   x_kind_res 목표 : NONE → handshake, NO_SLASH → 없음, 나머지 7 종 → error
		//                     (그 외 조합은 DUT 버그 또는 GARBAGE → 목표에서 제외)
		covergroup cg_err with function sample(err_e kind, bit [1:0] res);
			option.per_instance = 1;
			cp_kind : coverpoint kind;
			cp_res  : coverpoint res { bins none = {0}; bins handshake = {1}; bins error = {2}; }
			x_kind_res : cross cp_kind, cp_res {
				ignore_bins garbage      = binsof(cp_kind) intersect {ERR_GARBAGE};
				ignore_bins none_bad     = binsof(cp_kind) intersect {ERR_NONE}     && !binsof(cp_res.handshake);
				ignore_bins noslash_bad  = binsof(cp_kind) intersect {ERR_NO_SLASH} && !binsof(cp_res.none);
				ignore_bins err_bad      = binsof(cp_kind) intersect {[ERR_CHAR_MISS:ERR_TERM_MISS]} && !binsof(cp_res.error);
			}
		endgroup

		// cg_err 용 수집 상태
		//   명령은 "/" 에서 시작해서 CR/LF(포함) 또는 다음 "/" 에서 끝남 (error 가 나도 끝까지 모음)
		//   끝난 명령은 pend 로 옮겨 두고, DUT 출력은 몇 clk 뒤에 오므로 "다음 rx 바이트" 가 올 때 확정
		//     예) /get \r  : CR 에서 pend → handshake 가 pend 로 → 다음 바이트에서 sample
		//         /get  →/ : 다음 "/" 에서 pend → 그 "/" 때문에 난 error 가 pend 로 (TERM_MISS)
		byte_q_t  err_cur_q;           // 지금 모으는 명령 ("/" 부터)
		bit       err_collecting;
		bit [1:0] err_cur_res;
		byte_q_t  err_idle_q;          // 명령 밖에서 들어온 바이트 ("/" 없는 입력)
		bit [1:0] err_idle_res;
		byte_q_t  err_pend_q;          // 끝났지만 DUT 결과를 기다리는 명령
		bit [1:0] err_pend_res;
		bit       err_pend_valid;
		int       err_kind_cnt [err_e];

		function void err_finish_pend();
			err_e kind;
			if (!err_pend_valid) return;
			kind = classify_cmd(err_pend_q);
			cg_err.sample(kind, err_pend_res);
			if (err_kind_cnt.exists(kind)) err_kind_cnt[kind]++;
			else                           err_kind_cnt[kind] = 1;
			`uvm_info("COV_ERR", $sformatf("%-15s rx = \"%s\" -> %s", kind.name(), q2str(err_pend_q),
				(err_pend_res == 1) ? "handshake" : (err_pend_res == 2) ? "error" : "none"), UVM_MEDIUM)
			err_pend_valid = 0;
			err_pend_q.delete();
		endfunction

		function void err_to_pend(byte_q_t q, bit [1:0] res);
			err_pend_q     = q;
			err_pend_res   = res;
			err_pend_valid = 1;
		endfunction

		// mon_rx 바이트마다 호출
		function void err_rx(bit [7:0] b);
			err_finish_pend();                           // 이전에 끝난 명령은 결과가 이미 왔음 → 확정

			if (b == "/") begin
				if (err_collecting)            err_to_pend(err_cur_q,  err_cur_res);    // 종단 없이 끝남
				else if (err_idle_q.size())    err_to_pend(err_idle_q, err_idle_res);   // "/" 없는 쓰레기
				err_cur_q.delete();
				err_cur_q.push_back(b);
				err_cur_res    = 0;
				err_collecting = 1;
				err_idle_q.delete();
				err_idle_res   = 0;
			end
			else if (err_collecting) begin
				err_cur_q.push_back(b);
				if (b inside {ASCII_CR, ASCII_LF}) begin
					err_to_pend(err_cur_q, err_cur_res);
					err_cur_q.delete();
					err_collecting = 0;
				end
			end
			else begin                                   // 명령 밖
				if (b inside {ASCII_CR, ASCII_LF}) begin
					if (err_idle_q.size()) begin          // 예) "get \r"  (CRLF 의 LF 는 idle_q 가 비어 있어서 무시)
						err_idle_q.push_back(b);
						err_to_pend(err_idle_q, err_idle_res);
					end
					err_idle_q.delete();
					err_idle_res = 0;
				end
				else err_idle_q.push_back(b);
			end
		endfunction

		// mon_cmd 이벤트마다 호출 : 결과를 기다리는 명령이 있으면 그쪽, 아니면 지금 모으는 쪽
		function void err_out(bit hs);
			bit [1:0] r = hs ? 2'd1 : 2'd2;
			if (err_pend_valid && err_pend_res == 0) err_pend_res = r;
			else if (err_collecting)                 err_cur_res  = r;
			else                                     err_idle_res = r;
		endfunction


		function new(string name = "uart_cov", uvm_component parent);
			super.new(name, parent);
			cg_byte = new();                       // covergroup 은 new 안에서 생성
			cg_out  = new();
			cg_cmd  = new();
			cg_interval = new();
			cg_err      = new();
			cg_baud     = new();
		endfunction


		function void build_phase(uvm_phase phase);
			super.build_phase(phase);
			`uvm_info("uart_cov","[BUILD - COVERAGE]",UVM_LOW)
			imp_tx  = new("imp_tx",this);
			imp_rx  = new("imp_rx",this);
			imp_cmd = new("imp_cmd",this);
			imp_drv = new("imp_drv",this);
		endfunction


		// mon_rx : 바이트 종류 샘플 + "/" 부터 수집
		virtual function void write_rx(uart_seq_item t);
			cg_byte.sample(t.rx_data);
			if (t.check_interval >= 0) cg_interval.sample(t.check_interval);   // 첫 프레임(-1) 제외
			cmd_prev_q.delete();                 // 이전 명령의 늦은 error 는 "/" 직후에만 옴 (scb 와 같은 규칙)
			if (t.rx_data == "/") begin
				if (cmd_q.size() != 0 && cmd_q[0] == "/" && !(cmd_q[$] inside {ASCII_CR, ASCII_LF}))
					cmd_prev_q = cmd_q;          // 종단 없이 끝난 명령 → 결과 대기
				cmd_q.delete();
			end
			cmd_q.push_back(t.rx_data);
			err_rx(t.rx_data);
		endfunction


		// mon_tx : echo 바이트도 같은 bin 으로
		virtual function void write_tx(uart_seq_item t);
			cg_byte.sample(t.tx_data);
		endfunction


		// mon_cmd : DUT 출력 샘플 + 큐 파싱 후 명령 단위 샘플
		virtual function void write_cmd(uart_seq_item t);
			bit [5:0] out;
			bit [5:0] exp_cmd = '0;
			bit       valid   = 0;
			int       sp_cnt  = 0;
			bit [7:0] last    = '0;
			bit       from_prev = 0;
			byte_q_t  q;

			out = {t.get, t.set, t.btn, t.mode, t.auto, t.off_set};
			cg_out.sample(t.handshake, t.error, out);
			err_out(t.handshake);

			// 종단 없이 끝난 이전 명령의 늦은 error → 이전 명령으로 sample, 새 명령 큐 ("/") 유지
			if (cmd_prev_q.size() != 0 && t.error) begin
				q         = cmd_prev_q;
				from_prev = 1;
				cmd_prev_q.delete();
			end
			else q = cmd_q;

			if (q.size() != 0) begin
				last = q[$];
				foreach (q[i]) if (q[i] == " ") sp_cnt++;

				if (q.size() >= 2 && last inside {ASCII_CR, ASCII_LF})
					foreach (CMD_GOLDEN[k])
						if (q[0:$-1] == str2q(CMD_GOLDEN[k])) begin
							valid   = 1;
							exp_cmd = k;
						end
			end

			cg_cmd.sample(valid, t.handshake, exp_cmd, sp_cnt, last);
			if (!from_prev) cmd_q.delete();
		endfunction


		// 시뮬 끝 : 결과 대기 중인 명령 / 아직 안 끝난 명령 확정
		function void extract_phase(uvm_phase phase);
			super.extract_phase(phase);
			err_finish_pend();
			if (err_collecting && err_cur_q.size()) begin
				err_to_pend(err_cur_q, err_cur_res);
				err_finish_pend();
			end
			else if (err_idle_q.size()) begin
				err_to_pend(err_idle_q, err_idle_res);
				err_finish_pend();
			end
		endfunction


		function void report_phase(uvm_phase phase);
			string s;
			err_e  e;
			super.report_phase(phase);
			s = "\n";
			s = {s, "==================================================\n"};
			s = {s, "                 UART COVERAGE\n"};
			s = {s, "==================================================\n"};
			s = {s, $sformatf(" cg_interval (rx frame gap 0~65) : %6.2f %%\n", cg_interval.get_inst_coverage())};
			s = {s, $sformatf(" cg_byte  (rx/tx byte kind)      : %6.2f %%\n", cg_byte.get_inst_coverage())};
			s = {s, $sformatf(" cg_out   (DUT handshake/error)  : %6.2f %%\n", cg_out.get_inst_coverage())};
			s = {s, $sformatf(" cg_cmd   (command level)        : %6.2f %%\n", cg_cmd.get_inst_coverage())};
			s = {s, $sformatf("   x_valid_result                : %6.2f %%\n", cg_cmd.x_valid_result.get_inst_coverage())};
			s = {s, $sformatf("   x_cmd_term                    : %6.2f %%\n", cg_cmd.x_cmd_term.get_inst_coverage())};
			s = {s, $sformatf(" cg_baud  (baud error dir x 0.5%%): %6.2f %%\n", cg_baud.get_inst_coverage())};
			s = {s, $sformatf(" cg_err   (error kind x result)  : %6.2f %%\n", cg_err.get_inst_coverage())};
			s = {s, $sformatf("   cp_kind                       : %6.2f %%\n", cg_err.cp_kind.get_inst_coverage())};
			s = {s, $sformatf("   x_kind_res                    : %6.2f %%\n", cg_err.x_kind_res.get_inst_coverage())};
			s = {s, "--------------------------------------------------\n"};
			s = {s, " [ERROR KIND observed on rx]\n"};
			e = e.first();
			forever begin
				s = {s, $sformatf("   %-17s : %5d\n", e.name(), err_kind_cnt.exists(e) ? err_kind_cnt[e] : 0)};
				if (e == e.last()) break;
				e = e.next();
			end
			s = {s, "=================================================="};
			`uvm_info(get_type_name(), s, UVM_NONE)
		endfunction

endclass





///////////////////////////////////////////////////////ENVIRONMENT////////////////////////////////////////////////////////////////////


class uart_env extends uvm_env;

		`uvm_component_utils(uart_env)

		uart_agent_rx agt_rx;
		uart_agent_tx agt_tx;
		uart_agent_cmd agt_cmd;
		uart_scb   scb;
		uart_cov   cov;

		function new (string name = "uart_env" , uvm_component parent);
			super.new(name, parent);
		endfunction 

		
		function void build_phase(uvm_phase phase); 
			super.build_phase(phase);
			`uvm_info("uart_env","[BUILD - ENVIRONMENT]",UVM_LOW)
			agt_rx  = uart_agent_rx::type_id::create("agt_rx",this);
			agt_tx = uart_agent_tx::type_id::create("agt_tx",this);
			agt_cmd = uart_agent_cmd::type_id::create("agt_cmd",this);
			scb     = uart_scb::type_id::create("scb",this);
			cov     = uart_cov::type_id::create("cov",this);
		endfunction 


	function void connect_phase(uvm_phase phase);
		super.connect_phase(phase);
		`uvm_info("uart_env","[CONNECT - ENV]",UVM_LOW)
		agt_rx.mon_rx.port.connect(scb.imp_rx); // env에서 모니터와 스코어보드를 연결한다
		agt_tx.mon_tx.port.connect(scb.imp_tx);
		agt_cmd.mon_cmd.port.connect(scb.imp_cmd);

		// coverage : 같은 모니터 포트를 하나 더 연결 (analysis port 는 1:N)
		agt_rx.mon_rx.port.connect(cov.imp_rx);
		agt_tx.mon_tx.port.connect(cov.imp_tx);
		agt_cmd.mon_cmd.port.connect(cov.imp_cmd);

		// driver 가 보낸 프레임 정보 (오차 % 포함)
		agt_rx.drv.drv_port.connect(scb.imp_drv);
		agt_rx.drv.drv_port.connect(cov.imp_drv);


	//	agt.mon.sender.connect(cov.analysis_export);
  		
	endfunction


endclass

////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////


class base_uart_test extends uvm_test;
		`uvm_component_utils(base_uart_test)       // 컴포넌트는 uvm test와 연결
		
		uart_env env;
		base_uart_seq seq;

		function new (string name="base_uart_test" , uvm_component parent);
			super.new(name, parent);
		endfunction 

	

		function void build_phase(uvm_phase phase); 
			super.build_phase(phase);
			`uvm_info("base_uart_test","[BUILD - TEST]",UVM_LOW)
			env = uart_env::type_id::create("env",this);
			seq = base_uart_seq::type_id::create("seq",this);
		endfunction 



		task run_phase(uvm_phase phase);// run_task라고 생각하면 된다 
			phase.raise_objection(this); // 시퀀스 -> 시퀀서 -> 드라이버  시작을 알림  
			`uvm_info("base_uart_test","[TEST_BASE - RUN]",UVM_LOW)
			seq.start(env.agt_rx.uart_sqr); // env 내부 agt 의 시퀀서에게 시퀀스를 전달하라고 신호를 보냄 
			#(BAUD_TIME*10*2);	// 마지막 rx 바이트가 tx 로 나올 시간 확보 (프레임 2개)
			`uvm_info("uvm_test_","[TEST_BASE - END]",UVM_LOW)
			phase.drop_objection(this); // drop - 끝 // run_phase 종료 i
		endtask 
		
		

		function void end_of_elaboration_phase(uvm_phase phase);
				uvm_factory f = uvm_factory::get();
				uvm_root::get().print_topology();
				f.print();
		endfunction

endclass


class uart_fast_test extends base_uart_test;
		`uvm_component_utils(uart_fast_test)       // 컴포넌트는 uvm test와 연결

		function new (string name = "uart_fast_test", uvm_component parent);
			super.new(name, parent);
		endfunction 

		virtual function void build_phase(uvm_phase phase); 
			base_uart_seq::type_id::set_type_override(uart_fast_seq::get_type());
			super.build_phase(phase);
		endfunction

endclass


class uart_burst_test extends base_uart_test;
		`uvm_component_utils(uart_burst_test)       // 컴포넌트는 uvm test와 연결

		function new (string name = "uart_burst_test", uvm_component parent);
			super.new(name, parent);
		endfunction 

		virtual function void build_phase(uvm_phase phase); 
			base_uart_seq::type_id::set_type_override(uart_burst_seq::get_type());
			super.build_phase(phase);
		endfunction

endclass


class uart_normal_test extends base_uart_test;
		`uvm_component_utils(uart_normal_test)

		function new (string name = "uart_normal_test", uvm_component parent);
			super.new(name, parent);
		endfunction 

		virtual function void build_phase(uvm_phase phase); 
			base_uart_seq::type_id::set_type_override(uart_normal_seq::get_type());
			super.build_phase(phase);
		endfunction

endclass
class uart_slow_test extends base_uart_test;
		`uvm_component_utils(uart_slow_test)

		function new (string name = "uart_slow_test", uvm_component parent);
			super.new(name, parent);
		endfunction 

		virtual function void build_phase(uvm_phase phase); 
			base_uart_seq::type_id::set_type_override(uart_slow_seq::get_type());
			super.build_phase(phase);
		endfunction

endclass


module tb_uart;
	logic clk = 0;
	uart_interface uart_if(clk);
	
always #5 clk = ~clk;

uart_loopback_top dut(

		       .i_clk       (clk      ),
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
	$fsdbDumpvars(0,tb_uart,"+mda");


end


initial begin 

	uvm_config_db #(virtual uart_interface)::set(null,"*","uart_vif",uart_if);

	// 로그 시간(%t) 표시 단위 : us, 소수점 3자리 (예: @ 992.450 us)
	//   $timeformat(단위 10^n 초, 소수점 자리수, 접미사, 최소 폭)
	$timeformat(-6, 3, " us", 0);

	run_test();


	$finish;

end


endmodule





