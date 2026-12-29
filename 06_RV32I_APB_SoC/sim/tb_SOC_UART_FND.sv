`timescale 1ns / 1ps

//==========================================================================
// tb_SOC_UART_FND : 현재 C 코드(rv32i_soc.c) 실행 + SW(gpi) / UART 입력 파형 TB
//                   tb_SOC_UART_FND_behav.wcfg 의 신호 경로에 맞춘 계층
//
//   SIM_FAST = 1 : C 코드의 delay 값만 ROM 메모리에서 교체 (파일은 그대로), 단계 유지 10 ms
//                  delay(1000) -> delay(1), delay(500) -> delay(4)
//   SIM_FAST = 0 : 실제 시간 그대로 (약 4.5 초 분량)
//   두 경우 모두 clk 100 MHz, tick_4khz 250 us, tick_100hz 10 ms, UART 9600 baud 는 그대로
//   ROM : ../rtl/rv32i_instr.rom (다른 파일은 +ROM=<경로>)
//
//   TB 가 넣는 입력       C 코드 동작                            mon_step
//   (전원 인가)           delay(1000)                            BOOT
//   gpi = F4              CTR = F4, 초.msec, "12:00:00" 전송     SEC
//   gpi = F6              CTR = F6, 시.분                        HOUR
//   gpi = F5              CTR = FC, PUSH 표시, delay(500)        PUSH
//                         CTR = F5, 받은 글자 없음 -> E-PT       EMPT
//   rx  = 1, 2, 3, 4      글자마다 FND 갱신, 4 글자 응답 전송    RX_1 ~ RX_4
//   gpi = F4              CTR = F4, 워치 복귀                    BACK
//==========================================================================
module tb_SOC_UART_FND;

localparam int BIT_CLK  = 16 * 651;              // 9600 baud 1 bit (RTL BRR 초기값 651)
localparam int HANG_CLK = 1000;                  // 이만큼 PREADY 가 없으면 mon_hang = 1
localparam bit SIM_FAST = 1'b1;                  // 1 : delay 단축, 0 : 실제 시간
localparam int HOLD_MS  = SIM_FAST ? 10 : 100;   // 단계마다 화면을 유지하는 시간 (ms)

logic       clk = 1'b0;
logic       rst = 1'b1;                          // active-high (RV32I_TOP.rst)
logic [7:0] gpi = 8'hF4;                         // 스위치
wire  [7:0] gpo;
wire  [7:0] gpio;                                // [7:4] SW 입력, [3:0] LED 출력
assign gpio[7:4] = 4'h0;
logic [7:0] fnd_font;
logic [3:0] fnd_com;
logic       rx  = 1'b1;                          // PC -> 보드
logic       tx;                                  // 보드 -> PC

RV32I_TOP DUT (.*);

always #5 clk = ~clk;


//==========================================================================
// ROM : C 코드 기계어를 그대로 읽음
//==========================================================================
initial begin
	automatic string rom;
	automatic int    cut = 0;
	automatic int    n   = 0;
	if (!$value$plusargs("ROM=%s", rom)) begin   // 이 파일 위치 기준 ../rtl/rv32i_instr.rom
		rom = `__FILE__;
		for (int i = 0; i < rom.len(); i++)
			if (rom[i] == "/" || rom[i] == 8'h5C) cut = i + 1;
		rom = (cut == 0) ? "../rtl/rv32i_instr.rom"
		                 : {rom.substr(0, cut-1), "../rtl/rv32i_instr.rom"};
	end
	#1;                                          // INSTRUCTION_MEM 의 $readmemh 다음에 읽음
	$readmemh(rom, DUT.U_INSTRUCTION_MEM.inst_rom);
	#1;
	if ($isunknown(DUT.U_INSTRUCTION_MEM.inst_rom[0]) || DUT.U_INSTRUCTION_MEM.inst_rom[0] == 0)
		$fatal(1, "ROM 을 못 읽음 : %s", rom);
	$display("ROM : %s", rom);

	if (SIM_FAST) begin
		for (int i = 0; i < 1024; i++) begin
			case (DUT.U_INSTRUCTION_MEM.inst_rom[i])
				32'h3E80_0513 : begin DUT.U_INSTRUCTION_MEM.inst_rom[i] = 32'h0010_0513; n++; end  // li a0, 1000 -> 1
				32'h1F40_0513 : begin DUT.U_INSTRUCTION_MEM.inst_rom[i] = 32'h0040_0513; n++; end  // li a0, 500  -> 4
				default : ;
			endcase
		end
		$display("SIM_FAST : delay %0d 곳 단축", n);
		if (n != 2) $display("WARN : delay(1000), delay(500) 을 못 찾음 -> 오래 걸릴 수 있음");
	end
end


//==========================================================================
// 파형 확인용 신호 (wcfg 의 TB_MON 그룹)
//==========================================================================
logic [31:0] mon_step   = "BOOT";                // 현재 단계 (ASCII)
logic [31:0] mon_pc;
logic [31:0] mon_instr;
logic [31:0] mon_paddr;
logic [5:0]  mon_pselx;                          // [5]UART [4]FND [3]GPIO [2]GPI [1]GPO [0]RAM
logic        mon_penable;
logic        mon_pready;
logic        mon_hang   = 1'b0;                  // 1 : APB 응답 없음
logic [7:0]  mon_ctr;
logic [31:0] mon_ddr_sw;
logic [31:0] mon_uart_buf;                       // FND_UART 글자 버퍼 (ASCII)
logic        mon_empt;                           // 1 : empt 표시 중
logic [31:0] mon_screen = 32'hFFFF_FFFF;         // 4 자리 화면 폰트, 1 화면 스캔이 끝날 때 갱신
logic [31:0] mon_text   = "    ";                // mon_screen 을 글자로 변환 (ASCII)
logic [7:0]  mon_tx_byte  = 8'h00;               // PC 가 받은 글자 (ASCII)
logic        mon_tx_valid = 1'b0;

assign mon_pc       = DUT.pc;
assign mon_instr    = DUT.instr;
assign mon_paddr    = DUT.PADDR;
assign mon_pselx    = DUT.PSELx;
assign mon_penable  = DUT.PENABLE;
assign mon_pready   = DUT.cpu_ready;
assign mon_ctr      = DUT.U_APB_FND.U_FND_COMPLETER.CTR;
assign mon_ddr_sw   = DUT.U_APB_FND.DDR_SW;
assign mon_uart_buf = DUT.U_APB_FND.U_FND_CONTROLER.U_FND_UART.Q_UART_DATA;
assign mon_empt     = DUT.U_APB_FND.U_FND_CONTROLER.U_FND_UART.empty_flag;

// 1 화면 = 자리 0 ~ 3 스캔 1 회 = 1 ms. 자리 0 ~ 2 폰트를 모아 두었다가 자리 3 에서 한 번에 갱신
//   - 스캔 도중 표시 내용(CTR, UART 버퍼, empt)이 바뀐 화면은 두 내용이 섞이므로 갱신하지 않음
//   - 워치의 빈 칸 FF, 점 7F 화면에서는 직전 값 유지
logic [23:0] digit_font = 24'hFF_FFFF;
logic [40:0] now_src, frame_src = '0;            // 자리 0 을 켤 때의 표시 내용
logic [7:0]  mon_frame  = 8'd0;                  // 화면 번호 (= 경과 ms)
logic [7:0]  mon_char;                           // 지금 켜진 자리의 글자 (ASCII)

assign now_src = {mon_ctr, mon_uart_buf, mon_empt};

always @(negedge clk) begin
	if (DUT.U_APB_FND.U_FND_CONTROLER.FND_SEL == 2'd0) frame_src <= now_src;
	if (fnd_font != 8'hFF && fnd_font != 8'h7F) begin
		case (fnd_com)
			4'b1110 : digit_font[7:0]   <= fnd_font;
			4'b1101 : digit_font[15:8]  <= fnd_font;
			4'b1011 : digit_font[23:16] <= fnd_font;
			4'b0111 : if (frame_src == now_src) mon_screen <= {fnd_font, digit_font};
			default : ;
		endcase
	end
end

always @(negedge DUT.U_APB_FND.U_FND_CONTROLER.FND_SEL[1])
	if (!rst) mon_frame <= mon_frame + 1;

always @(fnd_com, fnd_font, mon_ctr)
	mon_char = (fnd_com == 4'hF) ? " " : font2char(fnd_font);

// 폰트 -> 글자. 8'h92 는 5 와 S 가 같은 모양이라 SW 폰트 모드(CTR[3])에서만 S
function automatic logic [7:0] font2char(input logic [7:0] font);
	case (font)
		8'hC0   : return "0";
		8'hF9   : return "1";
		8'hA4   : return "2";
		8'hB0   : return "3";
		8'h99   : return "4";
		8'h92   : return mon_ctr[3] ? "S" : "5";
		8'h82   : return "6";
		8'hF8   : return "7";
		8'h80   : return "8";
		8'h90   : return "9";
		8'h8C   : return "P";
		8'hC1   : return "U";
		8'h89   : return "H";
		8'h86   : return "E";
		8'h87   : return "T";
		8'hBF   : return "-";
		8'h7F   : return ".";
		8'hFF   : return " ";
		default : return "?";
	endcase
endfunction

always @(mon_screen)
	mon_text = {font2char(mon_screen[31:24]), font2char(mon_screen[23:16]),
	            font2char(mon_screen[15:8]),  font2char(mon_screen[7:0])};

// APB 정지 감시
int hang_cnt = 0;

always @(negedge clk) begin
	if (!rst && DUT.PENABLE && !DUT.cpu_ready) hang_cnt <= hang_cnt + 1;
	else                                       hang_cnt <= 0;
	if (hang_cnt == HANG_CLK) mon_hang <= 1'b1;
end


//==========================================================================
// UART (PC 역할)
//==========================================================================
task automatic pc_send(input logic [7:0] c);
	rx = 1'b0;                                   // start
	repeat (BIT_CLK) @(negedge clk);
	for (int i = 0; i < 8; i++) begin
		rx = c[i];
		repeat (BIT_CLK) @(negedge clk);
	end
	rx = 1'b1;                                   // stop
	repeat (BIT_CLK) @(negedge clk);
endtask

// 보드가 보낸 글자 받기
initial begin
	logic [7:0] b;
	wait (!rst);
	forever begin
		@(negedge tx);
		repeat (BIT_CLK/2) @(negedge clk);
		for (int i = 0; i < 8; i++) begin
			repeat (BIT_CLK) @(negedge clk);
			b[i] = tx;
		end
		repeat (BIT_CLK) @(negedge clk);         // stop bit
		mon_tx_byte  = b;
		mon_tx_valid = 1'b1;
		$write("%c", b);
		@(negedge clk) mon_tx_valid = 1'b0;
	end
end


//==========================================================================
// 시나리오 : TB 는 gpi 와 rx 만 움직이고 나머지는 C 코드가 처리
//==========================================================================
task automatic hold_ms(input int n);
	repeat (n * 100_000) @(negedge clk);
endtask

task automatic show();
	$display("[%8.3f ms] %s  SW=%h CTR=%h  FND=%h  UART_BUF=%s  IDR=%h",
	         $realtime / 1.0e6, mon_step, gpi, mon_ctr, mon_screen, mon_uart_buf,
	         DUT.U_APB_FND.RDATA);
endtask

// C 코드가 CTR 을 바꿀 때까지 대기 (바뀐 순간이 단계 시작)
task automatic wait_ctr(input logic [7:0] value);
	while (mon_ctr !== value) @(negedge clk);
endtask

initial begin
	repeat (5) @(negedge clk);
	rst = 1'b0;

	wait_ctr(8'hF4);  mon_step = "SEC ";         // 부팅 후 워치 초.msec
	hold_ms(HOLD_MS); show();

	gpi = 8'hF6;                                 // 워치 시.분
	wait_ctr(8'hF6);  mon_step = "HOUR";
	hold_ms(HOLD_MS); show();

	gpi = 8'hF5;                                 // UART 모드 진입 : PUSH -> E-PT
	wait_ctr(8'hFC);  mon_step = "PUSH";
	wait_ctr(8'hF5);  show();
	mon_step = "EMPT";
	hold_ms(HOLD_MS); show();

	for (int i = 1; i <= 4; i++) begin           // PC 에서 1, 2, 3, 4 입력
		mon_step = {"RX_", 8'("0" + i)};
		pc_send(8'("0" + i));
		hold_ms(HOLD_MS); show();
	end

	gpi = 8'hF4;                                 // 워치 복귀
	wait_ctr(8'hF4);  mon_step = "BACK";
	hold_ms(HOLD_MS); show();

	if (mon_hang) $display("WARN : APB 응답 없음 (mon_hang = 1)");
	$finish;
end

endmodule
