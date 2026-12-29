// GPIO 모듈 //
// 1. 핀 매핑
// GPIO[7:4] : GPI  (Input)  -> SW[11:8]
// GPIO[3:0] : GPO  (Output) -> LED[11:8]

`timescale 1ns / 1ps

module apb_gpio(
    input  logic        PCLK,
    input  logic 		PRESETn,
	//APB COMPLETER
	input  logic [31:0] PADDR,	 // from requester
	input  logic 		PSEL,	 // from requester
	input  logic	    PENABLE, 
	input  logic		PWRITE,  
	input  logic [31:0] PWDATA,  
	output logic		PREADY,   
	output logic [31:0] PRDATA,
	//GPiO inoput port to TOP
	inout  wire  [7:0]  GPIO     // wire : able to z state
                                 // GPIO[7:4] = sw[8:11]  // (input) GPI
                                 // GPIO[3:0] = led[8:11] // (output)GPO
    );

    logic [7:0] DDR;
    logic [7:0] ODR;
	logic [7:0] IDR;
	logic [7:0] gpio_sync_ff0, gpio_sync_ff1; // sysncronizer input

    // APB response
	assign PREADY = PENABLE & PSEL;
    assign PRDATA = (PADDR[7:0] == 8'h00)? {24'h00_0000,DDR} :
                    (PADDR[7:0] == 8'h04)? {24'h00_0000,ODR} :
					(PADDR[7:0] == 8'h08)? {24'h00_0000,IDR} : 32'h0000_0000;
    
    
    // input syncronizer
	genvar i;
	generate
		for(i = 0; i<4; i=i+1)
			assign gpio_sync_ff0[i+4] = (!DDR[i+4]) ? GPIO[i+4]: 1'b0;
	endgenerate

    assign gpio_sync_ff0[3:0] = 4'b0000; // gpio 에서, 입력 (gpi는 4개 (GPIO[7:4]) 사용 하므로, 3:0 부분은 0으로 무시)
	
	always_ff @(posedge PCLK) begin
		if(!PRESETn) begin
			    IDR 		  <= 8'h00;
			    gpio_sync_ff1 <= 8'h00;
		    end else begin
			    gpio_sync_ff1 <= gpio_sync_ff0;
			    IDR 	 	  <= gpio_sync_ff1;
		    end
		end

    // GPO output control
	genvar j;
	generate
		for(j = 0; j<4; j=j+1)
			assign GPIO[j] = (DDR[j]) ? ODR[j]: 1'bz;
	endgenerate

    always_ff @(posedge PCLK) begin
		if(!PRESETn) begin
			DDR <= 8'd0;
            ODR <= 8'd0;
		end else begin
			if(PREADY & PWRITE) begin
			    case(PADDR[7:0])
			    	8'h00 :  DDR <= PWDATA[7:0]; // offset addr : 0x00
			    	8'h04 :  ODR <= PWDATA[7:0]; // offset addr : 0x04
			    endcase
			    end			
			end
		end
endmodule

