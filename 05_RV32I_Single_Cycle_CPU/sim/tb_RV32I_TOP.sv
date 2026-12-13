`timescale 1ns / 1ps


module tb_RV32I_TOP();
	import rv32i_pkg::*;

logic clk = 0;
logic rst = 1;


RV32I_TOP DUT(
	.*
);


always #5 clk = ~clk;


initial begin
	$fsdbDumpfile("novas.fsdb");
	$fsdbDumpvars(0,tb_RV32I_TOP,"+all");
end


//==========================================================================
// Reference model
//==========================================================================
logic [31:0] ref_reg [0:31];    // DUT register_file 과 동일하게 초기값 X (프로그램이 직접 씀)
logic [7:0]  ref_mem [0:255];   // DUT data_mem 과 같은 크기, 초기값 X (DUT 와 동일)

// load 기대값 : DUT 와 일부러 다르게 (캐스팅 대신 직접 비트 복사) 작성
function automatic logic [31:0] ref_load(input logic [2:0] f3, input logic [31:0] addr);
	logic [7:0] b0, b1, b2, b3;
	b0 = ref_mem[addr];
	b1 = ref_mem[addr+1];
	b2 = ref_mem[addr+2];
	b3 = ref_mem[addr+3];
	case (f3)
		3'b000  : return {{24{b0[7]}}, b0};           // LB
		3'b001  : return {{16{b1[7]}}, b1, b0};       // LH
		3'b010  : return {b3, b2, b1, b0};            // LW
		3'b100  : return {24'b0, b0};                 // LBU
		3'b101  : return {16'b0, b1, b0};             // LHU
		default : return 'x;
	endcase
endfunction

function automatic logic [31:0] ref_alu(
	input logic [2:0]  f3,
	input logic [6:0]  f7,
	input logic [31:0] a,
	input logic [31:0] b
);
	case (f3)
		3'b000 : return f7[5] ? (a - b) : (a + b);                 // ADD / SUB
		3'b001 : return a << b[4:0];                               // SLL
		3'b010 : return ($signed(a) < $signed(b)) ? 32'd1 : 32'd0; // SLT
		3'b011 : return (a < b) ? 32'd1 : 32'd0;                   // SLTU
		3'b100 : return a ^ b;                                     // XOR
		3'b101 : return f7[5] ? 32'($signed(a) >>> b[4:0])         // SRA
		                      : (a >> b[4:0]);                      // SRL
		3'b110 : return a | b;                                     // OR
		3'b111 : return a & b;                                     // AND
	endcase
endfunction


// 패키지 enum 과 무관하게 opcode 별로 직접 해석 (라벨 출력 전용)
function automatic string disasm(inst_t ir);
	logic        [31:0] raw;
	logic        [2:0]  f3;
	logic               b30;
	logic        [4:0]  rd, rs1, rs2;
	logic signed [11:0] imm_i, imm_s;
	logic signed [12:0] imm_b;
	logic signed [20:0] imm_j;
	string              n;

	raw   = ir;
	f3    = raw[14:12];
	b30   = raw[30];
	rd    = raw[11:7];
	rs1   = raw[19:15];
	rs2   = raw[24:20];
	imm_i = raw[31:20];
	imm_s = {raw[31:25], raw[11:7]};
	imm_b = {raw[31], raw[7], raw[30:25], raw[11:8], 1'b0};
	imm_j = {raw[31], raw[19:12], raw[20], raw[30:21], 1'b0};

	case (raw[6:0])
		R_type : begin
			case (f3)
				3'd0 : n = b30 ? "SUB" : "ADD";
				3'd1 : n = "SLL";
				3'd2 : n = "SLT";
				3'd3 : n = "SLTU";
				3'd4 : n = "XOR";
				3'd5 : n = b30 ? "SRA" : "SRL";
				3'd6 : n = "OR";
				3'd7 : n = "AND";
			endcase
			return $sformatf("%-6s x%0d, x%0d, x%0d", n, rd, rs1, rs2);
		end
		I_type : begin
			case (f3)
				3'd0 : n = "ADDI";
				3'd1 : n = "SLLI";
				3'd2 : n = "SLTI";
				3'd3 : n = "SLTIU";
				3'd4 : n = "XORI";
				3'd5 : n = b30 ? "SRAI" : "SRLI";
				3'd6 : n = "ORI";
				3'd7 : n = "ANDI";
			endcase
			if (f3 == 3'd1 || f3 == 3'd5)
				return $sformatf("%-6s x%0d, x%0d, %0d", n, rd, rs1, raw[24:20]);
			return $sformatf("%-6s x%0d, x%0d, %0d", n, rd, rs1, imm_i);
		end
		S_type : begin
			case (f3)
				3'd0    : n = "SB";
				3'd1    : n = "SH";
				3'd2    : n = "SW";
				default : n = "S??";
			endcase
			return $sformatf("%-6s x%0d, %0d(x%0d)", n, rs2, imm_s, rs1);
		end
		IL_type : begin
			case (f3)
				3'd0    : n = "LB";
				3'd1    : n = "LH";
				3'd2    : n = "LW";
				3'd4    : n = "LBU";
				3'd5    : n = "LHU";
				default : n = "L??";
			endcase
			return $sformatf("%-6s x%0d, %0d(x%0d)", n, rd, imm_i, rs1);
		end
		B_type : begin
			case (f3)
				3'd0    : n = "BEQ";
				3'd1    : n = "BNE";
				3'd4    : n = "BLT";
				3'd5    : n = "BGE";
				3'd6    : n = "BLTU";
				3'd7    : n = "BGEU";
				default : n = "B??";
			endcase
			return $sformatf("%-6s x%0d, x%0d, %0d", n, rs1, rs2, imm_b);
		end
		UL_type : return $sformatf("%-6s x%0d, 0x%05h", "LUI",   rd, raw[31:12]);
		LA_type : return $sformatf("%-6s x%0d, 0x%05h", "AUIPC", rd, raw[31:12]);
		JAL_type  : return $sformatf("%-6s x%0d, %0d", "JAL", rd, imm_j);
		JALR_type : return $sformatf("%-6s x%0d, %0d(x%0d)", "JALR", rd, imm_i, rs1);
		default : return $sformatf("??? opcode=%b", raw[6:0]);
	endcase
endfunction


task automatic dump_regs();
	$display("---------------------------- REGISTER FILE ----------------------------");
	for (int i = 0; i < 32; i += 4) begin
		$display("x%-2d: %h   x%-2d: %h   x%-2d: %h   x%-2d: %h",
			i  , DUT.RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[i],
			i+1, DUT.RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[i+1],
			i+2, DUT.RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[i+2],
			i+3, DUT.RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[i+3]);
	end
	$display("------------------------------------------------------------------------");
endtask


//==========================================================================
// Main
//==========================================================================
int pass_cnt = 0;
int fail_cnt = 0;
int skip_cnt = 0;

// 한 줄 출력 + 판정
task automatic report(
	input logic [31:0] pc_now, input inst_t ir, input string asm_str,
	input logic [31:0] a, input logic [31:0] b, input string where,
	input logic [31:0] exp_val, input logic [31:0] got_val,
	input string tail = "", input logic tail_fail = 1'b0   // 점프 : 같은 줄에 rd 결과 덧붙임
);
	string head;
	head = $sformatf(" %h  %h  %-22s  %h  %h  %-7s %h  %h", pc_now, ir, asm_str, a, b, where, exp_val, got_val);
	if ($isunknown(exp_val)) begin
		$display("%s  WARN (기대값 X : 초기화 안 된 메모리 읽음)%s", head, tail);
		skip_cnt++;
	end
	else if (got_val === exp_val && !tail_fail) begin
		$display("%s  PASS%s", head, tail);
		pass_cnt++;
	end
	else begin
		$display("%s  <<< FAIL%s", head, tail);
		fail_cnt++;
	end
endtask


initial begin
	inst_t       ir;
	logic [31:0] raw, pc_now, a, b, exp_val, got_val;
	logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j, addr;
	logic [31:0] exp_pc;
	logic        is_jump;
	logic [2:0]  f3;
	logic [4:0]  rd, rs1, rs2;
	logic        is_store;
	logic        is_branch, b_tk;
	int          st_size;
	string       asm_str;
	string       j_tail;
	logic        j_rd_fail;

	// negedge 에서 reset 해제 (다음 posedge 에서 inst_rom[0] 이 정확히 한 번 실행됨)
	// 레지스터 / data_mem 은 TB 에서 건드리지 않음 (초기값 X, 프로그램이 직접 초기화)
	repeat (2) @(negedge clk);
	for (int i = 0; i < 32; i++) ref_reg[i] = 'x;
	ref_reg[0] = '0;                // x0 은 hardwired 0
	for (int i = 0; i < 256; i++) ref_mem[i] = 'x;
	rst = 0;

	$display("=====================================================================================================");
	$display(" PC        INSTR     ASM                     rs1       rs2/imm   dest    expect    got");
	$display("=====================================================================================================");

	for (int cyc = 0; cyc < 256; cyc++) begin
		// --- negedge : 이번 사이클 명령어 캡처 & 기대값 계산 ---
		pc_now = DUT.pc;
		ir     = DUT.instr;
		raw    = ir;

		if ($isunknown(raw)) begin
			$display("[%0t] PC=%h : ROM 비어있음 (X) -> 테스트 종료", $time, pc_now);
			break;
		end

		asm_str  = disasm(ir);
		f3       = raw[14:12];
		rd       = raw[11:7];
		rs1      = raw[19:15];
		rs2      = raw[24:20];
		imm_i    = {{20{raw[31]}}, raw[31:20]};
		imm_s    = {{20{raw[31]}}, raw[31:25], raw[11:7]};
		imm_b    = {{19{raw[31]}}, raw[31], raw[7], raw[30:25], raw[11:8], 1'b0};
		imm_u    = {raw[31:12], 12'b0};
		imm_j    = {{11{raw[31]}}, raw[31], raw[19:12], raw[20], raw[30:21], 1'b0};
		a        = ref_reg[rs1];
		b        = ref_reg[rs2];
		is_store  = 1'b0;
		is_branch = 1'b0;
		is_jump   = 1'b0;

		case (raw[6:0])
			R_type  : exp_val = ref_alu(f3, raw[31:25], a, b);
			I_type  : begin
				b       = imm_i;
				exp_val = ref_alu(f3, (f3 == 3'b101) ? raw[31:25] : 7'b0, a, b);
			end
			IL_type : begin
				b       = imm_i;
				addr    = a + imm_i;
				exp_val = ref_load(f3, addr);
			end
			S_type  : begin
				is_store = 1'b1;
				addr     = a + imm_s;
				st_size  = (f3 == 3'b000) ? 1 : (f3 == 3'b001) ? 2 : 4;
				exp_val  = (st_size == 1) ? {24'b0, b[7:0]}  :
				           (st_size == 2) ? {16'b0, b[15:0]} : b;
			end
			B_type  : begin
				// 기대값 = 다음 PC  (taken : PC + imm_b / not taken : PC + 4)
				is_branch = 1'b1;
				case (f3)
					3'b000  : b_tk = (a == b);                     // BEQ
					3'b001  : b_tk = (a != b);                     // BNE
					3'b100  : b_tk = ($signed(a) <  $signed(b));   // BLT
					3'b101  : b_tk = ($signed(a) >= $signed(b));   // BGE
					3'b110  : b_tk = (a <  b);                     // BLTU
					3'b111  : b_tk = (a >= b);                     // BGEU
					default : b_tk = 1'bx;
				endcase
				b       = imm_b;
				exp_val = b_tk ? (pc_now + imm_b) : (pc_now + 32'd4);
			end
			UL_type : begin                     // LUI   : rd = imm << 12  (rs1 없음 -> a 칸은 0)
				a       = '0;
				b       = imm_u;
				exp_val = imm_u;
			end
			LA_type : begin                     // AUIPC : rd = PC + (imm << 12)  (a 칸 = PC)
				a       = pc_now;
				b       = imm_u;
				exp_val = pc_now + imm_u;
			end
			JAL_type : begin                    // JAL  : rd = PC+4 / 다음 PC = PC + imm_j
				is_jump = 1'b1;
				a       = pc_now;
				b       = imm_j;
				exp_pc  = pc_now + imm_j;
				exp_val = pc_now + 32'd4;
			end
			JALR_type : begin                   // JALR : rd = PC+4 / 다음 PC = (rs1 + imm_i) & ~1
				is_jump = 1'b1;
				b       = imm_i;
				exp_pc  = (a + imm_i) & ~32'd1;
				exp_val = pc_now + 32'd4;
			end
			default : begin
				$display(" %h  %h  %-22s  (미지원 opcode, skip)", pc_now, ir, asm_str);
				skip_cnt++;
				@(negedge clk);
				continue;
			end
		endcase

		// --- posedge 지나서 다음 negedge : 결과 확인 ---
		@(negedge clk);

		// 분기/점프 아닌 명령은 PC 가 +4 되어야 함 (정상이면 출력 없음)
		if (!is_branch && !is_jump && DUT.pc !== pc_now + 32'd4) begin
			$display(" %h  %h  %-22s  PC 증가 오류 : expect %h  got %h  <<< FAIL",
			         pc_now, ir, asm_str, pc_now + 32'd4, DUT.pc);
			fail_cnt++;
		end

		if (is_branch) begin
			got_val = DUT.pc;
			report(pc_now, ir, asm_str, a, b, b_tk ? "PC(T)" : "PC(N)", exp_val, got_val);
		end
		else if (is_store) begin
			got_val = '0;
			for (int k = 0; k < st_size; k++) begin
				ref_mem[addr+k]     = b[8*k +: 8];
				got_val[8*k +: 8]   = DUT.U_DATA_MEMORY.data_mem[addr+k];
			end
			report(pc_now, ir, asm_str, a, b, $sformatf("M[%0d]", addr), exp_val, got_val);
		end
		else if (is_jump) begin
			// 점프 : 다음 PC (목적지) 판정 + rd(=PC+4) 결과를 한 줄로 출력
			j_tail    = "";
			j_rd_fail = 1'b0;
			if (rd != 0) begin
				got_val     = DUT.RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[rd];
				ref_reg[rd] = exp_val;
				j_rd_fail   = (got_val !== exp_val);
				j_tail      = $sformatf("  (x%0d: exp %h got %h)", rd, exp_val, got_val);
			end
			report(pc_now, ir, asm_str, a, b, "PC(J)", exp_pc, DUT.pc, j_tail, j_rd_fail);
		end
		else begin
			// rd write 확인
			if (rd == 0) begin
				$display(" %h  %h  %-22s  %h  %h  (rd=x0, write 무시)", pc_now, ir, asm_str, a, b);
				skip_cnt++;
			end
			else begin
				got_val     = DUT.RV32I_CPU.U_DATA_PATH.REGISTER_FILE.register[rd];
				ref_reg[rd] = exp_val;
				report(pc_now, ir, asm_str, a, b, $sformatf("x%0d", rd), exp_val, got_val);
			end
		end
	end

	$display("========================================================================");
	$display(" RESULT : PASS = %0d   FAIL = %0d   SKIP = %0d", pass_cnt, fail_cnt, skip_cnt);
	if (fail_cnt == 0) $display(" ***** ALL TESTS PASSED *****");
	else               $display(" ***** SOME TESTS FAILED *****");
	$display("========================================================================");

	dump_regs();

	$finish;
end


endmodule
