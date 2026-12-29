`timescale 1ns / 1ps


module RV32I_TOP
	import rv32i_pkg::*;
(
	input  logic       clk,
	input  logic       rst,
	input  logic [7:0] gpi,
	output wire  [7:0] gpo, 
	inout  wire  [7:0] gpio,       // [7:4] SW[11:8] 입력, [3:0] LED[11:8] 출력
	output logic [7:0] fnd_font, 
	output logic [3:0] fnd_com,

	// uart 
	input  logic 	   rx,
	output logic 	   tx


);


//--------------------------------------------------------------------------
// CPU <-> INSTRUCTION_MEM
//--------------------------------------------------------------------------
logic [31:0]      instr;
logic [31:0]      pc;
logic rst_n;

assign rst_n = !rst;
//--------------------------------------------------------------------------
// CPU <-> APB_REQUESTER
//--------------------------------------------------------------------------
logic [31:0]      cpu_addr;      // CPU PADDR  -> REQUESTER ADDR
logic [31:0]      cpu_wdata;     // CPU wdata  -> REQUESTER wreq (32bit write data)
logic             cpu_transfer;  // CPU transfer -> REQUESTER transfer
logic             cpu_write;     // CPU wreq     -> REQUESTER write_en (store 일 때 1)
logic [31:0]      cpu_rdata;     // REQUESTER PRDATA -> CPU PRDATA
logic             cpu_ready;     // REQUESTER PREADY -> CPU PREADY
s_il_type_func3_t mem_control;   // CPU -> APB_RAM (byte/half/word, sign 제어)

//--------------------------------------------------------------------------
// APB bus (REQUESTER <-> slaves)
//--------------------------------------------------------------------------
logic [5:0]       PSELx;
logic             PENABLE;
logic             PWRITE;
logic [31:0]      PADDR;
logic [31:0]      PWDATA;

logic [5:0]       PREADY_SLAVE;
logic [31:0]      PRDATA0, PRDATA1, PRDATA2, PRDATA3, PRDATA4, PRDATA5;
logic             PREADY0,PREADY1,PREADY2,PREADY3,PREADY4,PREADY5;


// slave PREADY 묶음 (bit 위치 = PSELx 위치)
assign PREADY_SLAVE = {PREADY5,PREADY4,PREADY3,PREADY2,PREADY1,PREADY0};



//==========================================================================
// GPI 
//==========================================================================

GPI U_GPI(
	.gpi      (gpi),
	.PCLK     (clk),
	.PRESET_n (rst_n),
	.PENABLE  (PENABLE),
	.PWRITE   (PWRITE),
	.PWDATA   (PWDATA),
	.PADDR    (PADDR),
	.PSEL2    (PSELx[2]),
	.PREADY   (PREADY2),
	.PRDATA2  (PRDATA2)
);

//==========================================================================
// GPI 
//==========================================================================

GPO U_GPO(
	.PCLK     (clk),
	.PRESET_n (rst_n),
	.PENABLE  (PENABLE),
	.PWRITE   (PWRITE),
	.PWDATA   (PWDATA),
	.PADDR    (PADDR),
	.PSEL1    (PSELx[1]),
	.PREADY   (PREADY1),
	.PRDATA1  (PRDATA1),
	.gpo      (gpo)
);


//==========================================================================
// APB SLAVE 3 : GPIO
//==========================================================================
apb_gpio U_APB_GPIO(
	.PCLK     (clk),
	.PRESETn  (rst_n),
	.PENABLE  (PENABLE),
	.PWRITE   (PWRITE),
	.PWDATA   (PWDATA),
	.PADDR    (PADDR),
	.PSEL     (PSELx[3]),
	.PREADY   (PREADY3),
	.PRDATA   (PRDATA3),
	.GPIO     (gpio)
);









//==========================================================================
// APB SLAVE 4 : FND
//==========================================================================
APB_FND U_APB_FND(
	.PCLK     (clk),
	.PRESET_n (rst_n),
	.PENABLE  (PENABLE),
	.PWRITE   (PWRITE),
	.PWDATA   (PWDATA),
	.PADDR    (PADDR),
	.PSEL4    (PSELx[4]),
	.PREADY   (PREADY4),
	.PRDATA   (PRDATA4),
	.fnd_font (fnd_font),
	.fnd_com  (fnd_com)
);


//==========================================================================
// APB SLAVE 5 : UART
//==========================================================================


apb_uart U_APB_UART(
	.PCLK     (clk),
	.PRESETn  (rst_n),
	.PENABLE  (PENABLE),
	.PWRITE   (PWRITE),
	.PWDATA   (PWDATA),
	.PADDR    (PADDR),
	.PSEL     (PSELx[5]),
	.PREADY   (PREADY5),
	.PRDATA   (PRDATA5),
	.tx       (tx),
	.rx       (rx)
);


//==========================================================================
// CPU
//==========================================================================
RV32I_CPU U_RV32I_CPU (
	.PCLK        (clk),
	.PRESET_n    (rst_n),
	.instr       (instr),
	.PRDATA      (cpu_rdata),
	.PREADY      (cpu_ready),
	.transfer    (cpu_transfer),
	.pc          (pc),
	.PADDR       (cpu_addr),
	.wdata       (cpu_wdata),
	.mem_control (mem_control),
	.wreq        (cpu_write)
);


//==========================================================================
// INSTRUCTION MEMORY
//==========================================================================
INSTRUCTION_MEM U_INSTRUCTION_MEM (
	.instr_addr (pc),
	.instr      (instr)
);


//==========================================================================
// APB REQUESTER (master)
//==========================================================================
APB_REQUESTER U_APB_REQUESTER (
	.PCLK         (clk),
	.PRESETn      (rst_n),

	// APB side
	.PREADY_SLAVE (PREADY_SLAVE),
	.PRDATA0      (PRDATA0),
	.PRDATA1      (PRDATA1),
	.PRDATA2      (PRDATA2),
	.PRDATA3      (PRDATA3),
	.PRDATA4      (PRDATA4),
	.PRDATA5      (PRDATA5),
	.PSELx        (PSELx),
	.PENABLE      (PENABLE),
	.PWRITE       (PWRITE),
	.PWDATA       (PWDATA),
	.PADDR        (PADDR),

	// CPU side
	.PRDATA       (cpu_rdata),
	.PREADY       (cpu_ready),
	.ADDR         (cpu_addr),
	.wreq         (cpu_wdata),
	.transfer     (cpu_transfer),
	.write_en     (cpu_write)
);


//==========================================================================
// APB SLAVE 0 : RAM
//==========================================================================
APB_RAM U_APB_RAM (
	.mem_control (mem_control),
	.PCLK        (clk),
	.PENABLE     (PENABLE),
	.PWRITE      (PWRITE),
	.PWDATA      (PWDATA),
	.PADDR       (PADDR),
	.PSEL0       (PSELx[0]),
	.PREADY      (PREADY0),
	.PRDATA0     (PRDATA0)
);



endmodule
