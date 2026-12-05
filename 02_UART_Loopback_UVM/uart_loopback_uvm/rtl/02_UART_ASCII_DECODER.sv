`timescale 1ns / 1ps


// (merge) i_reset → i_rst (v2 포트 규칙)
//
// 명령 형식 :  "/" + 명령어 + " " + CR 또는 LF
//   /get  → o_get       /btn  → o_btn       /set  → o_set
//   /mod  → o_mode      /auto → o_auto      /off  → o_off_set
//
// 성공 : o_handshake 와 해당 모드 신호가 같은 클럭에 1클럭 펄스
// 실패 : 형식이 틀리면 o_error 1클럭 펄스 후 IDLE (틀린 글자가 "/" 면 바로 새 명령 시작)
module UART_ASCII_DECODER#(

		parameter BIT_WIDTH = 8

		)(

			input  logic i_clk,i_rst,
			input  logic [BIT_WIDTH-1:0] i_ascii,
			input  logic i_enable,
			output logic o_error,
			output logic o_pop,
			output logic o_handshake,
			output logic o_get,
			output logic o_btn,
			output logic o_set,
			output logic o_off_set,
			output logic o_mode,
			output logic o_auto

		 );

		localparam [BIT_WIDTH-1:0] START_CHAR = "/";
		localparam [BIT_WIDTH-1:0] CR = 8'h0D;
		localparam [BIT_WIDTH-1:0] LF = 8'h0A;


		typedef enum logic [3:0] {
			IDLE,
			SLASH,
			SPACE,

			g, e, t,

			m, o, d,

			b, n,

			a, u,

			s, f, ff       // ff : /off 의 두 번째 f

		} state_t;

state_t n_state,c_state;

logic get_state,n_get_state;
logic btn_state,n_btn_state;
logic mode_state,n_mode_state;
logic auto_state,n_auto_state;
logic set_state,n_set_state;
logic off_state,n_off_state;

logic handshake,n_handshake;
logic error,n_error;
logic bad, done;
logic w_byte;
assign w_byte = i_enable;   // (fix) "logic w_byte = i_enable;" 은 초기값 대입이라 i_enable 을 따라가지 않음


assign o_pop       = w_byte;
assign o_error     = error;
assign o_handshake = handshake;
assign o_get       = handshake & get_state;
assign o_btn       = handshake & btn_state;
assign o_mode      = handshake & mode_state;
assign o_auto      = handshake & auto_state;
assign o_set       = handshake & set_state;
assign o_off_set   = handshake & off_state;


always@(posedge i_clk,posedge i_rst)begin
	if(i_rst)begin
		c_state    <= IDLE;
		get_state  <= 0;
		btn_state  <= 0;
		mode_state <= 0;
		set_state  <= 0;
		off_state  <= 0;
		auto_state <= 0;
		handshake  <= 0;
		error      <= 0;
	end
	else begin
		c_state    <= n_state;
		get_state  <= n_get_state;
		btn_state  <= n_btn_state;
		mode_state <= n_mode_state;
		auto_state <= n_auto_state;
		set_state  <= n_set_state;
		off_state  <= n_off_state;
		handshake  <= n_handshake;
		error      <= n_error;
	end
end


always@(*)begin

	n_state      = c_state;
	n_get_state  = get_state;
	n_btn_state  = btn_state;
	n_mode_state = mode_state;
	n_auto_state = auto_state;
	n_set_state  = set_state;
	n_off_state  = off_state;
	n_handshake  = 0;
	n_error      = 0;
	bad          = 0;
	done         = 0;

	// IDLE 에서는 모드 플래그 정리 (handshake 펄스가 나간 다음 클럭에 지워짐)
	if(c_state == IDLE)begin
		n_get_state  = 0;
		n_btn_state  = 0;
		n_mode_state = 0;
		n_auto_state = 0;
		n_set_state  = 0;
		n_off_state  = 0;
	end

	if(w_byte)begin

		case(c_state)

			IDLE : begin
				if(i_ascii == START_CHAR) n_state = SLASH;
			end

			SLASH : begin
				case(i_ascii)
					"g"     : begin n_state = g; n_get_state  = 1; end
					"m"     : begin n_state = m; n_mode_state = 1; end
					"b"     : begin n_state = b; n_btn_state  = 1; end
					"a"     : begin n_state = a; n_auto_state = 1; end
					"s"     : begin n_state = s; n_set_state  = 1; end
					"o"     : begin n_state = o; n_off_state  = 1; end
					default : bad = 1;
				endcase
			end

			// get / set : g,s → e → t → " "
			g:  begin
				if(i_ascii == "e") n_state = e;
				else               bad = 1;
			end

			s:  begin
				if(i_ascii == "e") n_state = e;
				else               bad = 1;
			end

			e:  begin
				if(i_ascii == "t") n_state = t;
				else               bad = 1;
			end

			// t 는 get / set / btn / auto 가 같이 씀
			t:  begin
				if(get_state || set_state)begin
					if(i_ascii == " ") n_state = SPACE;
					else               bad = 1;
				end
				else if(btn_state)begin
					if(i_ascii == "n") n_state = n;
					else               bad = 1;
				end
				else if(auto_state)begin
					if(i_ascii == "o") n_state = o;
					else               bad = 1;
				end
				else bad = 1;
			end

			// mod : m → o → d → " "
			m:  begin
				if(i_ascii == "o") n_state = o;
				else               bad = 1;
			end

			// o 는 mod / auto / off 가 같이 씀
			o:  begin
				if(mode_state)begin
					if(i_ascii == "d") n_state = d;
					else               bad = 1;
				end
				else if(auto_state)begin
					if(i_ascii == " ") n_state = SPACE;
					else               bad = 1;
				end
				else if(off_state)begin
					if(i_ascii == "f") n_state = f;
					else               bad = 1;
				end
				else bad = 1;
			end

			d:  begin
				if(i_ascii == " ") n_state = SPACE;
				else               bad = 1;
			end

			// btn : b → t → n → " "
			b:  begin
				if(i_ascii == "t") n_state = t;
				else               bad = 1;
			end

			n:  begin
				if(i_ascii == " ") n_state = SPACE;
				else               bad = 1;
			end

			// auto : a → u → t → o → " "
			a:  begin
				if(i_ascii == "u") n_state = u;
				else               bad = 1;
			end

			u:  begin
				if(i_ascii == "t") n_state = t;
				else               bad = 1;
			end

			// off : o → f → ff → " "
			f:  begin
				if(i_ascii == "f") n_state = ff;
				else               bad = 1;
			end

			ff: begin
				if(i_ascii == " ") n_state = SPACE;
				else               bad = 1;
			end

			// 공백 다음에는 CR / LF 만 허용
			SPACE : begin
				if(i_ascii == CR || i_ascii == LF) done = 1;
				else                               bad  = 1;
			end

			default : n_state = IDLE;

		endcase

	end

	if(done)begin
		n_state     = IDLE;
		n_handshake = 1;
	end

	if(bad)begin
		n_error      = 1;
		n_get_state  = 0;
		n_btn_state  = 0;
		n_mode_state = 0;
		n_auto_state = 0;
		n_set_state  = 0;
		n_off_state  = 0;
		if(i_ascii == START_CHAR) n_state = SLASH;   // (fix) enum 에 삼항연산 결과 대입은 툴에 따라 cast 에러
		else                      n_state = IDLE;
	end

end


endmodule
