

`timescale 1ns / 1ps


module GPI(


	input  logic [7:0]  gpi,
	input  logic        PCLK,
	input  logic        PRESET_n,
	input  logic        PENABLE,
	input  logic        PWRITE,
	input  logic [31:0] PWDATA,
	input  logic [31:0] PADDR,
	input  logic        PSEL2,
	output logic        PREADY,
	
	output logic [31:0] PRDATA2

);


logic dwe;
logic [3:0] daddr;
logic [7:0] dwdata;



GPI_COMPLETER U_GPI_COM(

.*

);

GPI_U U_GPI(

.*

);




endmodule



module GPI_COMPLETER(

	input logic        PENABLE,
	input logic        PWRITE,
	input logic [31:0] PWDATA,
	input logic [31:0] PADDR,
	input logic 	   PSEL2,
	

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

	 if(PSEL2 && PENABLE)begin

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


module GPI_U(


	input logic [7:0] gpi,


	input logic PCLK,
	input logic PRESET_n, 

	input logic dwe,
	input logic [3:0] daddr,
	input logic [7:0] dwdata,



	// to output 

	output logic [31:0] PRDATA2 
	
);

logic [7:0] DDR;   // direction (1 = input enable)
logic [7:0] IDR;   // input data (masked, synchronized)
logic [7:0] gpi_sync1;
logic [7:0] gpi_sync2;

assign IDR = DDR & gpi_sync2;


always_ff@(posedge PCLK,negedge PRESET_n)begin

	if(!PRESET_n)begin
	
		DDR       <= 0;
		gpi_sync1 <= 0;
		gpi_sync2 <= 0;

	end


	else begin
		
		gpi_sync1 <= gpi;
		gpi_sync2 <= gpi_sync1;

		if(dwe)begin
			//write 
			if(daddr == 0)begin
				DDR <= dwdata; 
			end
		end


	end


end


always_comb begin
	PRDATA2 = '0;
	case(daddr)
		4'h0 : PRDATA2 = 32'(DDR);
		4'h4 : PRDATA2 = 32'(IDR);
	endcase

end


endmodule 
























