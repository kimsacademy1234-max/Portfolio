`timescale 1ns / 1ps


module APB_RAM
	import rv32i_pkg::*;	
(


	input  s_il_type_func3_t mem_control,
	input  logic        PCLK,
	input  logic        PENABLE,
	input  logic        PWRITE,
	input  logic [31:0] PWDATA,
	input  logic [31:0] PADDR,
	input  logic        PSEL0,
	output logic        PREADY,
	output logic [31:0] PRDATA0


);

logic dwe;
logic [31:0] daddr;
logic [31:0] dwdata;


APB_COMPLETER U_APB_COMPLETER(
	.*
);


DATA_RAM U_DATA_RAM(
	.*
);



endmodule




module APB_COMPLETER(

	input logic        PENABLE,
	input logic        PWRITE,
	input logic [31:0] PWDATA,
	input logic [31:0] PADDR,
	input logic 	   PSEL0,
	


	output logic dwe,
	output logic [31:0] daddr,
	output logic [31:0] dwdata,
	output logic PREADY 

);

always_comb begin

	dwe    = 0;
	daddr  = 0;
	dwdata = 0;
	PREADY = 0;

	 if(PSEL0 && PENABLE)begin

		if(PWRITE)begin
			 dwe    = 1;
			 daddr  = 32'({PADDR[7:0]});
			 dwdata = PWDATA;
			 PREADY = 1;
		end
		
		else begin

			 dwe    = 0;
			 daddr  = 32'({PADDR[7:0]});
			 PREADY = 1;

		end



	 end

end

endmodule



//==========================================================================
// RAM_BANK : 1byte 폭 x 64 depth
//   - write 1 port (동기) / read 1 port (비동기) -> Distributed RAM(LUTRAM) 으로 합성됨
//==========================================================================
module RAM_BANK(

	input  logic       PCLK,
	input  logic       bank_dwe,
	input  logic [5:0] bank_daddr,
	input  logic [7:0] bank_dwdata,
	output logic [7:0] bank_prdata

);

(* ram_style = "distributed" *) logic [7:0] data_mem [0:63];


always_ff@(posedge PCLK)begin

	if(bank_dwe) data_mem[bank_daddr] <= bank_dwdata;

end

assign bank_prdata = data_mem[bank_daddr];


endmodule


//==========================================================================
// DATA_RAM : 256byte = RAM_BANK(64byte) x 4
//
//   daddr[1:0] = bank 선택,  daddr[7:2] = bank 내부 주소
//   BANK0 : 0,4,8 ...  BANK1 : 1,5,9 ...  BANK2 : 2,6,10 ...  BANK3 : 3,7,11 ...
//==========================================================================
module DATA_RAM
	import rv32i_pkg::*;	
(
	input  logic        PCLK,
	input  logic        dwe,
	
	input  s_il_type_func3_t mem_control,

	input  logic [31:0] daddr,
	input  logic [31:0] dwdata,
	output logic [31:0] PRDATA0

);


logic [3:0]  byte_en;                         // 접근 크기 (SB/SH/SW), 정렬 전
logic [3:0]  bank_dwe;                        // bank 별 write enable
logic [31:0] bank_dwdata;                     // [7:0] = BANK0 ... [31:24] = BANK3
logic [31:0] bank_prdata;
logic [31:0] rdata;                           // 정렬 후 : rdata[7:0] = daddr 번지의 byte
logic [5:0]  bank_daddr0, bank_daddr1, bank_daddr2, bank_daddr3;


// bank 주소 : 시작 byte 보다 앞쪽 bank 는 다음 word 를 봐야 함 (비정렬 접근 대응)
assign bank_daddr0 = daddr[7:2] + 6'(daddr[1:0] > 2'd0);
assign bank_daddr1 = daddr[7:2] + 6'(daddr[1:0] > 2'd1);
assign bank_daddr2 = daddr[7:2] + 6'(daddr[1:0] > 2'd2);
assign bank_daddr3 = daddr[7:2];


RAM_BANK U_BANK0(.PCLK(PCLK), .bank_dwe(bank_dwe[0]), .bank_daddr(bank_daddr0), .bank_dwdata(bank_dwdata[7:0]),   .bank_prdata(bank_prdata[7:0]));
RAM_BANK U_BANK1(.PCLK(PCLK), .bank_dwe(bank_dwe[1]), .bank_daddr(bank_daddr1), .bank_dwdata(bank_dwdata[15:8]),  .bank_prdata(bank_prdata[15:8]));
RAM_BANK U_BANK2(.PCLK(PCLK), .bank_dwe(bank_dwe[2]), .bank_daddr(bank_daddr2), .bank_dwdata(bank_dwdata[23:16]), .bank_prdata(bank_prdata[23:16]));
RAM_BANK U_BANK3(.PCLK(PCLK), .bank_dwe(bank_dwe[3]), .bank_daddr(bank_daddr3), .bank_dwdata(bank_dwdata[31:24]), .bank_prdata(bank_prdata[31:24]));


// store 크기 -> byte enable
always_comb begin

	byte_en = 4'b0000;

	if(dwe)begin

		case(mem_control)
			SB : byte_en = 4'b0001;
			SH : byte_en = 4'b0011;
			SW : byte_en = 4'b1111;
			default : byte_en = 4'b0000;
		endcase

	end

end


// daddr[1:0] 만큼 회전 : write 는 bank 위치로, read 는 다시 [7:0] 부터 시작하도록
always_comb begin

	case(daddr[1:0])

		2'd0 : begin
			bank_dwe    = byte_en;
			bank_dwdata = dwdata;
			rdata       = bank_prdata;
		end

		2'd1 : begin
			bank_dwe    = {byte_en[2:0], byte_en[3]};
			bank_dwdata = {dwdata[23:0], dwdata[31:24]};
			rdata       = {bank_prdata[7:0], bank_prdata[31:8]};
		end

		2'd2 : begin
			bank_dwe    = {byte_en[1:0], byte_en[3:2]};
			bank_dwdata = {dwdata[15:0], dwdata[31:16]};
			rdata       = {bank_prdata[15:0], bank_prdata[31:16]};
		end

		default : begin   // 2'd3
			bank_dwe    = {byte_en[0], byte_en[3:1]};
			bank_dwdata = {dwdata[7:0], dwdata[31:8]};
			rdata       = {bank_prdata[23:0], bank_prdata[31:24]};
		end

	endcase

end


// load 크기 / 부호 확장
always_comb begin

	case(mem_control)
		LB  : PRDATA0 = 32'(signed'(rdata[7:0]));
		LH  : PRDATA0 = 32'(signed'(rdata[15:0]));
		LW  : PRDATA0 = rdata;
		LBU : PRDATA0 = 32'(rdata[7:0]);
		LHU : PRDATA0 = 32'(rdata[15:0]);
		default : PRDATA0 = '0;   // latch 방지
	endcase

end


endmodule
