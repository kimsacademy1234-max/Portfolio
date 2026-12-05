`timescale 1ns / 1ps

// RX ─▶ FIFO_RX ─┬─▶ ASCII_DECODER (명령 해석)
//                └─▶ FIFO_TX ─▶ TX (loopback 에코)
module uart_loopback_top #(
	parameter BIT_WIDTH  = 8,
	parameter RX_DEPTH   = 4,
	parameter TX_DEPTH   = 4,
	parameter TICK_FRQ   = 9600*16
)(
	input  logic                  i_clk, i_rst,

	// UART
	input  logic                  i_rx,
	output logic                  o_tx,

	// ASCII - DECODER
	output logic                  o_error,
	output logic                  o_handshake,
	output logic                  o_get,
	output logic                  o_btn,
	output logic                  o_set,
	output logic                  o_off_set,
	output logic                  o_mode,
	output logic                  o_auto
);

	logic                 w_b_tick;

	// RX → FIFO_RX
	logic [BIT_WIDTH-1:0] w_rx_data;
	logic                 w_rx_done;

	// FIFO_RX → DECODER / FIFO_TX
	logic [BIT_WIDTH-1:0] w_rx_pop_data;
	logic                 w_rx_pop;
	logic                 w_rx_full;
	logic                 w_rx_empty;
	logic                 w_rx_valid;

	// FIFO_TX → TX
	logic [BIT_WIDTH-1:0] w_tx_pop_data;
	logic                 w_tx_full;
	logic                 w_tx_empty;
	logic                 w_tx_busy;
	logic                 w_tx_start;

	// FIFO_RX 에 데이터가 있고 FIFO_TX 에 자리가 있을 때만 한 바이트 꺼냄
	// → 같은 바이트를 디코더와 FIFO_TX 가 동시에 한 번씩 받음
	assign w_rx_valid = ~w_rx_empty & ~w_tx_full;

	// uart_tx 가 쉬고 있고 FIFO_TX 에 데이터가 있을 때: 전송 시작 + FIFO_TX pop 을 같은 클럭에
	assign w_tx_start = ~w_tx_empty & ~w_tx_busy;


	b_tick_gen #(
		.TICK_FRQ(TICK_FRQ)
	) U_TICK_GEN (
		.clk   (i_clk),
		.rst   (i_rst),
		.b_tick(w_b_tick)
	);


	uart_rx U_UART_RX (
		.clk    (i_clk),
		.rst    (i_rst),
		.b_tick (w_b_tick),
		.rx     (i_rx),
		.rx_data(w_rx_data),
		.rx_done(w_rx_done)
	);


	fifo #(
		.DEPTH    (RX_DEPTH),
		.BIT_WIDTH(BIT_WIDTH)
	) U_FIFO_RX (
		.i_clk    (i_clk),
		.i_reset  (i_rst),
		.push     (w_rx_done),
		.pop      (w_rx_pop),         // 디코더가 받았다고 알려주면 꺼냄
		.push_data(w_rx_data),
		.pop_data (w_rx_pop_data),
		.full     (w_rx_full),
		.empty    (w_rx_empty)
	);


	UART_ASCII_DECODER #(
		.BIT_WIDTH(BIT_WIDTH)
	) U_ASCII_DECODER (
		.i_ascii (w_rx_pop_data),
		.i_enable(w_rx_valid),
		.o_pop   (w_rx_pop),
		.*                            // i_clk, i_rst, o_error ~ o_auto
	);


	fifo #(
		.DEPTH    (TX_DEPTH),
		.BIT_WIDTH(BIT_WIDTH)
	) U_FIFO_TX (
		.i_clk    (i_clk),
		.i_reset  (i_rst),
		.push     (w_rx_pop),         // FIFO_RX 에서 꺼낸 바이트를 그대로 넣음
		.pop      (w_tx_start),
		.push_data(w_rx_pop_data),
		.pop_data (w_tx_pop_data),
		.full     (w_tx_full),
		.empty    (w_tx_empty)
	);


	uart_tx U_UART_TX (
		.clk     (i_clk),
		.rst     (i_rst),
		.tx_start(w_tx_start),
		.tx_data (w_tx_pop_data),
		.b_tick  (w_b_tick),
		.tx      (o_tx),
		.tx_busy (w_tx_busy)
	);

endmodule
