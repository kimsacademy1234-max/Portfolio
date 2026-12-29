`timescale 1ns / 1ps


module INSTRUCTION_MEM
	import rv32i_pkg::*;
(
	

	input  logic [31:0] instr_addr,
	output logic [31:0] instr
	

);



logic [31:0] inst_rom [0:1023];

// 실행 옵션 +ROM=<경로> 로 읽을 파일 지정 (없으면 기본값)

	initial begin
		$readmemh("./rv32i_instr.rom", inst_rom);
	end


assign instr = inst_rom[instr_addr[31:2]];
// pc가 4씩 증가하므로 -> word align 으로 접근 가능하다 나누기 4니깐 




endmodule
