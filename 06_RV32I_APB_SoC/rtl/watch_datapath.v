`timescale 1ns / 1ps

module watch_datapath #(
    parameter MSEC_BIT_WIDTH = 7,
    parameter SEC_BIT_WIDTH  = 6,
    parameter MIN_BIT_WIDTH  = 6,
    parameter HOUR_BIT_WIDTH = 5
) (
    input                       PCLK,
    input                       PRESET_n,
    input                       i_tick,
    output [MSEC_BIT_WIDTH-1:0] o_wt_msec,
    output [ SEC_BIT_WIDTH-1:0] o_wt_sec,
    output [ MIN_BIT_WIDTH-1:0] o_wt_min,
    output [HOUR_BIT_WIDTH-1:0] o_wt_hour,
	output 						msec_tick
);

    wire w_tick_sec, w_tick_min, w_tick_hour;

	assign msec_tick = w_tick_sec;

    watch_tick_counter #(
        .TIMES(100),
        .BIT_WIDTH(MSEC_BIT_WIDTH),
        .INIT(0)
    ) U_MSEC_COUNTER (
        .PCLK  (PCLK),
        .PRESET_n  (PRESET_n),
        .i_tick (i_tick),
        .o_count(o_wt_msec),
        .o_tick (w_tick_sec)
    );

    watch_tick_counter #(
        .TIMES(60),
        .BIT_WIDTH(SEC_BIT_WIDTH),
        .INIT(0)
    ) U_SEC_COUNTER (
        .PCLK  (PCLK),
        .PRESET_n  (PRESET_n),
        .i_tick (w_tick_sec),
        .o_count(o_wt_sec),
        .o_tick (w_tick_min)
    );

    watch_tick_counter #(
        .TIMES(60),
        .BIT_WIDTH(MIN_BIT_WIDTH),
        .INIT(0)
    ) U_MIN_COUNTER (
        .PCLK  (PCLK),
        .PRESET_n  (PRESET_n),
        .i_tick (w_tick_min),
        .o_count(o_wt_min),
        .o_tick (w_tick_hour)
    );

    watch_tick_counter #(
        .TIMES(24),
        .BIT_WIDTH(HOUR_BIT_WIDTH),
        .INIT(12)
    ) U_HOUR_COUNTER (
        .PCLK  (PCLK),
        .PRESET_n  (PRESET_n),
        .i_tick (w_tick_hour),
        .o_count(o_wt_hour),
        .o_tick ()
    );

endmodule


module watch_tick_counter #(
    parameter TIMES = 100,
    BIT_WIDTH = 7,
    INIT = 0
) (
    input                  PCLK,
    input                  PRESET_n,
    input                  i_tick,
    output [BIT_WIDTH-1:0] o_count,
    output reg             o_tick
);

    reg [$clog2(TIMES)-1:0] counter_reg;

    assign o_count = counter_reg;

    always @(posedge PCLK, negedge PRESET_n) begin
        if (!PRESET_n) begin
            counter_reg <= INIT;
            o_tick <= 1'b0;
        end else begin
            if (i_tick) begin
                if (counter_reg == TIMES - 1) begin
                    counter_reg <= 0;
                    o_tick <= 1'b1;
                end else begin
                    counter_reg <= counter_reg + 1;
                    o_tick <= 1'b0;
                end
            end else begin
                o_tick <= 1'b0;
            end
        end
    end

endmodule
