`timescale 1ns / 1ps


module INSTRUCTION_MEM
	import rv32i_pkg::*;
(
	

	input  logic [31:0] instr_addr,
	output logic [31:0] instr
	

);



inst_t inst_rom [0:200];


//==========================================================================
// 인코딩 헬퍼 : imm 은 그냥 정수로 넣으면 됨 (음수 OK, 12bit 로 잘림)
//==========================================================================
// I-type ALU : enc_i(ADDI, x16, x0, -1)   / shift 는 imm = shamt
// op 는 7bit alu_config_t (ADDI, SLLI ...) : func3 = op[2:0] 만 사용
function automatic inst_t enc_i(alu_config_t op, logic [4:0] r_d, logic [4:0] r_s1, int imm);
	inst_t       t;
	logic [11:0] imm12;
	imm12 = imm[11:0];
	if (op == SLLI || op == SRLI || op == SRAI)
		imm12[11:5] = (op == SRAI) ? 7'b010_0000 : 7'b000_0000;
	t.i = '{imm: imm12, rs1: r_s1, func3: op[2:0], rd: r_d, opcode: I_type};
	return t;
endfunction

// Store : enc_s(SW, x29, x26, 0)  ->  SW x29, 0(x26)
function automatic inst_t enc_s(s_il_type_func3_t op, logic [4:0] r_s2, logic [4:0] r_s1, int imm);
	inst_t       t;
	logic [11:0] imm12;
	imm12 = imm[11:0];
	t.s = '{imm_11_5: imm12[11:5], rs2: r_s2, rs1: r_s1, func3: op[2:0],
	        imm_4_0: imm12[4:0], opcode: S_type};
	return t;
endfunction

// Load : enc_l(LW, x16, x26, 0)  ->  LW x16, 0(x26)
function automatic inst_t enc_l(s_il_type_func3_t op, logic [4:0] r_d, logic [4:0] r_s1, int imm);
	inst_t       t;
	logic [11:0] imm12;
	imm12 = imm[11:0];
	t.i = '{imm: imm12, rs1: r_s1, func3: op[2:0], rd: r_d, opcode: IL_type};
	return t;
endfunction

// Branch : enc_b(BEQ, x6, x7, 8)  ->  BEQ x6, x7, +8   (offset = byte 단위, 짝수, 현재 PC 기준)
// op 는 7bit alu_config_t (BEQ, BNE ...) : func3 = op[2:0] 만 사용
function automatic inst_t enc_b(alu_config_t op, logic [4:0] r_s1, logic [4:0] r_s2, int off);
	inst_t       t;
	logic [12:0] imm13;
	imm13 = off[12:0];
	t.b = '{imm_12: imm13[12], imm_10_5: imm13[10:5], rs2: r_s2, rs1: r_s1, func3: op[2:0],
	        imm_4_1: imm13[4:1], imm_11: imm13[11], opcode: B_type};
	return t;
endfunction

// U-type : enc_u(UL_type, x10, 20'h80000) -> LUI   x10, 0x80000  (rd = imm20 << 12)
//          enc_u(LA_type, x14, 20'h00001) -> AUIPC x14, 0x00001  (rd = PC + (imm20 << 12))
function automatic inst_t enc_u(opcode_type_t op, logic [4:0] r_d, logic [19:0] imm20);
	inst_t t;
	t = {imm20, r_d, op};
	return t;
endfunction

// JAL  : enc_jal(x1, 8)        -> JAL  x1, +8      (rd = PC+4, PC = PC + off / off = byte 단위, 짝수)
function automatic inst_t enc_jal(logic [4:0] r_d, int off);
	inst_t       t;
	logic [20:0] imm21;
	imm21 = off[20:0];
	t = {imm21[20], imm21[10:1], imm21[11], imm21[19:12], r_d, JAL_type};
	return t;
endfunction

// JALR : enc_jalr(x6, x5, 12)  -> JALR x6, 12(x5)  (rd = PC+4, PC = (rs1 + imm) & ~1)
function automatic inst_t enc_jalr(logic [4:0] r_d, logic [4:0] r_s1, int imm);
	inst_t       t;
	logic [11:0] imm12;
	imm12 = imm[11:0];
	t = {imm12, r_s1, 3'b000, r_d, JALR_type};
	return t;
endfunction


`ifdef SIM_ROM
// 실행 옵션 +ROM=<경로> 로 읽을 파일 지정 (없으면 기본값)
string rom_file = "./sw/rv32i_inst.rom";
`endif

		// add rd rs1 rs2
	initial begin
	
		`ifdef SIM
		// S_type for문용 변수 (initial 블록 맨 앞에 선언해야 함)
		s_il_type_func3_t st_func3;   // SW / SH / SB
		logic   [11:0] st_addr;    // 저장 주소 = x0 + imm = imm
		int            st_size;    // 저장 크기 (byte)

		inst_rom[0].r = '{func7: 7'b000_0000,
					   rs2 : 5'd1,
					   rs1 : 5'd31,
					   func3 : 3'b000,
					   rd : 5'd28,
					   opcode : R_type
							};
		// add x28 x31 x1 

		inst_rom[1].r = '{func7: 7'b000_0000,
					   rs2    : 5'd1,
					   rs1    : 5'd31,
					   func3  : 3'b000,
					   rd     : 5'd28,
					   opcode : R_type
							};
		// add x28 x30 x1 



		
		inst_rom[2].r = '{func7: 7'b010_0000,
					   rs2 : 5'd1,
					   rs1 : 5'd0,
					   func3 : 3'b000,
					   rd : 5'd27,
					   opcode : R_type
							};
		// sub x27 x0 x1 



		inst_rom[3].r = '{func7: 7'b000_0000,
					   rs2 : 5'd2,
					   rs1 : 5'd2,
					   func3 : 3'b100,
					   rd : 5'd9,
					   opcode : R_type
							};

		inst_rom[4].r = '{func7: 7'b000_0000,
					   rs2 : 5'd5,
					   rs1 : 5'd5,
					   func3 : 3'd6,
					   rd : 5'd9,
					   opcode : R_type
							};
	
		// OR x9 x10 x5


		inst_rom[5].r = '{func7: 7'b000_0000,
					   rs2 : 5'd5,
					   rs1 : 5'd10,
					   func3 : 3'd7,
					   rd : 5'd9,
					   opcode : R_type
							};

		// and x9 x10 x5 


		inst_rom[5].r = '{func7: 7'b000_0000,
					   rs2 : 5'd5,
					   rs1 : 5'd11,
					   func3 : 3'd1,
					   rd : 5'd11,
					   opcode : R_type
							};

		// 


		inst_rom[6].r = '{func7: 7'b000_0000,
					   rs2 : 5'd2,
					   rs1 : 5'd4,
					   func3 : 3'd5,
					   rd : 5'd4,
					   opcode : R_type
							};
		// R_SHIFT x4 x4 x2   -> 4 나누기 2^2 


		inst_rom[7].r = '{func7: 7'b010_0000,
					   rs2 : 5'd2,
					   rs1 : 5'd8,
					   func3 : 3'd5,
					   rd : 5'd8,
					   opcode : R_type
							};
		
		//AR_SHIFT x8 x8 x2 


		inst_rom[8].r = '{func7: 7'b000_0000,
					   rs2 : 5'd14,
					   rs1 : 5'd15,
					   func3 : 3'd2,
					   rd : 5'd18,
					   opcode : R_type
							};
		// SLT x18 x15 x14    // rs1 < rs2 비교 참이면 1


		inst_rom[9].r = '{func7: 7'b000_0000,
					   rs2 : 5'd14,
					   rs1 : 5'd15,
					   func3 : 3'd3,
					   rd : 5'd18,
					   opcode : R_type
							};

		// SLT_U

		inst_rom[10].s = '{
					imm_11_5 : 7'd0,
		 			rs2      : x15,
		 			rs1      : x0,
		 			func3    : SW, 
					imm_4_0  : 5'd28,
					opcode   : S_type
					};
		// S_type : 해석) 데이터 메모리의 주소 offset(rs1 = 0) + 28 에 x15 데이터 word 사이즈로 저장한다


		inst_rom[11].s = '{
					imm_11_5 : 7'd0,
		 			rs2      : x25,
		 			rs1      : x0,
		 			func3    : SH, 
					imm_4_0  : 5'd28,
					opcode   : S_type
					};
					
		inst_rom[12].s = '{
					imm_11_5 : 7'd0,
		 			rs2      : x10,
		 			rs1      : x0,
		 			func3    : SB,
					imm_4_0  : 5'd15,
					opcode   : S_type
					};

		// SW x3 -> SH x3 -> SB x3 순서로 inst_rom[13] ~ inst_rom[21] 채움
		// 주소를 저장 크기만큼 증가 -> natural aligned + 겹침 없음
		//   SW : 32, 36, 40   (4의 배수)
		//   SH : 44, 46, 48   (2의 배수)
		//   SB : 50, 51, 52
		// base 32 : 위 inst_rom[10~12] 이 쓰는 주소(15, 28~31)와 안 겹치게
		st_addr = 12'd32;

		for (int t = 0; t < 3; t++) begin          // t = 0:SW, 1:SH, 2:SB
			for (int k = 0; k < 3; k++) begin      // 종류별 3개씩

				case (t)
					0       : begin st_func3 = SW; st_size = 4; end
					1       : begin st_func3 = SH; st_size = 2; end
					default : begin st_func3 = SB; st_size = 1; end
				endcase

				inst_rom[13 + t*3 + k].s = '{
					imm_11_5 : st_addr[11:5],
					rs2      : 5'(t*3 + k + 1),    // x1 ~ x9 값을 저장
					rs1      : x0,
					func3    : st_func3,
					imm_4_0  : st_addr[4:0],
					opcode   : S_type
					};

				st_addr = st_addr + st_size;
			end
		end


		//==================================================================
		// I-type 경계값  (x29=INT_MIN, x30=INT_MAX, x31=-1 : R-type 에서 안 바뀜)
		//==================================================================
		inst_rom[22] = enc_i(ADDI,   x16, x0,   -1);    // imm=-1 sign-extend        -> FFFFFFFF
		inst_rom[23] = enc_i(ADDI,   x17, x0, 2047);    // imm 최대 양수              -> 000007FF
		inst_rom[24] = enc_i(ADDI,   x19, x0,-2048);    // imm 최소 음수              -> FFFFF800
		inst_rom[25] = enc_i(ADDI,   x20, x30,   1);    // INT_MAX + 1 overflow       -> 80000000
		inst_rom[26] = enc_i(ADDI,   x21, x29,  -1);    // INT_MIN - 1 underflow      -> 7FFFFFFF
		inst_rom[27] = enc_i(SLTI,   x22, x31,   0);    // -1 < 0 (signed)            -> 1
		inst_rom[28] = enc_i(SLTI,   x23, x30,  -1);    // INT_MAX < -1               -> 0
		inst_rom[29] = enc_i(SLTI_U, x24, x0,   -1);    // 0 < FFFFFFFF (sext 후 unsigned) -> 1
		inst_rom[30] = enc_i(SLTI_U, x25, x31,  -1);    // 같은 값 비교               -> 0
		inst_rom[31] = enc_i(XORI,   x27, x30,  -1);    // NOT INT_MAX                -> 80000000
		inst_rom[32] = enc_i(ORI,    x28, x0, -2048);   // sext 된 imm 그대로         -> FFFFF800
		inst_rom[33] = enc_i(ANDI,   x16, x31, 2047);   // 하위 11bit 만              -> 000007FF
		inst_rom[34] = enc_i(SLLI,   x17, x1,   31);    // shamt 최대                 -> 80000000
		inst_rom[35] = enc_i(SRLI,   x19, x29,  31);    // 0 채움                     -> 00000001
		inst_rom[36] = enc_i(SRAI,   x20, x29,  31);    // 부호 채움                  -> FFFFFFFF
		inst_rom[37] = enc_i(SRAI,   x21, x30,  31);    // 양수 SRAI                  -> 00000000
		inst_rom[38] = enc_i(SLLI,   x22, x31,   0);    // shamt 0                    -> FFFFFFFF
		inst_rom[39] = enc_i(SRAI,   x23, x29,   0);    // SRAI shamt 0 (imm=0x400)   -> 80000000
		inst_rom[40] = enc_i(ADDI,   x0,  x31,   1);    // x0 에 write 시도 (무시돼야 함)
		inst_rom[41] = enc_i(ADDI,   x24, x0,    0);    // x0 여전히 0 인지           -> 00000000

		//==================================================================
		// Store / Load 경계값  (base x26 = 128)
		//   M[124..127] = AA AA AA AA   (SW x10, -4)
		//   M[128..131] = 00 00 00 80   (SW x29,  0)
		//   M[132..135] = FF FF FF 7F   (SW x30,  4)
		//   M[136..137] = FF FF         (SH x31,  8)
		//   M[138]      = AA            (SB x10, 10)
		//==================================================================
		inst_rom[42] = enc_i(ADDI,   x26, x0,  128);    // base = 128
		inst_rom[43] = enc_s(SW,     x29, x26,   0);
		inst_rom[44] = enc_s(SW,     x30, x26,   4);
		inst_rom[45] = enc_s(SW,     x10, x26,  -4);    // 음수 offset
		inst_rom[46] = enc_s(SH,     x31, x26,   8);
		inst_rom[47] = enc_s(SB,     x10, x26,  10);

		inst_rom[48] = enc_l(LW,     x16, x26,   0);    // -> 80000000
		inst_rom[49] = enc_l(LW,     x17, x26,  -4);    // 음수 offset -> AAAAAAAA
		inst_rom[50] = enc_l(LB,     x19, x26,   3);    // 80 sign     -> FFFFFF80
		inst_rom[51] = enc_l(LBU,    x20, x26,   3);    // 80 zero     -> 00000080
		inst_rom[52] = enc_l(LB,     x21, x26,   7);    // 7F 양수     -> 0000007F
		inst_rom[53] = enc_l(LH,     x22, x26,   2);    // 8000 sign   -> FFFF8000
		inst_rom[54] = enc_l(LHU,    x23, x26,   2);    // 8000 zero   -> 00008000
		inst_rom[55] = enc_l(LH,     x25, x26,   8);    // FFFF sign   -> FFFFFFFF
		inst_rom[56] = enc_l(LHU,    x27, x26,   8);    // FFFF zero   -> 0000FFFF
		inst_rom[57] = enc_l(LBU,    x28, x26,  10);    // SB 한 값    -> 000000AA
		inst_rom[58] = enc_l(LB,     x9,  x26,  -1);    // 음수 offset -> FFFFFFAA

		// 메모리 끝 주소 (252~255) / 시작 주소 (0~3)
		inst_rom[59] = enc_s(SW,     x10, x0,  252);
		inst_rom[60] = enc_l(LW,     x18, x0,  252);    // -> AAAAAAAA
		inst_rom[61] = enc_s(SW,     x30, x0,    0);    // M[0..3] = FF FF FF 7F
		inst_rom[62] = enc_s(SB,     x10, x0,    3);    // M[3] 만 AA 로 (옆 byte 안 깨지는지)
		inst_rom[63] = enc_l(LW,     x16, x0,    0);    // -> AAFFFFFF

		//==================================================================
		// B-type  : 6종 x (taken / not taken) + 같은 값 + 음수 offset
		//   x5 = -1 (FFFFFFFF), x6 = 1, x7 = 1
		//   +8  = 다음 명령 1개 건너뜀 / 건너뛴 자리엔 ADDI x3 마커
		//   마커가 실행되면 = 분기가 안 된 것 (TB 에서 PC FAIL 로도 잡힘)
		//==================================================================
		inst_rom[64]  = enc_i(ADDI,  x5,  x0,  -1);     // x5 = FFFFFFFF
		inst_rom[65]  = enc_i(ADDI,  x6,  x0,   1);     // x6 = 1
		inst_rom[66]  = enc_i(ADDI,  x7,  x0,   1);     // x7 = 1

		inst_rom[67]  = enc_b(BEQ,   x6,  x7,   8);     // 1 == 1            T -> 69
		inst_rom[68]  = enc_i(ADDI,  x3,  x0,   1);     //   (skip 마커)
		inst_rom[69]  = enc_b(BEQ,   x6,  x5,   8);     // 1 == -1           N -> 70

		inst_rom[70]  = enc_b(BNE,   x6,  x5,   8);     // 1 != -1           T -> 72
		inst_rom[71]  = enc_i(ADDI,  x3,  x0,   2);     //   (skip 마커)
		inst_rom[72]  = enc_b(BNE,   x6,  x7,   8);     // 1 != 1            N -> 73

		inst_rom[73]  = enc_b(BLT,   x5,  x6,   8);     // -1 < 1 (signed)   T -> 75
		inst_rom[74]  = enc_i(ADDI,  x3,  x0,   3);     //   (skip 마커)
		inst_rom[75]  = enc_b(BLT,   x6,  x5,   8);     // 1 < -1            N -> 76

		inst_rom[76]  = enc_b(BGE,   x6,  x5,   8);     // 1 >= -1 (signed)  T -> 78
		inst_rom[77]  = enc_i(ADDI,  x3,  x0,   4);     //   (skip 마커)
		inst_rom[78]  = enc_b(BGE,   x6,  x7,   8);     // 1 >= 1 (같은 값)  T -> 80
		inst_rom[79]  = enc_i(ADDI,  x3,  x0,   5);     //   (skip 마커)
		inst_rom[80]  = enc_b(BGE,   x5,  x6,   8);     // -1 >= 1           N -> 81

		inst_rom[81]  = enc_b(BLT_U, x6,  x5,   8);     // 1 < FFFFFFFF      T -> 83
		inst_rom[82]  = enc_i(ADDI,  x3,  x0,   6);     //   (skip 마커)
		inst_rom[83]  = enc_b(BLT_U, x5,  x6,   8);     // FFFFFFFF < 1      N -> 84

		inst_rom[84]  = enc_b(BGE_U, x5,  x6,   8);     // FFFFFFFF >= 1     T -> 86
		inst_rom[85]  = enc_i(ADDI,  x3,  x0,   7);     //   (skip 마커)
		inst_rom[86]  = enc_b(BGE_U, x6,  x7,   8);     // 1 >= 1 (같은 값)  T -> 88
		inst_rom[87]  = enc_i(ADDI,  x3,  x0,   8);     //   (skip 마커)
		inst_rom[88]  = enc_b(BGE_U, x6,  x5,   8);     // 1 >= FFFFFFFF     N -> 89

		// 음수 offset (뒤로 분기) : 89 -> 92 -> 90 -> 93
		inst_rom[89]  = enc_b(BEQ,   x0,  x0,  12);     // 0 == 0            T -> 92
		inst_rom[90]  = enc_b(BEQ,   x0,  x0,  12);     // (뒤로 와서 도착)  T -> 93
		inst_rom[91]  = enc_i(ADDI,  x3,  x0,   9);     //   (skip 마커)
		inst_rom[92]  = enc_b(BNE,   x6,  x5,  -8);     // 1 != -1, -8       T -> 90
		inst_rom[93]  = enc_i(ADDI,  x24, x0, 100);     // 끝 도착 확인      -> 00000064

		//==================================================================
		// U-type 경계값  (LUI : rd = imm20 << 12 / AUIPC : rd = PC + (imm20 << 12))
		//==================================================================
		inst_rom[94]  = enc_u(UL_type, x10, 20'h80000);   // MSB 만 1              -> 80000000
		inst_rom[95]  = enc_u(UL_type, x11, 20'hFFFFF);   // 전부 1, 하위 12bit 0  -> FFFFF000
		inst_rom[96]  = enc_u(UL_type, x12, 20'h00001);   // LSB 만 1              -> 00001000
		inst_rom[97]  = enc_u(UL_type, x13, 20'h00000);   // 0 (이전 값 덮어쓰기)  -> 00000000
		inst_rom[98]  = enc_u(UL_type, x0,  20'h12345);   // x0 에 write 시도 (무시돼야 함)
		inst_rom[99]  = enc_i(ADDI,    x20, x0,     0);   // x0 여전히 0 인지      -> 00000000

		inst_rom[100] = enc_u(LA_type, x14, 20'h00000);   // PC 그대로             -> 00000190
		inst_rom[101] = enc_u(LA_type, x15, 20'h00001);   // PC + 0x1000           -> 00001194
		inst_rom[102] = enc_u(LA_type, x16, 20'hFFFFF);   // PC - 0x1000 (wrap)    -> FFFFF198
		inst_rom[103] = enc_u(LA_type, x17, 20'h80000);   // PC + 0x80000000       -> 8000019C

		// LUI + ADDI 로 32bit 상수 만들기 (li)
		inst_rom[104] = enc_u(UL_type, x18, 20'h12345);   //                       -> 12345000
		inst_rom[105] = enc_i(ADDI,    x18, x18, 12'h678);//  하위 bit11 = 0       -> 12345678
		inst_rom[106] = enc_u(UL_type, x19, 20'h12346);   //  하위 bit11 = 1 이면 +1 보정 -> 12346000
		inst_rom[107] = enc_i(ADDI,    x19, x19, -1348);  //  0xABC (sext = -1348) -> 12345ABC

		//==================================================================
		// J-type  (JAL / JALR : rd = PC+4, 건너뛴 자리엔 ADDI x3 마커 -> x3 = 3 유지돼야 함)
		//   흐름 : 108 -> 110 -> 111 -> 113 -> 116 -> 118 -> 121 -> 119 -> 120 -> 122(끝)
		//==================================================================
		inst_rom[108] = enc_jal (x1,        8);       // 앞으로 점프 : x1 = 1B4, PC -> 110
		inst_rom[109] = enc_i(ADDI, x3, x0, 11);      //   (skip 마커)
		inst_rom[110] = enc_u(LA_type, x5, 20'h0);    // x5 = 1B8 (JALR base)
		inst_rom[111] = enc_jalr(x6, x5,   12);       // x6 = 1C0, PC -> 1B8+12 = 1C4 (113)
		inst_rom[112] = enc_i(ADDI, x3, x0, 12);      //   (skip 마커)
		inst_rom[113] = enc_jal (x0,       12);       // rd = x0 (돌아올 주소 저장 X), PC -> 116
		inst_rom[114] = enc_i(ADDI, x3, x0, 13);      //   (skip 마커)
		inst_rom[115] = enc_i(ADDI, x3, x0, 14);      //   (skip 마커)
		inst_rom[116] = enc_jalr(x8, x5,   33);       // 홀수 offset : (1B8+33) & ~1 = 1D8 (118), x8 = 1D4
		inst_rom[117] = enc_i(ADDI, x3, x0, 15);      //   (skip 마커)
		inst_rom[118] = enc_jal (x9,       12);       // x9 = 1DC, PC -> 121
		inst_rom[119] = enc_i(ADDI, x24, x0, 200);    // (121 에서 뒤로 와서 실행) x24 = C8
		inst_rom[120] = enc_jal (x0,        8);       // PC -> 122 (끝)
		inst_rom[121] = enc_jal (x10,      -8);       // 뒤로 점프 : x10 = 1E8, PC -> 119
		inst_rom[122] = enc_i(ADDI,   x0, x0,   0);    


		// inst_rom[122] 부터 X -> TB 종료

		`endif
		`ifdef SIM_ROM
		void'($value$plusargs("ROM=%s", rom_file));
		$display("[INSTRUCTION_MEM] load ROM : %s", rom_file);
		$readmemh(rom_file, inst_rom);
		`endif




	end



assign instr = inst_rom[instr_addr[31:2]];
// pc가 4씩 증가하므로 -> word align 으로 접근 가능하다 나누기 4니깐 




endmodule
