`timescale 1ns/1ps

module delay_line #(
    parameter int W   = 1,
    parameter int LAT = 1
)(
    input  logic         clk,
    input  logic         rst,
    input  logic [W-1:0] din,
    output logic [W-1:0] dout
);
    logic [W-1:0] pipe [0:LAT];
    integer i;
    always_ff @(posedge clk) begin
        if (rst) begin
            for (i = 0; i <= LAT; i = i + 1)
                pipe[i] <= '0;
        end else begin
            pipe[0] <= din;
            for (i = 1; i <= LAT; i = i + 1)
                pipe[i] <= pipe[i-1];
        end
    end
    assign dout = pipe[LAT];
endmodule
