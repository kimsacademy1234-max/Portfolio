`timescale 1ns / 1ps

module uart_tx (
    input        clk,
    input        rst,
    input        tx_start,
    input  [7:0] tx_data,
    input        b_tick,
    output       tx,
    output       tx_busy
);

/*    localparam [1:0] IDLE = 0, START = 1, DATA = 2, STOP = 3;
    reg [1:0] c_state, n_state;*/

typedef enum logic [2:0] {
IDLE 	=3'd1, 
START 	=3'd2, 
DATA 	=3'd3, 
STOP 	=3'd4}
state_t;
state_t c_state, n_state;



    reg tx_reg, tx_next;
    reg tx_busy_reg, tx_busy_next;
    reg [2:0] bit_count_reg, bit_count_next;
    reg [3:0] b_tick_cnt_reg, b_tick_cnt_next;
    reg [7:0] data_reg, data_next;

    //output
    assign tx = tx_reg;
    assign tx_busy = tx_busy_reg;

    // state SL
    always_ff@(posedge clk, posedge rst) begin
        if (rst) begin
            c_state        <= IDLE;
            bit_count_reg  <= 3'b0;
            b_tick_cnt_reg <= 4'b0;
            data_reg       <= 8'h00;
            tx_reg         <= 1'b1;
            tx_busy_reg    <= 1'b0;  // no busy
        end else begin
            c_state        <= n_state;
            bit_count_reg  <= bit_count_next;
            b_tick_cnt_reg <= b_tick_cnt_next;
            data_reg       <= data_next;
            tx_reg         <= tx_next;
            tx_busy_reg    <= tx_busy_next;
        end
    end

    // next , output
    always_comb begin
        n_state         = c_state;
        bit_count_next  = bit_count_reg;
        b_tick_cnt_next = b_tick_cnt_reg;
        data_next       = data_reg;
        tx_next         = tx_reg;
        tx_busy_next    = tx_busy_reg;
        case (c_state)
            IDLE: begin
                tx_next = 1'b1;
                tx_busy_next = 1'b0;
                if (tx_start) begin
                    tx_busy_next    = 1'b1;  // (fix) START 에서 올리면 1클럭 늦어 FIFO 가 한 번 더 pop 됨
                    bit_count_next  = 3'b0;
                    b_tick_cnt_next = 0;
                	tx_next = 1'b0;
                    data_next       = tx_data;
                    n_state         = START;
                end
            end
            START: begin
                tx_busy_next = 1'b1;
                if (b_tick) begin
                    if (b_tick_cnt_reg == 15) begin
                        b_tick_cnt_next = 0;
                        n_state = DATA;
                    end else begin
                        b_tick_cnt_next = b_tick_cnt_reg + 1;
                    end
                end
            end
            DATA: begin
                tx_next = data_reg[0];
                if (b_tick) begin
                    if (b_tick_cnt_reg == 15) begin
                        b_tick_cnt_next = 0;
                        if (bit_count_reg == 7) begin
                            n_state = STOP;
                        end else begin
                            data_next = {1'b0, data_reg[7:1]};
                            bit_count_next = bit_count_reg + 1;
                        end
                    end else begin
                        b_tick_cnt_next = b_tick_cnt_reg + 1;
                    end
                end
            end
            STOP: begin
                tx_next = 1'b1;
                if (b_tick) begin
                    if (b_tick_cnt_reg == 15) begin
                        b_tick_cnt_next = 0;
                        n_state = IDLE;
                    end else begin
                        b_tick_cnt_next = b_tick_cnt_reg + 1;
                    end
                end
            end
        endcase
    end

endmodule
