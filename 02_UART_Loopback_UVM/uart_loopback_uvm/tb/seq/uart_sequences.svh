`ifndef UART_SEQUENCES_SVH
`define UART_SEQUENCES_SVH

// 명령 1개 = "/" + 명령어 + " " + CR/LF 를 byte 큐로 만든 뒤 1 byte 씩 item 으로 전송
// (item 은 1 byte 그대로 -> driver / mon_rx / mon_tx / loopback scb 수정 없음)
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

	function new(string name = "base_uart_seq");
		super.new(name);
	endfunction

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

	// 명령어 글자 수 : auto = 4, 나머지 = 3 (EXTRA 는 맨 뒤에도 넣을 수 있게 +1)
	constraint c_err_pos {
		if (cmd == CMD_AUTO) err_pos < 4 + (err_kind == ERR_CHAR_EXTRA);
		else                 err_pos < 3 + (err_kind == ERR_CHAR_EXTRA);
	}

	// 어떤 명령어에도 안 쓰이는 소문자만 사용 -> 교체/추가해도 다른 유효 명령이 되지 않음
	//   (명령어에 쓰이는 글자 : g e t s b n m o d a u f)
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

	// ---------------- 명령어 -> 문자열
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

	// ---------------- 랜덤 필드 -> cmd_bytes 큐
	function void build_bytes();
		string    name;
		bit [7:0] word[$];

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
			ERR_UPPER      : word[err_pos] = word[err_pos] - 8'h20;   // 'a'(61) -> 'A'(41)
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
			if      (cmd_bytes[i] == ASCII_CR)             s = {s, "\\r"};
			else if (cmd_bytes[i] == ASCII_LF)             s = {s, "\\n"};
			else if (cmd_bytes[i] == " ")                  s = {s, "<sp>"};
			else if (cmd_bytes[i] inside {[8'h21:8'h7E]})  s = {s, string'(cmd_bytes[i])};
			else                                           s = {s, $sformatf("<%02h>", cmd_bytes[i])};
		end
		return s;
	endfunction

	// byte 1개 랜덤화 : 자식 시퀀스는 이 함수만 오버라이드해서 kind(baud) / interval 을 바꿈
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

// ---------------- 시나리오별 파생 시퀀스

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
		if (!item.randomize() with { rx_data == local::data; kind == NORMAL; })
			`uvm_fatal("SEQ", "Normal Frame randomize fail")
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

// 바이트 사이 간격 0 -> 연속 전송
class uart_burst_seq extends base_uart_seq;
	`uvm_object_utils(uart_burst_seq)
	function new(string name = "uart_burst_seq"); super.new(name); endfunction

	virtual function void item_random(uart_seq_item item, bit [7:0] data);
		if (!item.randomize() with { rx_data == local::data; kind == NORMAL; interval == '0; })
			`uvm_fatal("SEQ", "Burst Frame randomize fail")
	endfunction
endclass

`endif
