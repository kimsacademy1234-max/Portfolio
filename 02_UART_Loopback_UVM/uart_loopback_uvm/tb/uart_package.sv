

// 테스트 목록:
//   base_uart_test   (FASTER / NORMAL / SLOWER 혼합)
//   uart_normal_test (NORMAL baud, interval 0~65)
//   uart_fast_test   (FASTER 0.0~10.0 %, 0.5 % 간격)
//   uart_slow_test   (SLOWER 0.0~10.0 %, 0.5 % 간격)
//   uart_burst_test  (NORMAL baud, interval = 0 연속 전송)




`include "uvm_macros.svh"

package uart_package;

	import uvm_pkg::*;     // 아래 `uvm_analysis_imp_decl 이 uvm_port_base 등을 쓰므로 필요

	parameter BAUD_TIME = 100_000_000/9600*10;

	// 보드레이트 오차는 seq_item 의 rand baud_x10 (0.0 ~ 10.0 %, 0.5 % 간격) 로 정함


	typedef enum bit[1:0] {FASTER,NORMAL,SLOWER} kind_e;

	// 허용 오차 측정 : 오차 프레임 뒤에 추가하는 idle (bit 수) → 프레임마다 재동기화
	parameter int TOL_GUARD_BITS = 2;

	// driver 가 보낸 프레임 1 개 (scoreboard loopback 기대값 / tolerance 집계용)
	typedef struct {
		bit [7:0]    data;
		kind_e       kind;
		int unsigned baud_x10;     // 오차 % x 10
	} drv_frame_t;


	// ---------------- 명령어 시퀀스 (uart_cmd_seq)
	parameter CMD_NUM = 200;              // 보낼 명령 개
	parameter bit [7:0] ASCII_CR = 8'h0D;
	parameter bit [7:0] ASCII_LF = 8'h0A;

	typedef enum {CMD_GET, CMD_SET, CMD_BTN, CMD_MOD, CMD_AUTO, CMD_OFF} cmd_e;

	typedef enum {TERM_NONE, TERM_CR, TERM_LF, TERM_CRLF} term_e;

	typedef enum {
		ERR_NONE,          // /get \r      정상
		ERR_NO_SLASH,      // get \r       / 누락   → DUT 아무 출력 없음
		ERR_CHAR_MISS,     // /gt \r       글자 1개 삭제
		ERR_CHAR_EXTRA,    // /gext \r     글자 1개 추가
		ERR_TYPO,          // /gxt \r      글자 1개 교체
		ERR_UPPER,         // /gEt \r      글자 1개 대문자
		ERR_SPACE_MISS,    // /get\r       space_en = 0 → ""
		ERR_SPACE_EXTRA,   // /get  \r     공백 2개
		ERR_TERM_MISS,     // /get         CR/LF 누락 → 다음 '/' 에서 error
		ERR_GARBAGE        // 랜덤 1~7 byte
	} err_e;


	// ---------------- 명령 판독 (agent3 / scoreboard)
	// 바이트 큐 타입 : agent3 가 "/" 부터 모은 값, 정답 값 모두 이 타입으로 통일
	typedef bit [7:0] byte_q_t[$];

	// 정답표 : 명령어별 "/" + 명령어 + " "  (CR/LF 는 둘 중 하나라 따로 검사)
	const string CMD_GOLDEN [bit [5:0]] = '{
		6'b100000 : "/get ",
		6'b010000 : "/set ",
		6'b001000 : "/btn ",
		6'b000100 : "/mod ",
		6'b000010 : "/auto ",
		6'b000001 : "/off "
	};

	// string → 바이트 큐  ("/get " → {8'h2F, 8'h67, 8'h65, 8'h74, 8'h20})
	function automatic byte_q_t str2q(string s);
		byte_q_t q;
		foreach (s[i]) q.push_back(s[i]);
		return q;
	endfunction

	// 바이트 1개 → 로그용 문자열 ("\r", "<sp>", "a" ...)
	function automatic string b2str(bit [7:0] b);
		byte_q_t q;
		q.push_back(b);
		return q2str(q);
	endfunction

	// 바이트 큐 → 로그용 문자열  (CR → \r, LF → \n, 공백 → <sp>, 비출력 문자 → <hex>)
	function automatic string q2str(byte_q_t q);
		string s = "";
		foreach (q[i]) begin
			if      (q[i] == ASCII_CR)              s = {s, "\\r"};
			else if (q[i] == ASCII_LF)              s = {s, "\\n"};
			else if (q[i] == " ")                   s = {s, "<sp>"};
			else if (q[i] inside {[8'h21:8'h7E]})   s = {s, string'(q[i])};
			else                                    s = {s, $sformatf("<%02h>", q[i])};
		end
		return s;
	endfunction

	// ---------------- 끝난 명령 1개의 바이트 열 → 오류 종류 분류 (관측 기반, coverage / scb 공용)
	//   q : "/" 부터 종단(CR/LF) 또는 다음 "/" 직전까지 모은 바이트
	//       ("/" 없이 idle 에서 CR/LF 까지 모은 것도 가능 → ERR_NO_SLASH 판별)
	//   규칙 : "/" 와 종단을 떼고, 끝의 공백 개수를 센 뒤 남은 글자를 정답 명령어와 비교
	//     일치          → 공백 1 + 종단 : NONE / 공백 0 : SPACE_MISS / 공백 2+ : SPACE_EXTRA / 종단 없음 : TERM_MISS
	//     1 글자 차이   → 대문자만 다르면 UPPER, 아니면 TYPO
	//     1 글자 많음   → CHAR_EXTRA,  1 글자 적음 → CHAR_MISS
	//     그 외         → GARBAGE

	// longer 에서 1 개를 빼면 shorter 와 같아지는지 (글자 1개 추가/삭제 판별)
	function automatic bit drop1_eq(byte_q_t longer, byte_q_t shorter);
		byte_q_t t;
		if (longer.size() != shorter.size() + 1) return 0;
		for (int i = 0; i < longer.size(); i++) begin
			t = longer;
			t.delete(i);
			if (t == shorter) return 1;
		end
		return 0;
	endfunction

	// "/get " → "get"
	function automatic byte_q_t golden_word(string g);
		byte_q_t w;
		w = str2q(g);
		void'(w.pop_front());
		void'(w.pop_back());
		return w;
	endfunction

	function automatic err_e classify_cmd(byte_q_t q);
		byte_q_t body, word;
		bit      has_slash, has_term;
		int      sp = 0, diff, diff_i;

		body      = q;
		has_slash = (body.size() != 0 && body[0] == "/");
		if (has_slash) void'(body.pop_front());
		has_term  = (body.size() != 0 && body[$] inside {ASCII_CR, ASCII_LF});
		if (has_term)  void'(body.pop_back());
		while (body.size() != 0 && body[$] == " ") begin
			sp++;
			void'(body.pop_back());
		end

		// 1. 명령어 글자가 정확히 일치
		foreach (CMD_GOLDEN[k]) begin
			word = golden_word(CMD_GOLDEN[k]);
			if (body == word) begin
				if (!has_slash) return ERR_NO_SLASH;
				if (sp == 0)    return ERR_SPACE_MISS;
				if (sp >= 2)    return ERR_SPACE_EXTRA;
				return has_term ? ERR_NONE : ERR_TERM_MISS;
			end
		end

		// 2. 글자 단위 오류는 "/" + 공백 1 + 종단이 정상일 때만 인정
		if (!has_slash || sp != 1 || !has_term) return ERR_GARBAGE;

		foreach (CMD_GOLDEN[k]) begin
			word = golden_word(CMD_GOLDEN[k]);
			if (body.size() == word.size()) begin
				diff = 0;
				foreach (body[i]) if (body[i] != word[i]) begin diff++; diff_i = i; end
				if (diff == 1)
					return (body[diff_i] inside {[8'h41:8'h5A]} && (body[diff_i] + 8'h20) == word[diff_i]) ? ERR_UPPER : ERR_TYPO;
			end
			if (drop1_eq(body, word)) return ERR_CHAR_EXTRA;
			if (drop1_eq(word, body)) return ERR_CHAR_MISS;
		end
		return ERR_GARBAGE;
	endfunction

`uvm_analysis_imp_decl(_tx)
`uvm_analysis_imp_decl(_rx)
`uvm_analysis_imp_decl(_cmd)
`uvm_analysis_imp_decl(_drv)


endpackage
