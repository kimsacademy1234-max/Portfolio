`timescale 1ns / 1ps


module APB_FND(

	
	input  logic        PCLK,
	input  logic        PRESET_n,
	input  logic        PENABLE,
	input  logic        PWRITE,
	input  logic [31:0] PWDATA,
	input  logic [31:0] PADDR,
	input  logic        PSEL4,
	output logic        PREADY,
	output logic [31:0] PRDATA,
	

	output logic [7:0] fnd_font,
	output logic [3:0] fnd_com

);


logic        tick_100hz,tick_4khz;
logic [31:0] RDATA;
logic        FND_READY;
logic        UART_SEL;
logic [3:0]  ANODE_SEL;
logic        WATCH_SEL;
logic        EMPTY;
logic        UART_FLAG;
logic        FND_EN; // reg
logic        DISPLAY_EN;
logic [7:0]	 UART_DATA;
logic        SW_SEL;
logic [31:0] DDR_SW;



FND_COMPLETER U_FND_COMPLETER(
	.*,
	.PADDR(PADDR[7:0])
);

FND_CONTROLER U_FND_CONTROLER(
	.*
);


clock_tick_generator #(
	.CLK_FRQ(4000) 
) U_CLK_GEN_4KHZ(


    .i_clk(PCLK),
    .i_rst(PRESET_n),
    .o_clk(tick_4khz)
);


clock_tick_generator #(
	.CLK_FRQ(100) 
) U_CLK_GEN_100HZ(


    .i_clk(PCLK),
    .i_rst(PRESET_n),
    .o_clk(tick_100hz)
);



endmodule

//----------------------FND_COMPLETER-------------------------------//


module FND_COMPLETER(

	input  logic        PCLK,
	input  logic        PRESET_n,

	input  logic [7:0]  PADDR,
	input  logic [31:0] PWDATA,
	input  logic        PWRITE,
	input  logic        PSEL4,
	input  logic        PENABLE,
	output logic        PREADY,
	output logic [31:0] PRDATA,
	

	// to fnd module 
	input  logic [31:0] RDATA,
	input  logic 		FND_READY,

	output logic [7:0]  UART_DATA,
	output logic        UART_SEL,
	output logic [3:0]  ANODE_SEL, 
	output logic 		WATCH_SEL,
	output logic 		EMPTY,
	output logic		UART_FLAG,

	output logic 		FND_EN,    // reg
	output logic 		DISPLAY_EN,
	output logic        SW_SEL,
	output logic [31:0] DDR_SW     // 0x10, 소프트웨어가 디코딩한 폰트 {digit3,digit2,digit1,digit0}, active-low

);

logic 	     FND_WRITE;
logic [7:0]  ADDR; 
logic [7:0]  DDR_UART;  // 0x00
logic [7:0]  DDR_UART_STATUS; //0x04
logic [7:0]  CTR; // 0x08


assign UART_DATA = DDR_UART[7:0];

assign UART_SEL   = CTR[0];
assign WATCH_SEL  = CTR[1];
assign DISPLAY_EN = CTR[2]; 
assign SW_SEL     = CTR[3];
assign ANODE_SEL  = CTR[7:4];

assign EMPTY      = DDR_UART_STATUS[2]; 
//assign FULL		  = DDR_UART_STATUS[1];   
assign PREADY	  = FND_READY;





always_comb begin

	FND_WRITE = 0;
	FND_EN 	  = 0;
	ADDR	  = 0;
	UART_FLAG = 0;
	if(PSEL4 && PENABLE)begin
		FND_EN = 1;
		if(PWRITE)begin
			FND_WRITE  = 1;
			ADDR	   = PADDR;
			if(ADDR == 8'd0)begin
				UART_FLAG = 1;
			end
		end
		else ADDR 	   = PADDR; 
	end

end



always_ff@(posedge PCLK,negedge PRESET_n)begin

	if(!PRESET_n)begin
		DDR_UART        <= 0;
		CTR             <= 0;
		DDR_UART_STATUS <= 0;
		DDR_SW          <= 32'hFFFF_FFFF; // 전체 소등
	end

	else begin
		if(FND_EN)begin
			if(FND_WRITE)begin
				case(ADDR)
					8'd0 : DDR_UART        <= PWDATA[7:0];
					8'd4 : DDR_UART_STATUS <= PWDATA[7:0];
					8'd8 : CTR             <= PWDATA[7:0]; 
					8'd16: DDR_SW          <= PWDATA;
				endcase	
			end
		end
	end
end

always_comb begin

	PRDATA = '0;
	case(ADDR)
	8'd12 : PRDATA = RDATA;
	endcase

end



endmodule 



//----------------------FND_CONTROLER-------------------------------//



module FND_CONTROLER(


	input logic       PCLK,
	input logic       PRESET_n,
	input logic       tick_4khz,
	input logic       tick_100hz,
	input logic       UART_SEL,
	input logic       UART_FLAG,
	input logic [3:0] ANODE_SEL,
	input logic       WATCH_SEL,
	input logic       EMPTY,
	input logic [7:0] UART_DATA,
	
	// enable signal
	input  logic        FND_EN,
	input  logic        DISPLAY_EN,
	input  logic        SW_SEL,
	input  logic [31:0] DDR_SW,
	// to completer 
	output logic        FND_READY,
	output logic [31:0] RDATA,
	
	// to fnd 
	output logic [3:0]  fnd_com,
	output logic [7:0]  fnd_font

); 


logic 		UART_EN;

logic [7:0] UART_FND_DATA;
logic [31:0] UART_READ_DATA;

logic [7:0] WATCH_FND_DATA;
logic [31:0] WATCH_READ_DATA;

logic [7:0] SW_FND_DATA;


logic [1:0] FND_SEL;
logic [2:0] FND_SEL_WATCH;
logic [3:0] DEC_FND_COM;
logic [6:0] msec_data;
logic [5:0] sec_data;
logic [5:0] min_data;
logic [4:0] hour_data;
	

assign WATCH_READ_DATA = {8'(hour_data),8'(min_data),8'(sec_data),8'(msec_data)};



always_ff@(posedge PCLK,negedge PRESET_n)begin

	if(!PRESET_n)begin
		FND_READY <= 0;
	end

	else begin
		FND_READY <= 0;
		if(FND_EN)begin
			FND_READY <= 1;
		end
	end
end


assign UART_EN = FND_READY & FND_EN & UART_FLAG;




mux_2x1 U_MUX_2X1_RDATA(
    .i_sel  (UART_SEL),
    .i_d0   (WATCH_READ_DATA), // WATCH
    .i_d1   (UART_READ_DATA),
	.o_data (RDATA)
);


// DDR_SW 폰트를 디코더 없이 자리별로 바로 출력
mux_4x1 #(
	.WIDTH(8)
)U_MUX_4X1_SW(
    .i_sel  (FND_SEL),
    .i_d0   (DDR_SW[7:0]),
    .i_d1   (DDR_SW[15:8]),
    .i_d2   (DDR_SW[23:16]),
    .i_d3   (DDR_SW[31:24]),
	.o_data (SW_FND_DATA)
);


mux_4x1 #(
	.WIDTH(8)
)U_MUX_4X1_FONT(
    .i_sel  ({SW_SEL,UART_SEL}),
    .i_d0   (WATCH_FND_DATA), // WATCH
    .i_d1   (UART_FND_DATA),  // UART
    .i_d2   (SW_FND_DATA),    // SW
    .i_d3   (SW_FND_DATA),    // SW
	.o_data (fnd_font)
);


watch U_WATCH(
.i_tick(tick_100hz),
.FND_SEL(FND_SEL_WATCH),
.*
);


FND_UART U_FND_UART(
	.UART_RDATA    (UART_READ_DATA),
	.*
);


counter_4 U_4_COUNTER(
	
	.tick      (tick_4khz),
	.i_clk     (PCLK),
	.i_reset_n (PRESET_n),
	.o_sel     (FND_SEL)
);


counter_8 U_8_COUNTER(
	
	.tick      (tick_4khz),
	.i_clk     (PCLK),
	.i_reset_n (PRESET_n),
	.o_sel     (FND_SEL_WATCH)
);





mux_2x1 #(
	.WIDTH(4)
)U_MUX_2X1_FND_COM(
    .i_sel  (DISPLAY_EN),
    .i_d0   (4'hf), 
    .i_d1   (DEC_FND_COM | ~ANODE_SEL),
	.o_data (fnd_com)
);


decoder_2x4 U_DECODER_2X4(
	.i_sel(FND_SEL),
	.o_fnd_com(DEC_FND_COM)
);



endmodule 


module watch (


	input  logic [2:0] FND_SEL,
	input  logic       WATCH_SEL,
	input  logic       i_tick,
	input  logic       PCLK,
	input  logic       PRESET_n,
	output logic [7:0] WATCH_FND_DATA,
	output logic [6:0] msec_data,
	output logic [5:0] sec_data,
	output logic [5:0] min_data,
	output logic [4:0] hour_data

);



logic [6:0] o_wt_msec;
logic [5:0] o_wt_sec;
logic [5:0] o_wt_min;
logic [4:0] o_wt_hour;

logic  [3:0] w_msec_digit1, w_msec_digit10;
logic  [3:0] w_sec_digit1,  w_sec_digit10;
logic  [3:0] w_min_digit1,  w_min_digit10;
logic  [3:0] w_hour_digit1, w_hour_digit10;

logic [3:0] w_sec_msec_data;
logic [3:0] w_hour_min_data;

logic [7:0] w_hour_fnd_data;
logic [7:0] w_sec_fnd_data;
logic 		msec_tick;

logic 		dot;


assign msec_data =  o_wt_msec;
assign sec_data  =  o_wt_sec;
assign min_data  =  o_wt_min;
assign hour_data =  o_wt_hour;


always_ff@(posedge PCLK ,negedge PRESET_n)begin
	
	if(!PRESET_n)begin
		dot <= 0;
	end

	else begin 
		if(msec_tick)begin
			dot <= dot + 1;
		end
	end
	
end



watch_datapath U_WATCH_DATA_PATH(
   .*
);


digit_splitter#(
	.WIDTH(7)
)U_DIGIT_MSEC(
	.i_value   (o_wt_msec),
    .o_digit1  (w_msec_digit1),
    .o_digit10 (w_msec_digit10)
);


digit_splitter#(
	.WIDTH(6)
)U_DIGIT_SEC(
	.i_value   (o_wt_sec),
    .o_digit1  (w_sec_digit1),
    .o_digit10 (w_sec_digit10)
);


digit_splitter#(
	.WIDTH(6)
)U_DIGIT_MIN(
	.i_value   (o_wt_min),
    .o_digit1 (w_min_digit1),
    .o_digit10(w_min_digit10)
);


digit_splitter#(
	.WIDTH(5)
)U_DIGIT_HOUR(
	.i_value   (o_wt_hour),
    .o_digit1 (w_hour_digit1),
    .o_digit10(w_hour_digit10)
);




mux_8x1 #(
	.WIDTH(4)
)U_MUX_8X1_MSEC_SEC(
    .i_sel  (FND_SEL),
    .i_d0   (w_msec_digit1),
    .i_d1   (w_msec_digit10),
    .i_d2   (w_sec_digit1),
    .i_d3   (w_sec_digit10),
    .i_d4   (4'hF),
    .i_d5   (4'hF),
    .i_d6   ({3'b111,dot}),
    .i_d7   (4'hF),
	.o_data (w_sec_msec_data)
);



mux_8x1 #(
	.WIDTH(4)
)U_MUX_8X1_HOUR_MIN(
    .i_sel  (FND_SEL),
    .i_d0   (w_min_digit1),
    .i_d1   (w_min_digit10),
    .i_d2   (w_hour_digit1),
    .i_d3   (w_hour_digit10),
    .i_d4   (4'hF),
    .i_d5   (4'hF),
    .i_d6   ({3'b111,dot}),
    .i_d7   (4'hF),
	.o_data (w_hour_min_data)
);



fnd_decoder U_SEC_DECODER(
	.i_bcd      (w_sec_msec_data),
	.o_fnd_font (w_sec_fnd_data)
);


fnd_decoder U_MSEC_DECODER(
	.i_bcd      (w_hour_min_data),
	.o_fnd_font (w_hour_fnd_data)
);



mux_2x1 #(
	.WIDTH(8)
)U_MUX_2X1_MUX_SEC(
    .i_sel  (WATCH_SEL),
    .i_d0   (w_sec_fnd_data), 
    .i_d1   (w_hour_fnd_data),
	.o_data (WATCH_FND_DATA)
);


endmodule







// ------------------------FND_UART-----------------------------------//



module FND_UART(
	input  logic [1:0]  FND_SEL,
	input  logic        tick_4khz,
	input  logic        PCLK,
	input  logic        PRESET_n,
	input  logic        EMPTY,
	input  logic [7:0]  UART_DATA,
	input  logic        UART_EN,
	output logic [7:0]  UART_FND_DATA,
	output logic [31:0] UART_RDATA // UART_READ_DATA

);

logic [31:0]             Q_UART_DATA;
logic [31:0]             O_UART_DATA;
logic [$clog2(8000)-1:0] count;
logic                    empty_flag;
logic 					 count_flag;
logic [7:0]				 w_mux_uart_data;



assign UART_RDATA  = Q_UART_DATA;

assign O_UART_DATA = (empty_flag)? "empt" : Q_UART_DATA;



always_ff@(posedge PCLK,negedge PRESET_n)begin

	if(!PRESET_n)begin
		Q_UART_DATA <="----";
		empty_flag  <= 0;
	end

	else begin

		if(UART_EN)begin

				if(!EMPTY)begin
					Q_UART_DATA <= {Q_UART_DATA[23:0],UART_DATA};
					empty_flag  <= 0;
				end
				else begin
					empty_flag  <= 1;
				end
			
	    end
					

		else begin
			if(count_flag)begin
					empty_flag <= 0;
			end	
		end

	end
end


always_ff@(posedge PCLK,negedge PRESET_n)begin


	if(!PRESET_n)begin 
		count      <= 0;
		count_flag <= 0;
	end

	else begin
		count_flag <= 0;
		if(empty_flag && !count_flag)begin
			if(tick_4khz) begin
				count <= count + 1;
				if(count == 7999)begin  // 2 sec 동안 empty 보여주기 
					count_flag <= 1;
					count      <= 0;
				end
			end
		end
		else count <= 0;

	end

end



ASCII_TO_FND UART_DATA_0(
	.UART_DATA   (w_mux_uart_data),
	.CONVERT_FND (UART_FND_DATA)
);



mux_4x1 #(
	.WIDTH(8)
)U_MUX_4X1_MSEC_SEC(
    .i_sel  (FND_SEL),
    .i_d0   (O_UART_DATA[7:0]),
    .i_d1   (O_UART_DATA[15:8]),
    .i_d2   (O_UART_DATA[23:16]),
    .i_d3   (O_UART_DATA[31:24]),
	.o_data (w_mux_uart_data)
);





endmodule 



// ------------------------ASCII_TO_FND-----------------------------------//
// 조합 논리 회로 


module ASCII_TO_FND(

 input  logic [7:0] UART_DATA,
 output logic [7:0] CONVERT_FND

);


always_comb begin

	// active-low, {dp,g,f,e,d,c,b,a}
	case(UART_DATA)

		"0"      : CONVERT_FND = 8'hC0;
		"1"      : CONVERT_FND = 8'hF9;
		"2"      : CONVERT_FND = 8'hA4;
		"3"      : CONVERT_FND = 8'hB0;
		"4"      : CONVERT_FND = 8'h99;
		"5"      : CONVERT_FND = 8'h92;
		"6"      : CONVERT_FND = 8'h82;
		"7"      : CONVERT_FND = 8'hF8;
		"8"      : CONVERT_FND = 8'h80;
		"9"      : CONVERT_FND = 8'h90;
		"A", "a" : CONVERT_FND = 8'h88;
		"B", "b" : CONVERT_FND = 8'h83;
		"C", "c" : CONVERT_FND = 8'hC6;
		"D", "d" : CONVERT_FND = 8'hA1;
		"E", "e" : CONVERT_FND = 8'h86;
		"F", "f" : CONVERT_FND = 8'h8E;
		"G", "g" : CONVERT_FND = 8'hC2;
		"H", "h" : CONVERT_FND = 8'h89;
		"I", "i" : CONVERT_FND = 8'hCF;
		"J", "j" : CONVERT_FND = 8'hE1;
		"L", "l" : CONVERT_FND = 8'hC7;
		"N", "n" : CONVERT_FND = 8'hAB;
		"O", "o" : CONVERT_FND = 8'hA3;
		"P", "p" : CONVERT_FND = 8'h8C;
		"Q", "q" : CONVERT_FND = 8'h98;
		"R", "r" : CONVERT_FND = 8'hAF;
		"S", "s" : CONVERT_FND = 8'h92;
		"T", "t" : CONVERT_FND = 8'h87;
		"U", "u" : CONVERT_FND = 8'hC1;
		"Y", "y" : CONVERT_FND = 8'h91;
		"Z", "z" : CONVERT_FND = 8'hA4;
		"-"      : CONVERT_FND = 8'hBF;
		"_"      : CONVERT_FND = 8'hF7;
		"="      : CONVERT_FND = 8'hB7;
		"."      : CONVERT_FND = 8'h7F;
		"?"      : CONVERT_FND = 8'hAC;

		default  : CONVERT_FND = 8'hBF; // 표시할 수 없는 문자는 '-' 표시

	endcase

end



endmodule






// ------------------------counter_4-----------------------------------//
module counter_4(


input  logic       tick,
input  logic       i_clk,
input  logic       i_reset_n,
output logic [1:0] o_sel

);

always_ff@(posedge i_clk or negedge i_reset_n)begin
if(!i_reset_n)begin
		o_sel <= 2'b00;
end
else begin 
	if(tick)begin
			o_sel <= o_sel + 1;
	end
end

end

endmodule

module counter_8(


input  logic       tick,
input  logic       i_clk,
input  logic       i_reset_n,
output logic [2:0] o_sel

);

always_ff@(posedge i_clk or negedge i_reset_n)begin
if(!i_reset_n)begin
		o_sel <= 3'd0;
end
else begin 
	if(tick)begin
			o_sel <= o_sel + 1;
	end
end

end

endmodule













// ------------------------clock_tick_generator-----------------------------------//

module clock_tick_generator #(
    parameter CLK_FRQ = 1000
) (
    input  logic i_clk,
    input  logic i_rst,
    output logic o_clk
);

    parameter FCOUNT = (100_000_000 / CLK_FRQ);
    reg [$clog2(FCOUNT)-1:0] r_counter;

    always @(posedge i_clk or negedge i_rst) begin
        if (!i_rst) begin
            r_counter  <= 0;
            o_clk <= 0;
        end else begin
            r_counter <= r_counter + 1;
            if (r_counter == FCOUNT - 1) begin
                r_counter  <= 0;
                o_clk <= 1;
            end else begin
                o_clk <= 0;
            end
        end
    end

endmodule

//-------------------------------MUX---------------------------------------//

module mux_2x1 #(
    parameter WIDTH = 32
)(
    input  logic  	          i_sel,
    input  logic  [WIDTH-1:0] i_d0,
    input  logic  [WIDTH-1:0] i_d1,

    output logic  [WIDTH-1:0] o_data
);

always_comb begin
				o_data  = 0;
    case (i_sel)
		  1'b0 : o_data = i_d0;
          1'b1 : o_data = i_d1;
    endcase
end

endmodule


module mux_4x1 #(
    parameter WIDTH = 8
) (
    input logic [1:0]       i_sel,
    input logic [WIDTH-1:0] i_d0,
    input logic [WIDTH-1:0] i_d1,
    input logic [WIDTH-1:0] i_d2,
    input logic [WIDTH-1:0] i_d3,
	output logic  [WIDTH-1:0] o_data
);

always_comb begin
	o_data  = 0;
    case (i_sel)
		2'd0 : o_data = i_d0;
		2'd1 : o_data = i_d1;
        2'd2 : o_data = i_d2;
        2'd3 : o_data = i_d3;
    endcase
end

endmodule


module mux_8x1 #(
    parameter WIDTH = 8
) (
    input logic [2:0]       i_sel,
    input logic [WIDTH-1:0] i_d0,
    input logic [WIDTH-1:0] i_d1,
    input logic [WIDTH-1:0] i_d2,
    input logic [WIDTH-1:0] i_d3,
    input logic [WIDTH-1:0] i_d4,
    input logic [WIDTH-1:0] i_d5,
    input logic [WIDTH-1:0] i_d6,
    input logic [WIDTH-1:0] i_d7,
	output logic  [WIDTH-1:0] o_data
);

always_comb begin
	o_data  = 0;
    case (i_sel)
		3'd0 : o_data = i_d0;
		3'd1 : o_data = i_d1;
        3'd2 : o_data = i_d2;
        3'd3 : o_data = i_d3;
		3'd4 : o_data = i_d4;
		3'd5 : o_data = i_d5;
        3'd6 : o_data = i_d6;
        3'd7 : o_data = i_d7;
    endcase
end

endmodule









//-----------------------------DECODER------------------------------------//

module decoder_2x4 (
    input  wire [1:0] i_sel,

    output reg  [3:0] o_fnd_com
);

    always @(*) begin
        case (i_sel)
            2'b00:   o_fnd_com = 4'b1110;
            2'b01:   o_fnd_com = 4'b1101;
            2'b10:   o_fnd_com = 4'b1011;
            2'b11:   o_fnd_com = 4'b0111;
            default: o_fnd_com = 4'b1111;
        endcase
    end

endmodule



module fnd_decoder (
    input      [3:0] i_bcd,
    output reg [7:0] o_fnd_font
);

    always @(i_bcd) begin
        case (i_bcd)
            4'h0: o_fnd_font = 8'hC0;
            4'h1: o_fnd_font = 8'hF9;
            4'h2: o_fnd_font = 8'hA4;
            4'h3: o_fnd_font = 8'hB0;
            4'h4: o_fnd_font = 8'h99;
            4'h5: o_fnd_font = 8'h92;
            4'h6: o_fnd_font = 8'h82;
            4'h7: o_fnd_font = 8'hF8;
            4'h8: o_fnd_font = 8'h80;
            4'h9: o_fnd_font = 8'h90;
			4'hE: o_fnd_font = 8'h7f;		
			4'hF: o_fnd_font = 8'hff;

            default: o_fnd_font = 8'hC0;
        endcase
    end

endmodule




//----------------------------SPLITER------------------------------------//



module digit_splitter #(
    parameter WIDTH = 7
)(
    input  [WIDTH-1:0] i_value,
    output [3:0]       o_digit1,
    output [3:0]       o_digit10
);

    assign o_digit1  = (i_value) % 10;
    assign o_digit10 = (i_value / 10) % 10;

endmodule


































