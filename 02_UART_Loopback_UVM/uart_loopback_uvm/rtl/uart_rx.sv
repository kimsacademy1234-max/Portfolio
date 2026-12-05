
// 설계한 tx의 시뮬레이션은 리시버를 만들었고, 설계한 rx의 시뮬레이션은 sender 만듬
`timescale 1ns / 1ps

module uart_rx (
    input        clk,
    input        rst,
    input        b_tick,
    input        rx,
    output [7:0] rx_data,
    output       rx_done
);
  /*localparam [1:0] IDLE = 2'b00, START = 2'b01, DATA = 2'b10, STOP = 2'b11;
    reg [1:0] c_state, n_state;*/






typedef enum logic [2:0] {
IDLE 	=3'd1, 
START 	=3'd2, 
DATA 	=3'd3, 
STOP 	=3'd4} state_t;
state_t c_state, n_state;



    reg [3:0] b_tick_cnt, b_tick_cnt_next;
    reg [2:0] bit_cnt, bit_cnt_next;
    reg [7:0] data_reg, data_next;

    reg rx_done_reg, rx_done_next;


    assign rx_done = rx_done_reg;
    assign rx_data = data_reg;
  
     
    // 상태 업데이트
    always @(posedge clk, posedge rst) begin
        if (rst) begin
            c_state     <= IDLE;
            b_tick_cnt  <= 4'h0;
            bit_cnt     <= 3'b000;
            data_reg    <= 8'h00;
            rx_done_reg <= 1'b0;
        end else begin
            c_state     <= n_state;
            b_tick_cnt  <= b_tick_cnt_next;
            bit_cnt     <= bit_cnt_next;
            data_reg    <= data_next;
            rx_done_reg <= rx_done_next;
        end
    end

    // next, output
    always @(*) begin
        //초기값 설정
        n_state         = c_state;
        b_tick_cnt_next = b_tick_cnt;
        bit_cnt_next    = bit_cnt;
        data_next       = data_reg;
        rx_done_next    = rx_done_reg;
        case (c_state)
            IDLE: begin
                b_tick_cnt_next   = 0;
                rx_done_next = 1'b0;
                if (b_tick) begin // 이중 if 안써도 되긴 함. 먹서를 쓸 거냐 게이트를 쓸 거냐의 차이. 여기서는 아주 쪼오금의 차이가 있음. 
                    if (!rx) begin
                        n_state = START;
                    end
                end
            end
            START: begin
               if(!rx)begin
                 if (b_tick) begin
                    
                    if (b_tick_cnt == 7 ) begin
                        b_tick_cnt_next = 0;
                        bit_cnt_next    = 0;
                        data_next       = 8'h00;
                        n_state         = DATA;
                    end 

                    else begin
                        b_tick_cnt_next = b_tick_cnt + 1;
                    end

               end
               end
               else begin
                        b_tick_cnt_next = 0;
                        bit_cnt_next    = 0;
                        data_next       = 8'h00;
                        n_state         = IDLE;

               end

            end
            
            /*   if (b_tick) begin
                    if (b_tick_cnt == 7) begin
                        b_tick_cnt_next = 0;
                        bit_cnt_next    = 0;
                        data_next       = 8'h00;
                        n_state         = DATA;
                    end else begin
                        b_tick_cnt_next = b_tick_cnt + 1;
                    end
                end
            end*/
            DATA: begin
                    if (b_tick) begin
                        
                        if (b_tick_cnt == 15) begin
                            b_tick_cnt_next = 0;
                            data_next = {rx, data_reg[7:1]};
                            
                            if (bit_cnt == 7) begin
                                n_state = STOP;
                            end 

                            else begin
                                // DATA state
                                bit_cnt_next = bit_cnt + 1;
                            end
         
                        end
                    
                        else begin
                            b_tick_cnt_next = b_tick_cnt + 1;
                        end
                    
                    end
               end

            
            STOP: begin
                if (b_tick) begin
                    if (b_tick_cnt == 15) begin
                        rx_done_next = 1'b1;
                        n_state = IDLE;
                    end else begin
                        b_tick_cnt_next = b_tick_cnt + 1;
                    end
                end
            end
        endcase
    end



endmodule

