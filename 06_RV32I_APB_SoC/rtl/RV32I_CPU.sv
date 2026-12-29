`timescale 1ns / 1ps

module RV32I_CPU
	import rv32i_pkg::*;
(
	input  logic                    PCLK,
	input  logic                    PRESET_n,
	input  logic             [31:0] instr,
	input  logic             [31:0] PRDATA,
	input  logic                    PREADY,
	
	output logic 					transfer,
	output logic             [31:0] pc,
	output logic             [31:0] PADDR,
	output logic             [31:0] wdata,
	output s_il_type_func3_t        mem_control,
	output logic                    wreq
	

);


logic write_en;
logic alu_src;
logic [2:0] wb_src;
logic branch;
logic jal_src;
logic jalr_src;
logic pc_en;
logic ir_en;
logic [31:0] q_instr;

alu_op_t alu_control;

always_ff @(posedge PCLK, negedge PRESET_n) begin
	if (!PRESET_n)        q_instr <= '0;
	else if (ir_en) q_instr <= instr;
end


control_unit U_CONTROL(

	.opcode(opcode_type_t'(q_instr[6:0])),
	.func3 (q_instr[14:12]),
	.func7 (q_instr[31:25]),
	.*

);

data_path U_DATA_PATH(

	.instr (q_instr),
	.RA1   (register_type_t'(q_instr[19:15])),
	.RA2   (register_type_t'(q_instr[24:20])),
	.WA    (register_type_t'(q_instr[11:7])),
	.*

);



endmodule





module control_unit
	import rv32i_pkg::*;
(

	input PCLK,PRESET_n,	
	input PREADY,
	input opcode_type_t opcode,
	input logic [2:0] func3,
	input logic [6:0] func7,
	


	output logic write_en,
	output alu_op_t alu_control,
	output s_il_type_func3_t mem_control, 
	output logic alu_src,
	output logic [2:0]wb_src,
	output logic branch,
	output logic jal_src,
	output logic jalr_src,
	output logic pc_en,
	output logic ir_en,
	output logic wreq,
	output logic transfer

);




assign mem_control = s_il_type_func3_t'({opcode[6:4],func3});


`ifdef WAVE_DBG

alu_config_t alu_config;

// 파형 보기용 : 아래 control always_comb 와 같은 opcode 분기로 결정
always_comb begin
	alu_config = ADD;
	case(opcode)
		R_type          : alu_config = alu_config_t'({func7[5],opcode[6:4],func3});
		I_type          : alu_config = (func3==3'b101)? alu_config_t'({func7[5],opcode[6:4],func3})
										:alu_config_t'({1'b0,opcode[6:4],func3});
		B_type          : alu_config = alu_config_t'({1'b0,opcode[6:4],func3});
		IL_type : alu_config = alu_config_t'(7'b0_000_000);   // 주소 계산 (rs1 + imm)
		S_type  : alu_config = alu_config_t'(7'b0_010_000);
	endcase
end

// 파형 디버그용 메모리 제어 enum (실제 s_il_type_func3_t 와 분리)
// Store / Load 가 아닌 명령어에서는 "--" 로 표시 (escaped identifier \-- )
typedef enum logic [5:0]{

	MEM_SB   = 6'b010_000,
	MEM_SH   = 6'b010_001,
	MEM_SW   = 6'b010_010,

	MEM_LB   = 6'b000_000,
	MEM_LH   = 6'b000_001,
	MEM_LW   = 6'b000_010,
	MEM_LBU  = 6'b000_100,
	MEM_LHU  = 6'b000_101,

	\--      = 6'b111_111

}mem_dbg_t;

// 파형 디버그용 mem_control (실제 출력 mem_control 은 건드리지 않음)
mem_dbg_t dbg_mem_control;

always_comb begin
	dbg_mem_control = \-- ;
	case (opcode)
		S_type: begin
			case (func3)
				3'b000:  dbg_mem_control = MEM_SB;
				3'b001:  dbg_mem_control = MEM_SH;
				3'b010:  dbg_mem_control = MEM_SW;
				default: dbg_mem_control = \-- ;
			endcase
		end
		IL_type: begin
			case (func3)
				3'b000:  dbg_mem_control = MEM_LB;
				3'b001:  dbg_mem_control = MEM_LH;
				3'b010:  dbg_mem_control = MEM_LW;
				3'b100:  dbg_mem_control = MEM_LBU;
				3'b101:  dbg_mem_control = MEM_LHU;
				default: dbg_mem_control = \-- ;
			endcase
		end
		default: dbg_mem_control = \-- ;
	endcase
end

`endif


cycle_t c_cycle,n_cycle;
logic n_transfer;

always_ff@(posedge PCLK,negedge PRESET_n)begin


	if(!PRESET_n) begin c_cycle <= FETCH;
						transfer <= 0;
				  end 

	else begin
		c_cycle <= n_cycle;
		transfer <= n_transfer;
	end
end


always_comb begin
	write_en    = 0;
	alu_control = ALU_ADD;
	alu_src     = 0;
	wreq        = 0;
	wb_src      = 0;
	branch      = 0;
	jalr_src    = 0;
	jal_src     = 0;
	pc_en       = (c_cycle==EXCUTE)? 1 : 0;
	case(opcode)
		R_type: begin
			alu_control = alu_op_t'({func7[5],func3});
			alu_src     = '0;
			wreq         = '0;
			wb_src      = 3'd0;
			write_en    = (c_cycle == EXCUTE)? 1 : 0;

		end
		S_type : begin
			alu_control = ALU_ADD;
			alu_src     = '1;
			wreq         = (c_cycle == MEM);
			pc_en       = (PREADY && c_cycle==  MEM)? 1 : 0;
			wb_src      = 3'd0;
		end
		IL_type : begin
			alu_control = ALU_ADD;
			alu_src     = '1;
			wreq         = '0;
			wb_src      = 3'd1;
			pc_en       = (c_cycle==WB)? 1 : 0;
			write_en    = (c_cycle == WB)? 1 : 0;
		end

		I_type : begin
			alu_control = (func3==3'b101)? alu_op_t'({func7[5],func3})
							:alu_op_t'({1'b0,func3});
			alu_src     = '1;
			wreq         = '0;
			wb_src 		= 3'd0;
			write_en		= (c_cycle == EXCUTE)? 1 : 0;
		end
	

		B_type : begin
			alu_control = alu_op_t'({1'b0,func3});
			alu_src     = '0;
			wreq         = '0;
			wb_src 		= 3'd0;
			branch 		= '1;
		end


		UL_type : begin      // rd = imm

			alu_control = ALU_ADD;
			alu_src     = '0;
			wreq         = '0;
			wb_src 		= 3'd2;
			branch 		= '0;
			write_en		= (c_cycle == EXCUTE)? 1 : 0;

		end

		LA_type : begin    // rd = PC+ imm

			alu_control = ALU_ADD;
			alu_src     = '0;
			wreq         = '0;
			wb_src      = 3'd3;
			branch      = '0;
			write_en    = (c_cycle == EXCUTE)? 1 : 0;

		end

		JALR_type :begin  	// 현재 pc의 다음을 저장, pc를 지정된 주소값으로 이동
			alu_control = ALU_ADD;
			alu_src     = '1;
			wreq         = '0;
			wb_src      = 3'd4;
			branch      = '0;
			jalr_src    = '1;
			jal_src     = '1;
			write_en    = (c_cycle == EXCUTE)? 1 : 0;
		end


		JAL_type :begin   // 현재 pc의 다음을 저장(pc +4) , 현재 명령어 위치에서 imm 만큼 위치한 명령어 실행
			alu_control = ALU_ADD;
			alu_src     = '0;
			wreq         = '0;
			wb_src 		= 3'd4;
			branch 		= '0;
			jalr_src 	= '0;
			jal_src		= '1;
			write_en    = (c_cycle == EXCUTE)? 1 : 0;
		end



	endcase
	
end




always_comb begin

	n_cycle    = c_cycle;
	n_transfer = 0;
	
	case(c_cycle)


	FETCH : n_cycle = DECODE;

	DECODE:	n_cycle = EXCUTE;

	EXCUTE: begin
				n_cycle = MEM;
				n_transfer = 1;
				case(opcode)

					R_type,I_type,B_type,UL_type,LA_type,
					JALR_type,JAL_type : begin n_cycle = FETCH;
											   n_transfer = 0;
										 end    
										
				endcase	
			
			end

	MEM   : if(PREADY)begin
				if(opcode == IL_type) n_cycle =WB;
				else n_cycle =FETCH;
			end

	WB    : n_cycle = FETCH;

	endcase


end

assign ir_en       = (c_cycle==FETCH)? 1 : 0;

endmodule




//===================================================================================
module data_path
	import rv32i_pkg::*;
#(
	parameter MEM_WIDTH = 32 
)(

	input logic [31:0] instr,
	input logic        alu_src,
	input logic [2:0]  wb_src, // 0 : S  1 : IL  2 : LUI 3 : AUIPC
	input logic        write_en,
	input logic        PCLK,PRESET_n,
	input logic [31:0] PRDATA,
	input logic        jal_src,
	input logic        jalr_src,
	input logic        pc_en,
	input logic        branch,
	input alu_op_t  alu_control,
	input register_type_t RA1,
	input register_type_t RA2,
	input register_type_t WA,

	output logic [MEM_WIDTH-1 : 0] pc,
	
	output logic [31:0] PADDR,
	output logic [31:0] wdata
);




logic [31:0] RD1, RD2,q_RD1,q_RD2;
logic [31:0] q_PRDATA; 
logic [31:0] q_PADDR;
logic [31:0] q_wdata;



logic [31:0] WD;
logic [31:0] pc_mux_0;
logic [31:0] pc_mux_1;

logic [31:0] imm_extend,q_imm_extend;
logic [31:0] alusrc_mux;
logic [31:0] alu_result;
logic b_taken;

logic pc_src;
logic [31:0]  pc_branch;
logic [31:0]  jalr_mux;


logic [3:0]q_alu_control;
logic q_alu_src;





assign PADDR = q_PADDR;
assign wdata = q_wdata;
assign pc_src = b_taken & branch; 

`ifdef WAVE_DBG
// 파형 디버그용 rs1 / rs2 / rd (실제 입력 RA1/RA2/WA 는 건드리지 않음)
// 명령어 타입상 사용하지 않는 레지스터 필드는 "--" 로 표시 (escaped identifier \-- )
typedef enum logic [5:0]{

	X0   = 6'd0,  X1   = 6'd1,  X2   = 6'd2,  X3   = 6'd3,
	X4   = 6'd4,  X5   = 6'd5,  X6   = 6'd6,  X7   = 6'd7,
	X8   = 6'd8,  X9   = 6'd9,  X10  = 6'd10, X11  = 6'd11,
	X12  = 6'd12, X13  = 6'd13, X14  = 6'd14, X15  = 6'd15,
	X16  = 6'd16, X17  = 6'd17, X18  = 6'd18, X19  = 6'd19,
	X20  = 6'd20, X21  = 6'd21, X22  = 6'd22, X23  = 6'd23,
	X24  = 6'd24, X25  = 6'd25, X26  = 6'd26, X27  = 6'd27,
	X28  = 6'd28, X29  = 6'd29, X30  = 6'd30, X31  = 6'd31,
	\--   = 6'd32

}reg_dbg_t;

reg_dbg_t dbg_rs1, dbg_rs2, dbg_rd;

always_comb begin
	dbg_rs1 = \-- ;
	dbg_rs2 = \-- ;
	dbg_rd  = \-- ;
	case (opcode_type_t'(instr[6:0]))
		R_type: begin
			dbg_rs1 = reg_dbg_t'({1'b0, RA1});
			dbg_rs2 = reg_dbg_t'({1'b0, RA2});
			dbg_rd  = reg_dbg_t'({1'b0, WA});
		end
		I_type, IL_type, JALR_type: begin
			dbg_rs1 = reg_dbg_t'({1'b0, RA1});
			dbg_rd  = reg_dbg_t'({1'b0, WA});
		end
		S_type, B_type: begin
			dbg_rs1 = reg_dbg_t'({1'b0, RA1});
			dbg_rs2 = reg_dbg_t'({1'b0, RA2});
		end
		UL_type, LA_type, JAL_type: begin
			dbg_rd  = reg_dbg_t'({1'b0, WA});
		end
		default: begin
			dbg_rs1 = \-- ;
			dbg_rs2 = \-- ;
			dbg_rd  = \-- ;
		end
	endcase
end
`endif

always_ff@(posedge PCLK,negedge PRESET_n)begin


	if(!PRESET_n)begin

		q_imm_extend  <= 0;
		q_RD1         <= 0;
		q_RD2         <= 0;
		q_PRDATA      <= 0;
		q_PADDR       <= 0;
		q_wdata       <= 0;
		q_alu_src     <= 0;
		q_alu_control <= ALU_ADD; 
		
		

	end

	else begin

		q_imm_extend  <= imm_extend;
		q_RD1         <= RD1;
		q_RD2         <= RD2;
		q_PRDATA      <= PRDATA;
		q_PADDR       <= alu_result;
		q_wdata       <= q_RD2;
		q_alu_src     <= alu_src;
		q_alu_control <= alu_control;

	end

end



program_counter U_PC_COUNT(
	.*
);

imm_extends U_IMM_EXTEND(
	.*,
	.imm_extend(imm_extend)
);

register_file#(
	.MEM_WIDTH(MEM_WIDTH)
) REGISTER_FILE (
	.*
);


////////////////////////////////////

alu ALU(

	.bt_en(branch),		
	.alu_control(q_alu_control),
	.alu_0      (q_RD1),
	.alu_1      (alusrc_mux),
	.alu_result (alu_result),
	.b_taken(b_taken)
);


mux2x1 EXTEND_MUX(
	
	.sel     (q_alu_src),
	.mux_0   (q_RD2),
	.mux_1   (q_imm_extend),
	.mux_out (alusrc_mux)

);

////////////////////////////////////


mux5x1 DATA_MEM_MUX(

	.sel     (wb_src),
	.mux_0   (alu_result),
	.mux_1   (q_PRDATA),
	.mux_2	 (q_imm_extend),
	.mux_3	 (pc_mux_1),
	.mux_4	 (pc_mux_0),
	.mux_out (WD)

);



mux2x1 PC_MUX(
	.sel     (jal_src|pc_src),
	.mux_0   (pc_mux_0),
	.mux_1   (jalr_mux),
	.mux_out (pc_branch)
);

pc_alu PC_ALU_0(
	.alu_0(32'd4),
	.alu_1(pc),
	.alu_result(pc_mux_0)
);



pc_alu PC_ALU_1(
	.alu_0(q_imm_extend),
	.alu_1(pc),
	.alu_result(pc_mux_1)
);


mux2x1 JALR_MUX(
	.sel     (jalr_src),
	.mux_0   (pc_mux_1),
	.mux_1   ({alu_result[31:1],1'b0}),
	.mux_out (jalr_mux)
);



endmodule





module imm_extends
	import rv32i_pkg::*;
(

	input  logic [31:0] instr,
	output logic [31:0] imm_extend
	
);

opcode_type_t opcode;
assign opcode = opcode_type_t'(instr[6:0]);


always_comb begin
	
	imm_extend = 32'd0;
		case(opcode)

		S_type  : begin
			imm_extend = 32'(signed'({instr[31:25],instr[11:7]}));
		end

		IL_type,I_type,JALR_type: begin
			imm_extend = 32'(signed'(instr[31:20]));

		end

		B_type : begin
	
			imm_extend = 32'(signed'({instr[31],instr[7],instr[30:25],instr[11:8],
			1'b0})); // B_type 은 imm[12:1], imm[0] = 1'b0 -> 13bit로 최대 

		end

		UL_type,LA_type: begin

			imm_extend = 32'({instr[31:12],12'd0});

		end

		JAL_type : begin
		
			imm_extend = 32'(signed'({instr[31],instr[19:12],instr[20],instr[30:21],1'b0}));

		end

		endcase 

end

endmodule





module program_counter#(
	parameter MEM_WIDTH = 32
)(
	input  logic                 pc_en,
	input  logic [31:0]          pc_branch,
	input  logic                 PCLK,PRESET_n,
	output logic [MEM_WIDTH-1:0] pc


);


logic [31:0] pc_d;



pc_register U_PC_REG(
.pc_q(pc),
.pc_d(pc_branch),
.*
);



endmodule


//==========================================================================
module pc_register(
	input logic pc_en,
	input logic PCLK,PRESET_n,
	input logic [31:0] pc_d,
	output logic [31:0] pc_q

);

always_ff@(posedge PCLK ,negedge PRESET_n)begin
	if(!PRESET_n) pc_q <= '0;

	else begin
		if(pc_en)begin	
			pc_q <= pc_d;
		end

	end

end

endmodule


module pc_alu(

	input logic [31:0] alu_0,
	input logic [31:0] alu_1,
	output logic [31:0] alu_result


);

assign alu_result = alu_0 + alu_1;


endmodule


//===================================================================================

module register_file
	import rv32i_pkg::*;
#(
	parameter MEM_WIDTH = 4
)(

	input logic PCLK, 
	input logic write_en,
	input register_type_t RA1,
	input register_type_t RA2,
	input register_type_t WA,
	input logic [31:0] WD, 
	output logic [31:0] RD1,
	output logic [31:0] RD2

);

logic [31:0] register [0:MEM_WIDTH-1];




always@(posedge PCLK)begin

	if(write_en)begin
		if(WA !='0)begin
		register[WA] <= WD;
		end
	end


end


assign RD1 = (RA1=='0) ? '0 : register[RA1];
assign RD2 = (RA2=='0) ? '0 : register[RA2];





endmodule




module alu
	import rv32i_pkg::*;
(
	
	input alu_op_t alu_control,
	input logic [31:0] alu_0,
	input logic [31:0] alu_1,
	input logic bt_en,
	output logic [31:0] alu_result,
	output logic b_taken
	

);



logic [4:0] shamt;
assign shamt = alu_1[4:0];



always_comb begin

	alu_result = '0;
	case(alu_control)
		ALU_ADD   : alu_result = alu_0 + alu_1;
		ALU_SUB   : alu_result = alu_0 - alu_1;
		ALU_XOR   : alu_result = alu_0 ^ alu_1;
		ALU_OR    : alu_result = alu_0 | alu_1;
		ALU_AND   : alu_result = alu_0 & alu_1;
		ALU_SLL   : alu_result = alu_0 << shamt;
		ALU_SRL   : alu_result = alu_0 >> shamt;
		ALU_SRA   : alu_result = $signed(alu_0) >>> shamt;
		ALU_SLT   : alu_result = ($signed(alu_0) < $signed(alu_1))? 32'd1 : 32'd0;
        ALU_SLT_U : alu_result = (alu_0 < alu_1)? 32'd1 : 32'd0;
	endcase
end

always_comb begin


	b_taken = '0;
	if(bt_en)begin
		case(alu_control[2:0])

		ALU_BEQ          : b_taken    = (alu_0 == alu_1)? 1:0;
		ALU_BNE          : b_taken    = (alu_0 != alu_1)? 1:0;
		ALU_BLT          : b_taken    = ($signed(alu_0) < $signed(alu_1))? 1:0;
		ALU_BGE          : b_taken    = ($signed(alu_0) >= $signed(alu_1))? 1:0;
		ALU_BLT_U        : b_taken    = (alu_0 < alu_1)? 1:0;
		ALU_BGE_U        : b_taken    = (alu_0 >=  alu_1)? 1:0;
		
		endcase	
	end
end


endmodule




module mux2x1(

	input logic sel,
	input logic [31:0] mux_0,
	input logic [31:0] mux_1,
	
	output logic [31:0] mux_out


);



assign mux_out =  sel ? mux_1 : mux_0; 


endmodule


module mux5x1(
	input  logic [2:0]  sel,
	input  logic [31:0] mux_0,
	input  logic [31:0] mux_1,
	input  logic [31:0] mux_2,
	input  logic [31:0] mux_3,
	input  logic [31:0] mux_4,
	output logic [31:0] mux_out


);

always_comb begin
	mux_out = '0;
	case(sel)
		'd0 : mux_out = mux_0;
		'd1 : mux_out = mux_1;
		'd2 : mux_out = mux_2;
		'd3 : mux_out = mux_3;
		'd4 : mux_out = mux_4;
	endcase 


end



endmodule 


















