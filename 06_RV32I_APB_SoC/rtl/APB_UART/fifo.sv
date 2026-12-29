`timescale 1ns / 1ps

module fifo #(
    parameter DEPTH       = 32,
    parameter A_BIT_WIDTH = $clog2(DEPTH),
    parameter D_BIT_WIDTH = 8
) (
    input  logic                   clk,
    input  logic                   rst,
    input  logic                   push,
    input  logic                   pop,
    input  logic [D_BIT_WIDTH-1:0] push_data,
    output logic [D_BIT_WIDTH-1:0] pop_data,
    output logic                   full,
    output logic                   empty
);

    logic [A_BIT_WIDTH-1:0] w_wptr, w_rptr;

    register_file_uart #(
        .DEPTH(DEPTH),
        .D_BIT_WIDTH(D_BIT_WIDTH)
    ) U_REGISTER (
        .clk  (clk),
        .we   (~full & push),
        .wdata(push_data),
        .waddr(w_wptr),
        .raddr(w_rptr),
        .rdata(pop_data)
    );

   control_unit_uart #(
        .DEPTH(DEPTH)
    ) U_CONTROL_UNIT_UART (
        .clk  (clk),
        .rst  (rst),
        .push (push),
        .pop  (pop),
        .wptr (w_wptr),
        .rptr (w_rptr),
        .full (full),
        .empty(empty)
    );

endmodule


module register_file_uart #(
    parameter DEPTH       = 4,
    parameter A_BIT_WIDTH = $clog2(DEPTH),
    parameter D_BIT_WIDTH = 8
) (
    input  logic                   clk,
    input  logic                   we,
    input  logic [D_BIT_WIDTH-1:0] wdata,
    input  logic [A_BIT_WIDTH-1:0] waddr,
    input  logic [A_BIT_WIDTH-1:0] raddr,
    output logic [D_BIT_WIDTH-1:0] rdata
);

    logic [D_BIT_WIDTH-1:0] mem[0:DEPTH-1];

    // write SL
    always_ff @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
    end

    // read CL
    assign rdata = mem[raddr];

endmodule


module control_unit_uart #(
    parameter DEPTH       = 4,
    parameter A_BIT_WIDTH = $clog2(DEPTH)
) (
    input  logic                   clk,
    input  logic                   rst,
    input  logic                   push,
    input  logic                   pop,
    output logic [A_BIT_WIDTH-1:0] wptr,
    output logic [A_BIT_WIDTH-1:0] rptr,
    output logic                   full,
    output logic                   empty
);

    logic full_reg, full_next, empty_reg, empty_next;
    logic [A_BIT_WIDTH-1:0] wptr_reg, wptr_next, rptr_reg, rptr_next;

    assign wptr  = wptr_reg;
    assign rptr  = rptr_reg;
    assign full  = full_reg;
    assign empty = empty_reg;

    always_ff @(posedge clk, posedge rst) begin
        if (rst) begin
            wptr_reg  <= 0;
            rptr_reg  <= 0;
            full_reg  <= 1'b0;
            empty_reg <= 1'b1;
        end else begin
            wptr_reg  <= wptr_next;
            rptr_reg  <= rptr_next;
            full_reg  <= full_next;
            empty_reg <= empty_next;
        end
    end

    always_comb begin
        wptr_next  = wptr_reg;
        rptr_next  = rptr_reg;
        full_next  = full_reg;
        empty_next = empty_reg;

        case ({push, pop})
            2'b10: begin  // push only
                if (!full_reg) begin
                    empty_next = 1'b0;
                    wptr_next  = wptr_reg + 1;
                    if (wptr_next == rptr_reg) full_next = 1'b1;
                end
            end

            2'b01: begin  // pop only
                if (!empty_reg) begin
                    full_next = 1'b0;
                    rptr_next = rptr_reg + 1;
                    if (rptr_next == wptr_reg) empty_next = 1'b1;
                end
            end

            2'b11: begin  // push & pop
                if (full_reg) begin          // pop only 처리
                    rptr_next = rptr_reg + 1;
                    full_next = 1'b0;
                end else if (empty_reg) begin  // push only 처리
                    wptr_next  = wptr_reg + 1;
                    empty_next = 1'b0;
                end else begin
                    wptr_next = wptr_reg + 1;
                    rptr_next = rptr_reg + 1;
                end
            end

            default: ;  // 2'b00
        endcase
    end

endmodule