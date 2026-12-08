`timescale 1ns/1ps

interface uart_interface(input clk);

	logic rst;
	logic rx;
	logic tx;
	logic error;
	logic handshake;
	logic get;
	logic btn;
	logic set;
	logic off_set;
	logic mode;
	logic auto;

endinterface
