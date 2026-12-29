`timescale 1ns / 1ps


package rv32i_pkg;


typedef enum logic [2:0]{
	FETCH  = 3'd1,
	DECODE = 3'd2,
	EXCUTE = 3'd3,
	MEM    = 3'd4,
	WB     = 3'd5

}cycle_t; 






typedef enum logic [6:0]{

	R_type    = 7'b011_0011,
	S_type    = 7'b010_0011,
	B_type    = 7'b110_0011,
	I_type    = 7'b001_0011,
	IL_type   = 7'b000_0011,
	UL_type   = 7'b011_0111, // rd = imm
	LA_type   = 7'b001_0111, // rd = PC + imm
	JALR_type = 7'b110_0111, // rd = PC+4 ; PC = rs1 + imm 
	JAL_type  = 7'b110_1111  // rd = PC+4 ; PC += imm 

}opcode_type_t;




typedef enum logic [5:0]{

		//opcode[6:4] / func3
	SB = 6'b010_000, 
	SH = 6'b010_001, 
	SW = 6'b010_010,

	LB  = 6'b000_000,
	LH  = 6'b000_001,
	LW  = 6'b000_010,
	LBU = 6'b000_100,
	LHU = 6'b000_101

}s_il_type_func3_t;




typedef enum logic [4:0]{


	x0  = 5'd0,
	x1  = 5'd1,
	x2  = 5'd2,
	x3  = 5'd3,
	x4  = 5'd4,
	x5  = 5'd5,
	x6  = 5'd6,
	x7  = 5'd7,
	x8  = 5'd8,
	x9  = 5'd9,
	x10 = 5'd10,
	x11 = 5'd11,
	x12 = 5'd12,
	x13 = 5'd13,
	x14 = 5'd14,
	x15 = 5'd15,
	x16 = 5'd16,
	x17 = 5'd17,
	x18 = 5'd18,
	x19 = 5'd19,
	x20 = 5'd20,
	x21 = 5'd21,
	x22 = 5'd22,
	x23 = 5'd23,
	x24 = 5'd24,
	x25 = 5'd25,
	x26 = 5'd26,
	x27 = 5'd27,
	x28 = 5'd28,
	x29 = 5'd29,
	x30 = 5'd30,
	x31 = 5'd31


}register_type_t;


// 파형 디버그용 enum (reg_dbg_t / mem_dbg_t) 은 미사용 표시를 "--" 로 통일하기 위해
// 각각 data_path / control_unit 모듈 안에서 선언 (같은 scope 에 \-- 를 두 번 둘 수 없음)








typedef struct packed {

	logic         [6:0] func7;
	logic         [4:0] rs2;
	logic         [4:0] rs1;
	logic         [2:0] func3;
	logic         [4:0] rd;
	opcode_type_t       opcode;

}r_type_t;


typedef struct packed {
	logic         [11:0] imm;
	logic         [4:0]  rs1;
	logic		  [2:0]  func3;
	logic         [4:0]  rd;
	opcode_type_t        opcode;
}i_type_t;


typedef struct packed {
	logic         [6:0] imm_11_5;
	logic         [4:0]  rs2;
	logic         [4:0]  rs1;
	logic         [2:0]  func3;
	logic         [4:0]  imm_4_0;
	opcode_type_t        opcode;
}s_type_t;


typedef struct packed {
	logic                imm_12;
	logic         [10:5] imm_10_5;
	logic         [4:0]  rs2;
	logic         [4:0]  rs1;
	logic         [2:0]  func3;
	logic         [4:1]  imm_4_1;
	logic                imm_11;
	opcode_type_t        opcode;
}b_type_t;






typedef union packed {
	r_type_t r;
	i_type_t i;
	s_type_t s;
	b_type_t b;
} inst_t; 


typedef enum logic [3:0]{

		//func_7[5] / func3[2:0]

	ALU_ADD   = 4'b0_000,
	ALU_SUB   = 4'b1_000,
	ALU_XOR   = 4'b0_100,
	ALU_OR    = 4'b0_110,
	ALU_AND   = 4'b0_111,
	ALU_SLL   = 4'b0_001,
	ALU_SRL   = 4'b0_101,
	ALU_SRA   = 4'b1_101,
	ALU_SLT   = 4'b0_010,
	ALU_SLT_U = 4'b0_011
	} alu_op_t;

typedef enum logic [2:0]{

	
	ALU_BEQ   = 3'b000,
	ALU_BNE   = 3'b001,
	ALU_BLT   = 3'b100,
	ALU_BGE   = 3'b101,
	ALU_BLT_U = 3'b110,
	ALU_BGE_U = 3'b111
	

} b_type_e; 







// 파형 보기용 // ifdef로 define 했을 경우에만 이걸 볼 수 있도록 하면 될 듯
// 실제 alu_control은 4bit로도 동작하기 때문
typedef enum logic [6:0] {

			// func_7[5] / opcode[6:4] / func3[2:0] 
	ADD   = 7'b0_011_000,
	SUB   = 7'b1_011_000,
	XOR   = 7'b0_011_100,
	OR    = 7'b0_011_110,
	AND   = 7'b0_011_111,
	SLL   = 7'b0_011_001,
	SRL   = 7'b0_011_101,
	SRA   = 7'b1_011_101,
	SLT   = 7'b0_011_010,
	SLT_U = 7'b0_011_011,
	ADDI  = 7'b0_001_000,
	SLTI  = 7'b0_001_010,
	SLTI_U = 7'b0_001_011,
	XORI  = 7'b0_001_100,
	ORI   = 7'b0_001_110,
	ANDI  = 7'b0_001_111,
	SLLI  = 7'b0_001_001,
	SRLI  = 7'b0_001_101,
	SRAI  = 7'b1_001_101,
	
	BEQ   = 7'b0_110_000,
	BNE   = 7'b0_110_001,
	BLT   = 7'b0_110_100,
	BGE   = 7'b0_110_101,
	BLT_U = 7'b0_110_110,
	BGE_U = 7'b0_110_111,
	STORE = 7'b0_010_000,
	LOAD  = 7'b0_000_000


} alu_config_t;


typedef enum logic [7:0] {

	RAM  = 8'h10,
	GPO  = 8'h20,
	GPI  = 8'h21,
	GPIO = 8'h22,
	FND  = 8'h23,
	UART = 8'h24

} select_t; 

typedef enum logic [1:0]{

	IDLE   = 2'd0,
	SETUP  = 2'd1,
	ACCESS = 2'd2


} apb_req_t;











endpackage
