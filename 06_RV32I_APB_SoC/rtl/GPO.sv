`timescale 1ns / 1ps


module GPO(

	input  logic        PCLK,
	input  logic 		PRESET_n,
	input  logic        PENABLE,
	input  logic        PWRITE,
	input  logic [31:0] PWDATA,
	input  logic [31:0] PADDR,
	input  logic        PSEL1,
	output logic        PREADY,
	
	output logic [31:0] PRDATA1,
	output wire  [7:0]  gpo

);


logic dwe;
logic [3:0] daddr;
logic [7:0] dwdata;



GPO_COMPLETER U_GPO_COM(

.*

);

GPO_U U_GPO(

.*

);




endmodule



module GPO_COMPLETER(

	input logic        PENABLE,
	input logic        PWRITE,
	input logic [31:0] PWDATA,
	input logic [31:0] PADDR,
	input logic 	   PSEL1,
	

	output logic  		dwe,
	output logic [3:0] daddr,
	output logic [7:0] dwdata,
	output logic PREADY 

);

always_comb begin

	dwe    = 0;
	daddr  = 0;
	dwdata = 0;
	PREADY = 0;

	 if(PSEL1 && PENABLE)begin

		if(PWRITE)begin
			 dwe    = 1;
			 daddr  = PADDR[3:0];
			 dwdata = PWDATA[7:0];
			 PREADY = 1;
		end
		
		else begin

			 dwe    = 0;
			 daddr  = PADDR[3:0];
			 PREADY = 1;

		end



	 end

end

endmodule


module GPO_U(


	input logic PCLK,
	input logic PRESET_n, 

	input logic dwe,
	input logic [3:0] daddr,
	input logic [7:0] dwdata,



	// to output 



	output wire  [7:0] gpo,
	output logic [31:0] PRDATA1 
	
);

logic [7:0] DDR;   // direction
logic [7:0] ODR;  //  data 

assign gpo[0] = (DDR[0])? ODR[0] : 'z;
assign gpo[1] = (DDR[1])? ODR[1] : 'z;
assign gpo[2] = (DDR[2])? ODR[2] : 'z;
assign gpo[3] = (DDR[3])? ODR[3] : 'z;
assign gpo[4] = (DDR[4])? ODR[4] : 'z;
assign gpo[5] = (DDR[5])? ODR[5] : 'z;
assign gpo[6] = (DDR[6])? ODR[6] : 'z;
assign gpo[7] = (DDR[7])? ODR[7] : 'z;




always_ff@(posedge PCLK,negedge PRESET_n)begin

	if(!PRESET_n)begin
	
		DDR <= 0;
		ODR <= 0;

	end


	else begin

		if(dwe)begin
			//write 

			if(daddr == 0)begin
					DDR <= dwdata; 
			end

			else if(daddr == 4'd4)begin

					ODR <= dwdata; 

			end					
		end

	end


end


always_comb begin
	PRDATA1 = '0;
	case(daddr)
		4'h0 : PRDATA1 = 32'(DDR);
		4'h4 : PRDATA1 = 32'(ODR);
	endcase

end




endmodule 
























