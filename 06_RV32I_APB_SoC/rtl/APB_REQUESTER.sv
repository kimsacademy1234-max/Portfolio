`timescale 1ns / 1ps


module APB_REQUESTER
	import rv32i_pkg::*;
(
	


	input  logic        PCLK,PRESETn,

	// APB_REQUESTER
	input  logic [5:0]  PREADY_SLAVE,
	input  logic [31:0] PRDATA0,
	input  logic [31:0] PRDATA1,
	input  logic [31:0] PRDATA2,
	input  logic [31:0] PRDATA3,
	input  logic [31:0] PRDATA4,
	input  logic [31:0] PRDATA5,
	output logic [5:0]  PSELx,
	output logic        PENABLE,
	output logic        PWRITE,
	output logic [31:0] PWDATA,
	output logic [31:0] PRDATA,
	output logic [31:0] PADDR,
	output logic 		PREADY,


	// SYSTEM
	input  logic [31:0] ADDR, // full address (decode: Addr[31:28] + Addr[15:12])
	input  logic [31:0] wreq,
	input  logic        transfer,
	input  logic 		write_en
	
);




logic [2:0] mux_sel;
logic [7:0] ADDR_DEC;
logic [31:0] w_rdata;
logic [5:0] pselx;
logic done;


assign PREADY = PENABLE & (|(PREADY_SLAVE & PSELx));
assign PRDATA = (done)? w_rdata : 0;  



mux6x1 U_MUX_6X1(
.sel     (mux_sel),
.mux_0   (PRDATA0),
.mux_1   (PRDATA1),
.mux_2   (PRDATA2),
.mux_3   (PRDATA3),
.mux_4   (PRDATA4),
.mux_5   (PRDATA5),
.mux_out (w_rdata)
);


addr_decoder U_ADDR_DECODER(

	.select  (select_t'(ADDR_DEC)),
	.mux_sel (mux_sel),
	.PSELx(pselx)
);



APB_CONTROLLER U_APB_CONTROLLER(

	.PREADY(PREADY),
	.done(done),
	.*
);



endmodule

//////////////////////////////////////////////////////////////////////////////
module APB_CONTROLLER
	import rv32i_pkg::*;
(

	input  logic        PCLK,PRESETn,
	input  logic        PREADY,
	output logic        PENABLE,
	output logic        PWRITE,
	output logic [31:0] PADDR,
	output logic [31:0] PWDATA,
	output logic [7:0]  ADDR_DEC,
	output logic [5:0]  PSELx,
	output logic        done,


	// MCU 
	input logic transfer,
	input logic [31:0] wreq,
	input logic write_en,
	input logic [31:0] ADDR,
	input logic [5:0] pselx

);

apb_req_t        c_state,n_state;
logic     [31:0] q_PWDATA;
logic            q_PWRITE;
logic     [31:0] q_PADDR;





assign PSELx = (c_state != IDLE)? pselx : '0; 
assign done  = (c_state == ACCESS)&&PREADY; // CPU는 done일 때 PRDATA 사용



always_ff@(posedge PCLK,negedge PRESETn)begin


	if(!PRESETn)begin
	
		c_state  <= IDLE;
		q_PADDR  <= 0;
		q_PWRITE <= 0;
		q_PWDATA <= 0;
		ADDR_DEC <= 0;

	end
	
	else begin

		c_state <= n_state;
		
			if((c_state == IDLE && transfer) || (c_state == ACCESS && PREADY && transfer))begin

				q_PWRITE <= write_en;
				q_PADDR  <= ADDR;
				q_PWDATA <= wreq;
				ADDR_DEC <= {ADDR[31:28], ADDR[15:12]};

			end
		

	end

end

always_comb begin

	n_state = IDLE;
	PENABLE = 0;
	PWRITE  = 0;
	PWDATA  = 0;
	PADDR   = 0;

	case(c_state)
	
	IDLE  : begin
				if(transfer)begin
				
					n_state = SETUP;

				end else begin
					n_state = IDLE;
				end
		
			end
	
	SETUP  :begin
				n_state = ACCESS;
				PWRITE  = q_PWRITE;
				PWDATA  = q_PWDATA;
				PADDR 	= q_PADDR;
				
			end
	
	ACCESS  : begin
				PENABLE = 1;
				PWRITE  = q_PWRITE;
				PWDATA  = q_PWDATA;
				PADDR 	= q_PADDR;

				if(PREADY)begin
					if(transfer) n_state = SETUP;
					else 		n_state = IDLE;
				end
				else 	n_state = ACCESS;

			  end
	endcase


end


endmodule

/////////////////////////////////////////////////////////////////////////////



module addr_decoder
	import rv32i_pkg::*;
(

	input  select_t       select,
	output logic    [2:0] mux_sel,
	output logic	[5:0] PSELx

);


always_comb begin

	mux_sel = 3'd7;
	PSELx[0]= 0;
	PSELx[1]= 0;	
	PSELx[2]= 0;	
	PSELx[3]= 0;
	PSELx[4]= 0;
	PSELx[5]= 0;	

	case(select)
		RAM : begin PSELx[0]= 1; mux_sel = 3'd0; end 
		GPO : begin PSELx[1]= 1; mux_sel = 3'd1; end
		GPI : begin PSELx[2]= 1; mux_sel = 3'd2; end
		GPIO: begin PSELx[3]= 1; mux_sel = 3'd3; end
		FND : begin PSELx[4]= 1; mux_sel = 3'd4; end
		UART: begin PSELx[5]= 1; mux_sel = 3'd5; end	
	endcase

end


endmodule 

//////////////////////////////////////////////////////////////////////////
module mux6x1(
	input  logic [2:0]  sel,
	input  logic [31:0] mux_0,
	input  logic [31:0] mux_1,
	input  logic [31:0] mux_2,
	input  logic [31:0] mux_3,
	input  logic [31:0] mux_4,
	input  logic [31:0] mux_5,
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
		'd5 : mux_out = mux_5;
	endcase


end


endmodule

