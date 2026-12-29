`timescale 1ns / 1ps

//==========================================================================
// tb_FND_FLOW : GPI -> UART -> FND 데이터 흐름과 APB 프로토콜을 한 화면에 보는 TB
//
//   DUT    : RV32I_TOP 전체 (RTL 수정 없음, 시간 단축 없음)
//            clk 100 MHz, tick_4khz 250 us, UART 9600 baud
//   CPU    : 아래 prog[] 를 실행. 레지스터 접근 순서는 C 코드 app_uart_fnd 와 같음
//            (stack 접근과 함수 호출만 뺌 -> 필요한 전송만 연속으로 보임)
//   TB 입력 : gpi(스위치), rx(PC 가 보내는 글자) 두 개뿐
//
//   파형 3장
//     tb_FND_FLOW_1_flow.wcfg      GPI -> UART -> FND 전송 7 회 전체
//     tb_FND_FLOW_2_protocol.wcfg  UART RXD read, FND DDR_UART write, FND IDR read 확대
//     tb_FND_FLOW_3_scan.wcfg      H E L P 수신과 4 자리 scan
//==========================================================================
module tb_FND_FLOW;

localparam int BIT_CLK = 16 * 651;               // 9600 baud 1 bit (RTL BRR 초기값 651)

logic       clk = 1'b0;
logic       rst = 1'b1;                          // active-high (RV32I_TOP.rst)
logic [7:0] gpi = 8'hF4;                         // SW0 = 0 : WATCH, SW0 = 1 : UART
wire  [7:0] gpo;
wire  [7:0] gpio;
assign gpio[7:4] = 4'h0;
logic [7:0] fnd_font;
logic [3:0] fnd_com;
logic       rx  = 1'b1;                          // PC -> 보드
logic       tx;

RV32I_TOP DUT (.*);

always #5 clk = ~clk;


//==========================================================================
// CPU 프로그램 : x5 = GPI, x6 = UART, x7 = FND base address
//==========================================================================
localparam int N_PROG = 24;
localparam logic [31:0] prog [0:N_PROG-1] = '{
	32'h2000_12B7,   // 00        lui  x5, 0x20001     GPI
	32'h2000_4337,   // 04        lui  x6, 0x20004     UART
	32'h2000_33B7,   // 08        lui  x7, 0x20003     FND
	32'h0000_0213,   // 0C        addi x4, x0, 0       파형에 X 가 보이지 않도록 초기화
	32'h0000_0413,   // 10        addi x8, x0, 0
	32'h0000_0613,   // 14        addi x12, x0, 0
	32'h0000_0693,   // 18        addi x13, x0, 0
	32'h0000_0713,   // 1C        addi x14, x0, 0
	32'h0FF0_0793,   // 20        addi x15, x0, 0xFF
	32'h00F2_A023,   // 24        sw   x15, 0(x5)      GPI.DDR      = FF
	32'h0F40_0493,   // 28        addi x9, x0, 0xF4
	32'h0093_A423,   // 2C        sw   x9, 8(x7)       FND.CTR      = F4 (WATCH)
	32'h0042_A503,   // 30  wait: lw   x10, 4(x5)      GPI.IDR      -> x10
	32'h0015_7593,   // 34        andi x11, x10, 1     SW0 ?
	32'hFE05_8CE3,   // 38        beq  x11, x0, wait
	32'h00A3_A423,   // 3C        sw   x10, 8(x7)      FND.CTR      = x10 (UART)
	32'h0003_2603,   // 40  next: lw   x12, 0(x6)      UART.STS     -> x12
	32'h00C3_A223,   // 44        sw   x12, 4(x7)      FND.STATUS   = x12
	32'h0046_7593,   // 48        andi x11, x12, 4     RX_EMPTY ?
	32'hFE05_9AE3,   // 4C        bne  x11, x0, next
	32'h0083_2683,   // 50        lw   x13, 8(x6)      UART.RXD     -> x13
	32'h00D3_A023,   // 54        sw   x13, 0(x7)      FND.DDR_UART = x13
	32'h00C3_A703,   // 58        lw   x14, 12(x7)     FND.IDR      -> x14
	32'hFE5F_F06F    // 5C        jal  x0, next
};

initial begin
	#1;                                          // INSTRUCTION_MEM 의 $readmemh 다음에 덮어씀
	for (int i = 0; i < 1024; i++)
		DUT.U_INSTRUCTION_MEM.inst_rom[i] = (i < N_PROG) ? prog[i] : 32'h0000_0013;
end


//==========================================================================
// 파형 관찰용 신호 (DUT 입력에는 영향 없음)
//==========================================================================
typedef enum logic [1:0] {IDLE, SETUP, ACCESS} apb_state_t;

apb_state_t   apb_state;                         // APB master 상태
logic         PSEL_GPI, PSEL_UART, PSEL_FND;
logic         PENABLE, PWRITE, PREADY;
logic [31:0]  PADDR, PWDATA, PRDATA;
logic [15:0]  PADDR_16;                          // PADDR[15:0]  : 전체 흐름 파형에서 값이 읽히도록 폭만 줄임
logic [7:0]   PWDATA_8;                          // PWDATA[7:0]
logic [95:0]  xfer = "";                         // 전송 이름 (ASCII), 다음 전송 전까지 유지
logic [31:0]  x10_gpi, x12_sts, x13_rxd, x14_idr;  // CPU 레지스터 : 읽은 값이 다음 write 로 이어지는지 확인
logic [7:0]   fnd_char;                          // 지금 켜진 자리의 글자 (ASCII)

assign apb_state = apb_state_t'(DUT.U_APB_REQUESTER.U_APB_CONTROLLER.c_state);
assign PSEL_GPI  = DUT.PSELx[2];
assign PSEL_UART = DUT.PSELx[5];
assign PSEL_FND  = DUT.PSELx[4];
assign PENABLE   = DUT.PENABLE;
assign PWRITE    = DUT.PWRITE;
assign PREADY    = DUT.cpu_ready;                // 선택된 slave 의 PREADY
assign PADDR     = DUT.PADDR;
assign PWDATA    = DUT.PWDATA;
assign PRDATA    = DUT.cpu_rdata;
assign PADDR_16  = PADDR[15:0];
assign PWDATA_8  = PWDATA[7:0];

assign x10_gpi   = DUT.U_RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[10];
assign x12_sts   = DUT.U_RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[12];
assign x13_rxd   = DUT.U_RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[13];
assign x14_idr   = DUT.U_RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[14];

always @(apb_state, PADDR)
	if (apb_state == SETUP)
		case (PADDR)
			32'h2000_1000 : xfer = "GPI.DDR";
			32'h2000_1004 : xfer = "GPI.IDR";
			32'h2000_3000 : xfer = "FND.DDR_UART";
			32'h2000_3004 : xfer = "FND.STATUS";
			32'h2000_3008 : xfer = "FND.CTR";
			32'h2000_300C : xfer = "FND.IDR";
			32'h2000_4000 : xfer = "UART.STS";
			32'h2000_4008 : xfer = "UART.RXD";
			default       : xfer = "?";
		endcase

always_comb begin
	case (fnd_font)
		8'hC0   : fnd_char = "0";
		8'h89   : fnd_char = "H";
		8'h86   : fnd_char = "E";
		8'hC7   : fnd_char = "L";
		8'h8C   : fnd_char = "P";
		8'hBF   : fnd_char = "-";
		8'h7F   : fnd_char = ".";
		8'hFF   : fnd_char = " ";
		default : fnd_char = "?";
	endcase
	if (fnd_com == 4'hF) fnd_char = " ";
end


//==========================================================================
// 자동 검사
//==========================================================================
int n_pass = 0, n_fail = 0;

task automatic check(input string name, input logic [31:0] got, input logic [31:0] exp);
	if (got === exp) begin n_pass++; $display("[PASS] %-34s %h", name, got); end
	else             begin n_fail++; $display("[FAIL] %-34s got %h, expected %h", name, got, exp); end
endtask

// APB 규칙 : 모든 전송에서 매 clk 검사
`define APB_RULE(NAME, EXPR) \
	NAME : assert property (@(posedge clk) disable iff (rst) EXPR) else begin n_fail++; $display("[FAIL] %s @ %0t", `"NAME`", $time); end

`APB_RULE(a_onehot, $onehot0(DUT.PSELx))                                     // slave 는 하나만 선택
`APB_RULE(a_setup,  $rose(|DUT.PSELx) |-> !PENABLE)                          // 첫 clk 은 SETUP
`APB_RULE(a_access, (|DUT.PSELx) && !PENABLE |=> PENABLE)                    // 다음 clk 은 ACCESS
`APB_RULE(a_hold,   PENABLE && !PREADY |=> PENABLE && $stable(DUT.PSELx) &&
                    $stable(PADDR) && $stable(PWRITE) && $stable(PWDATA))    // wait 동안 값 유지
`APB_RULE(a_end,    PENABLE && PREADY |=> !PENABLE)                          // PREADY 다음 clk 종료

// 전송 기록 : {write, addr, data, ACCESS clk 수}
typedef struct {logic wr; logic [31:0] addr; logic [31:0] data; int n_access; time t;} xfer_t;
xfer_t log_q [$];
int    acc_cnt = 0;
int    uart_en_cnt = 0;                          // FND buffer 에 글자가 추가된 횟수
bit    rec = 1'b0;

always @(posedge clk) begin
	if (PENABLE) begin
		if (PREADY) begin
			if (rec) log_q.push_back('{PWRITE, PADDR, PWRITE ? PWDATA : PRDATA, acc_cnt + 1, $time});
			acc_cnt <= 0;
		end
		else acc_cnt <= acc_cnt + 1;
	end
	if (DUT.U_APB_FND.U_FND_CONTROLER.UART_EN) uart_en_cnt <= uart_en_cnt + 1;
end

task automatic check_xfer(input int i, input string name, input logic wr,
                          input logic [31:0] addr, input logic [31:0] data, input int n_access);
	if (i >= log_q.size()) begin
		n_fail++; $display("[FAIL] %-34s 전송 없음", name);
	end
	else if (log_q[i].wr === wr && log_q[i].addr === addr &&
	         log_q[i].data === data && log_q[i].n_access == n_access) begin
		n_pass++;
		$display("[PASS] %-34s addr=%h data=%h ACCESS=%0d clk  %0.3f us", name, addr, data, n_access, log_q[i].t / 1000.0);
	end
	else begin
		n_fail++;
		$display("[FAIL] %-34s wr=%b addr=%h data=%h ACCESS=%0d clk", name,
		         log_q[i].wr, log_q[i].addr, log_q[i].data, log_q[i].n_access);
	end
endtask


//==========================================================================
// 시나리오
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

logic [31:0] seen = "    ";                      // fnd_com / fnd_font 로 읽은 4 자리

initial begin
	repeat (5) @(negedge clk);
	rst = 1'b0;

	// 자리 0 이 켜져 있는 2.00 ~ 2.25 ms 안에 첫 글자 수신이 끝나도록 1.11 ms 에 전송 시작
	#(1_110_000 - $time);
	fork
		begin                                    // PC : H E L P
			pc_send("H"); pc_send("E"); pc_send("L"); pc_send("P");
		end
		begin                                    // SW0 ON : H 수신이 끝난 뒤, CPU 가 SW0 = 0 을 한 번 더 읽은 직후
			@(negedge DUT.U_APB_UART.rx_empty);
			@(negedge PSEL_GPI);
			@(negedge clk);
			gpi = 8'hF5;
			rec = 1'b1;
			wait (log_q.size() == 7);
			rec = 1'b0;
			@(negedge clk);
			$display("---- H 1 글자 : GPI -> UART -> FND ----");
			check_xfer(0, "1 GPI.IDR      read",  0, 32'h2000_1004, 32'h0000_00F5, 1);
			check_xfer(1, "2 FND.CTR      write", 1, 32'h2000_3008, 32'h0000_00F5, 2);
			check_xfer(2, "3 UART.STS     read",  0, 32'h2000_4000, 32'h0000_0001, 1);
			check_xfer(3, "4 FND.STATUS   write", 1, 32'h2000_3004, 32'h0000_0001, 2);
			check_xfer(4, "5 UART.RXD     read",  0, 32'h2000_4008, 32'h0000_0048, 1);
			check_xfer(5, "6 FND.DDR_UART write", 1, 32'h2000_3000, 32'h0000_0048, 2);
			check_xfer(6, "7 FND.IDR      read",  0, 32'h2000_300C, "---H",         2);
			check("fnd_com  (digit 0)",       fnd_com,  4'b1110);
			check("fnd_font (H)",             fnd_font, 8'h89);
			check("UART buffer push count",         uart_en_cnt, 1);
		end
	join

	// 마지막 글자까지 들어온 뒤 1 화면(1 ms) scan
	@(negedge DUT.U_APB_FND.U_FND_CONTROLER.FND_SEL[1]);
	for (int i = 0; i < 4; i++) begin
		#125_000;                                // 자리 가운데에서 확인
		case (fnd_com)
			4'b1110 : seen[7:0]   = fnd_char;
			4'b1101 : seen[15:8]  = fnd_char;
			4'b1011 : seen[23:16] = fnd_char;
			4'b0111 : seen[31:24] = fnd_char;
			default : ;
		endcase
		#125_000;
	end
	$display("---- H E L P 4 글자 ----");
	check("FND 4 digits (from scan)",   seen, "HELP");
	check("UART buffer push count",         uart_en_cnt, 4);
	$display("---- 결과 : PASS %0d, FAIL %0d ----", n_pass, n_fail);
	#200_000;
	$finish;
end

endmodule
