`timescale 1ns/1ps

module qmul_s96_pipe16_q32 #(
    parameter int W = 96
)(
    input  logic                  clk,
    input  logic                  rst,
    input  logic                  valid_in,
    input  logic signed [W-1:0]   x,
    input  logic signed [W-1:0]   y,
    output logic                  valid_out,
    output logic signed [W-1:0]   q
);

    // ============================================================
    // Input register stage.
    // ============================================================
    logic                valid_in_r;
    logic signed [W-1:0] x_r;
    logic signed [W-1:0] y_r;

    always_ff @(posedge clk) begin
        if (rst) begin
            valid_in_r <= 1'b0;
            x_r        <= '0;
            y_r        <= '0;
        end else begin
            valid_in_r <= valid_in;
            x_r        <= x;
            y_r        <= y;
        end
    end

    logic                  mul_valid_out;
    logic signed [2*W-1:0] prod_full;

    mul_s96_pipe16_csa #(
        .W(W),
        .LIMB_W(16)
    ) u_mul (
        .clk       (clk),
        .rst       (rst),
        .valid_in  (valid_in_r),
        .a         (x_r),
        .b         (y_r),
        .valid_out (mul_valid_out),
        .p         (prod_full)
    );

    // ============================================================
    // Q32.32 product extraction.
    // prod_full is Q64.64 after multiplying two Q32.32 numbers.
    // Arithmetic shift right by 32 returns Q32.32.
    // ============================================================
    always_ff @(posedge clk) begin
        if (rst) begin
            valid_out <= 1'b0;
            q         <= '0;
        end else begin
            valid_out <= mul_valid_out;
            q         <= $signed(prod_full >>> 32);
        end
    end

endmodule
