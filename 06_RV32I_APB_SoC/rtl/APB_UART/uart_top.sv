`timescale 1ns / 1ps

module apb_uart(
    input  logic        PCLK,
    input  logic        PRESETn,
    //APB COMPLETER
    input  logic [31:0] PADDR,
    input  logic        PSEL,
    input  logic        PENABLE,
    input  logic        PWRITE,
    input  logic [31:0] PWDATA,
    output logic        PREADY,
    output logic [31:0] PRDATA,
    //uart
    input  logic        rx,
    output logic        tx
);


    logic        rst;
    logic        uart_sync_ff0, uart_sync_ff1;
    logic        w_b_tick;
    logic        rx_done, rx_pop,  rx_full, rx_empty;
    logic        tx_busy, tx_push, tx_full, tx_empty;
    logic [ 7:0] rx_data, rx_pop_data, tx_pop_data;
    logic [15:0] BRR;


    assign rst    = ~PRESETn;
    assign PREADY = PENABLE & PSEL;


    assign PRDATA = (PADDR[7:0] == 8'h00) ? {28'd0, rx_full, rx_empty, tx_full, tx_empty} :
                    (PADDR[7:0] == 8'h08) ? {24'd0, rx_pop_data} :
                    (PADDR[7:0] == 8'h0C) ? {16'd0, BRR} : 32'd0;

    assign tx_push = PREADY &  PWRITE & (PADDR[7:0] == 8'h04);
    assign rx_pop  = PREADY & ~PWRITE & (PADDR[7:0] == 8'h08);


    always_ff @(posedge PCLK) begin
        if(!PRESETn) begin
            uart_sync_ff0 <= 1'b1;
            uart_sync_ff1 <= 1'b1;
        end else begin
            uart_sync_ff0 <= rx;
            uart_sync_ff1 <= uart_sync_ff0;
        end
    end


    always_ff @(posedge PCLK) begin
        if(!PRESETn) begin
            BRR <= 16'd651;
        end else begin
            if(PREADY & PWRITE) begin
                case(PADDR[7:0])
                    8'h0C : BRR <= PWDATA[15:0];
                endcase
            end
        end
    end

    
    uart_rx U_UART_RX (
        .clk    (PCLK),
        .rst    (rst),
        .b_tick (w_b_tick),
        .rx     (uart_sync_ff1),
        .rx_data(rx_data),
        .rx_done(rx_done)
    );

    fifo U_FIFO_RX (
        .clk      (PCLK),
        .rst      (rst),
        .push_data(rx_data),
        .push     (rx_done),
        .pop      (rx_pop),
        .pop_data (rx_pop_data),
        .full     (rx_full),
        .empty    (rx_empty)
    );

 
    fifo U_FIFO_TX (
        .clk      (PCLK),
        .rst      (rst),
        .push_data(PWDATA[7:0]),
        .push     (tx_push),
        .pop      (~tx_busy),
        .pop_data (tx_pop_data),
        .full     (tx_full),
        .empty    (tx_empty)
    );

    uart_tx U_UART_TX (
        .clk     (PCLK),
        .rst     (rst),
        .tx_start(~tx_empty),
        .tx_data (tx_pop_data),
        .b_tick  (w_b_tick),
        .tx      (tx),
        .tx_busy (tx_busy)
    );

    baud_tick_gen U_BAUD_TICK_GEN (
        .clk   (PCLK),
        .rst   (rst),
        .brr   (BRR),
        .b_tick(w_b_tick)
    );

endmodule

module baud_tick_gen (
    input             clk,
    input             rst,
    input      [15:0] brr,       
    output reg        b_tick
);
    reg [15:0] counter_reg;

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            counter_reg <= 0;
            b_tick      <= 1'b0;
        end else begin
            counter_reg <= counter_reg + 1;

            if (counter_reg >= brr - 1) begin
                counter_reg <= 0;
                b_tick      <= 1'b1;
            end else begin
                b_tick <= 1'b0;
            end
        end
    end

endmodule