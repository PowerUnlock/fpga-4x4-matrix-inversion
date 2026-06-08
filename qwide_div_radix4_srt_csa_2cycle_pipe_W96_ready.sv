`timescale 1ns/1ps


module qwide_div_radix4_srt_csa_2cycle_pipe #(
    parameter int W     = 96,
    parameter int OUT_W = 96,
    parameter int FRAC  = 32
)(
    input  logic                       clk,
    input  logic                       rst,

    input  logic                       valid_in,
    input  logic signed [W-1:0]        num,
    input  logic signed [W-1:0]        den,

    output logic                       valid_out,
    output logic signed [OUT_W-1:0]    quo_q32,
    output logic                       div_by_zero
);

    localparam int NQ = W + FRAC;

    // ------------------------------------------------------------
    // Pipeline arrays
    // ------------------------------------------------------------

    logic valid_pipe [0:NQ];
    logic dbz_pipe   [0:NQ];
    logic sign_pipe  [0:NQ];

    logic [W-1:0]  den_pipe [0:NQ];
    logic [NQ-1:0] num_pipe [0:NQ];

    logic [W:0]    rem_pipe [0:NQ];
    logic [NQ-1:0] quo_pipe [0:NQ];

    // ------------------------------------------------------------
    // Absolute value
    // ------------------------------------------------------------

    function automatic logic [W-1:0] abs_w(input logic signed [W-1:0] x);
        begin
            if (x[W-1])
                abs_w = (~x) + {{(W-1){1'b0}}, 1'b1};
            else
                abs_w = x;
        end
    endfunction

    // ------------------------------------------------------------
    // Saturate quotient magnitude to signed OUT_W-bit result
    // ------------------------------------------------------------

    function automatic logic signed [OUT_W-1:0] sat_mag_to_signed(
        input logic [NQ-1:0] mag,
        input logic          sign
    );
        logic [NQ-1:0]    max_pos_mag;
        logic [NQ-1:0]    max_neg_mag;
        logic [OUT_W-1:0] mag_out;
        begin
            max_pos_mag = {{(NQ-OUT_W){1'b0}}, {1'b0, {(OUT_W-1){1'b1}}}};
            max_neg_mag = {{(NQ-OUT_W){1'b0}}, {1'b1, {(OUT_W-1){1'b0}}}};

            if (!sign) begin
                if (mag > max_pos_mag)
                    sat_mag_to_signed = {1'b0, {(OUT_W-1){1'b1}}};
                else
                    sat_mag_to_signed = $signed(mag[OUT_W-1:0]);
            end else begin
                if (mag >= max_neg_mag) begin
                    sat_mag_to_signed = {1'b1, {(OUT_W-1){1'b0}}};
                end else begin
                    mag_out = mag[OUT_W-1:0];
                    sat_mag_to_signed = -$signed(mag_out);
                end
            end
        end
    endfunction

    // ------------------------------------------------------------
    // Stage 0: capture input
    // ------------------------------------------------------------

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            valid_pipe[0] <= 1'b0;
            dbz_pipe[0]   <= 1'b0;
            sign_pipe[0]  <= 1'b0;
            den_pipe[0]   <= '0;
            num_pipe[0]   <= '0;
            rem_pipe[0]   <= '0;
            quo_pipe[0]   <= '0;
        end else begin
            valid_pipe[0] <= valid_in;
            dbz_pipe[0]   <= valid_in && (den == '0);
            sign_pipe[0]  <= num[W-1] ^ den[W-1];

            den_pipe[0]   <= abs_w(den);
            num_pipe[0]   <= {abs_w(num), {FRAC{1'b0}}};

            rem_pipe[0]   <= '0;
            quo_pipe[0]   <= '0;
        end
    end

    // ------------------------------------------------------------
    // Radix-2 restoring long-division pipeline
    // One quotient bit per stage
    // ------------------------------------------------------------

    genvar gi;
    generate
        for (gi = 1; gi <= NQ; gi = gi + 1) begin : GEN_DIV_STAGE

            logic [W:0] rem_trial;
            logic [W:0] den_ext;
            logic       qbit;

            always_comb begin
                rem_trial = {rem_pipe[gi-1][W-1:0], num_pipe[gi-1][NQ-1]};
                den_ext   = {1'b0, den_pipe[gi-1]};
                qbit      = (rem_trial >= den_ext);
            end

            always_ff @(posedge clk or posedge rst) begin
                if (rst) begin
                    valid_pipe[gi] <= 1'b0;
                    dbz_pipe[gi]   <= 1'b0;
                    sign_pipe[gi]  <= 1'b0;
                    den_pipe[gi]   <= '0;
                    num_pipe[gi]   <= '0;
                    rem_pipe[gi]   <= '0;
                    quo_pipe[gi]   <= '0;
                end else begin
                    valid_pipe[gi] <= valid_pipe[gi-1];
                    dbz_pipe[gi]   <= dbz_pipe[gi-1];
                    sign_pipe[gi]  <= sign_pipe[gi-1];

                    den_pipe[gi]   <= den_pipe[gi-1];
                    num_pipe[gi]   <= {num_pipe[gi-1][NQ-2:0], 1'b0};

                    if (qbit) begin
                        rem_pipe[gi] <= rem_trial - den_ext;
                        quo_pipe[gi] <= {quo_pipe[gi-1][NQ-2:0], 1'b1};
                    end else begin
                        rem_pipe[gi] <= rem_trial;
                        quo_pipe[gi] <= {quo_pipe[gi-1][NQ-2:0], 1'b0};
                    end
                end
            end
        end
    endgenerate

    // ------------------------------------------------------------
    // Registered final output
    // ------------------------------------------------------------

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            valid_out   <= 1'b0;
            div_by_zero <= 1'b0;
            quo_q32     <= '0;
        end else begin
            valid_out   <= valid_pipe[NQ];
            div_by_zero <= dbz_pipe[NQ];

            if (dbz_pipe[NQ]) begin
                if (sign_pipe[NQ])
                    quo_q32 <= {1'b1, {(OUT_W-1){1'b0}}};
                else
                    quo_q32 <= {1'b0, {(OUT_W-1){1'b1}}};
            end else begin
                quo_q32 <= sat_mag_to_signed(quo_pipe[NQ], sign_pipe[NQ]);
            end
        end
    end

endmodule
