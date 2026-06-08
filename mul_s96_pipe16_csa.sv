`timescale 1ns/1ps

module mul9x9_logic_pipe2 (
    input  logic               clk,
    input  logic               rst,
    input  logic signed [8:0]  a,
    input  logic signed [8:0]  b,
    output logic signed [17:0] p
);
    // ------------------------------------------------------------------------
    // Extra local input register
    // ------------------------------------------------------------------------

    logic signed [8:0] a_r;
    logic signed [8:0] b_r;

    logic [4:0]        b_lo;
    logic signed [3:0] b_hi;

    logic signed [13:0] p_lo_r;   // 9x5 -> 14 bits
    logic signed [12:0] p_hi_r;   // 9x4 -> 13 bits

    (* multstyle = "logic" *) logic signed [13:0] p_lo_w;
    (* multstyle = "logic" *) logic signed [12:0] p_hi_w;

    // Stage A0: local input register.
    always_ff @(posedge clk) begin
        if (rst) begin
            a_r <= '0;
            b_r <= '0;
        end else begin
            a_r <= a;
            b_r <= b;
        end
    end

    always_comb begin
        b_lo   = b_r[4:0];
        b_hi   = b_r[8:5];

        p_lo_w = a_r * $signed({1'b0, b_lo});
        p_hi_w = a_r * b_hi;
    end

    // Stage A1: register smaller partial products.
    always_ff @(posedge clk) begin
        if (rst) begin
            p_lo_r <= '0;
            p_hi_r <= '0;
        end else begin
            p_lo_r <= p_lo_w;
            p_hi_r <= p_hi_w;
        end
    end

    // Stage A2: combine into final signed 18-bit product.
    always_ff @(posedge clk) begin
        if (rst) begin
            p <= '0;
        end else begin
            p <= $signed({{4{p_lo_r[13]}}, p_lo_r}) +
                 ($signed({{5{p_hi_r[12]}}, p_hi_r}) <<< 5);
        end
    end

endmodule


module mul_s96_pipe16_csa #(
    parameter int W      = 96,
    parameter int LIMB_W = 16
)(
    input  logic                  clk,
    input  logic                  rst,
    input  logic                  valid_in,
    input  logic signed [W-1:0]   a,
    input  logic signed [W-1:0]   b,
    output logic                  valid_out,
    output logic signed [2*W-1:0] p
);

    localparam int P     = 2*W;
    localparam int LIMB8 = 8;
    localparam int N     = 12;
    localparam int PP_W  = 18;

    function automatic logic signed [8:0] get_limb8 (
        input logic signed [W-1:0] x,
        input int idx
    );
        begin
            if (idx == N-1)
                get_limb8 = {x[W-1], x[idx*LIMB8 +: LIMB8]};
            else
                get_limb8 = {1'b0, x[idx*LIMB8 +: LIMB8]};
        end
    endfunction

    function automatic logic [P-1:0] expand_pp8 (
        input logic signed [PP_W-1:0] pp_small,
        input int ii,
        input int jj
    );
        logic signed [P-1:0] pp_ext;
        begin
            pp_ext     = {{(P-PP_W){pp_small[PP_W-1]}}, pp_small};
            expand_pp8 = pp_ext << (LIMB8*(ii+jj));
        end
    endfunction

    function automatic logic [P-1:0] csa_sum (
        input logic [P-1:0] x,
        input logic [P-1:0] y,
        input logic [P-1:0] z
    );
        begin
            csa_sum = x ^ y ^ z;
        end
    endfunction

    function automatic logic [P-1:0] csa_carry (
        input logic [P-1:0] x,
        input logic [P-1:0] y,
        input logic [P-1:0] z
    );
        begin
            csa_carry = ((x & y) | (x & z) | (y & z)) << 1;
        end
    endfunction

    // ------------------------------------------------------------------------
    // Deeply-pipelined Stage 0:
    //   0a: register 8-bit limbs
    //   0b: register compact 9x9 partial products
    //   0c: register expanded/shifted 192-bit partial products into s0
    // ------------------------------------------------------------------------
    logic signed [8:0]  alimb_r [0:N-1];
    logic signed [8:0]  blimb_r [0:N-1];

    logic signed [17:0] pp_small_w [0:143];
    logic signed [17:0] pp_small_r [0:143];

    logic [P-1:0] s0  [0:143];
    logic [P-1:0] s1  [0:95];
    logic [P-1:0] s2  [0:63];
    logic [P-1:0] s3  [0:42];
    logic [P-1:0] s4  [0:28];
    logic [P-1:0] s5  [0:19];
    logic [P-1:0] s6  [0:13];
    logic [P-1:0] s7  [0:9];
    logic [P-1:0] s8  [0:6];
    logic [P-1:0] s9  [0:4];
    logic [P-1:0] s10 [0:3];
    logic [P-1:0] s11 [0:2];
    logic [P-1:0] s12 [0:1];

    logic v_limb;
    logic v_limb_d1;
    logic v_limb_d2;
    logic v_limb_d3;
    logic v_pp;
    logic v0;
    logic v1,v2,v3,v4,v5,v6,v7,v8,v9,v10,v11,v12;

    genvar gi, gj;
    generate
        for (gi = 0; gi < N; gi = gi + 1) begin : GEN_I
            for (gj = 0; gj < N; gj = gj + 1) begin : GEN_J
                localparam int K = N*gi + gj;

                mul9x9_logic_pipe2 u_mul9 (
                    .clk(clk),
                    .rst(rst),
                    .a(alimb_r[gi]),
                    .b(blimb_r[gj]),
                    .p(pp_small_w[K])
                );
            end
        end
    endgenerate

    // Stage 0a: register limbs.
    always_ff @(posedge clk) begin
        if (rst) begin
            v_limb <= 1'b0;
            for (int i = 0; i < N; i = i + 1) begin
                alimb_r[i] <= '0;
                blimb_r[i] <= '0;
            end
        end else begin
            v_limb <= valid_in;
            for (int i = 0; i < N; i = i + 1) begin
                alimb_r[i] <= get_limb8(a, i);
                blimb_r[i] <= get_limb8(b, i);
            end
        end
    end

    // Stage 0b: register compact 9x9 partial products.
    // mul9x9_logic_pipe2 has 3 internal registered stages after adding local input register.
    // Therefore pp_small_w is valid 3 cycles after v_limb.
    always_ff @(posedge clk) begin
        if (rst) begin
            v_limb_d1 <= 1'b0;
            v_limb_d2 <= 1'b0;
            v_limb_d3 <= 1'b0;
            v_pp      <= 1'b0;
            for (int k = 0; k < 144; k = k + 1)
                pp_small_r[k] <= '0;
        end else begin
            v_limb_d1 <= v_limb;
            v_limb_d2 <= v_limb_d1;
            v_limb_d3 <= v_limb_d2;
            v_pp      <= v_limb_d3;

            for (int k = 0; k < 144; k = k + 1)
                pp_small_r[k] <= pp_small_w[k];
        end
    end

    // Stage 0c: register expanded/shifted partial products.
    always_ff @(posedge clk) begin
        if (rst) begin
            v0 <= 1'b0;
            for (int k = 0; k < 144; k = k + 1)
                s0[k] <= '0;
        end else begin
            v0 <= v_pp;
            for (int ii = 0; ii < N; ii = ii + 1) begin
                for (int jj = 0; jj < N; jj = jj + 1) begin
                    s0[N*ii + jj] <= expand_pp8(pp_small_r[N*ii + jj], ii, jj);
                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v1 <= 1'b0;
            for (int k = 0; k < 96; k = k + 1) s1[k] <= '0;
        end else begin
            v1 <= v0;
            for (int k = 0; k < 48; k = k + 1) begin
                s1[2*k]   <= csa_sum(s0[3*k], s0[3*k+1], s0[3*k+2]);
                s1[2*k+1] <= csa_carry(s0[3*k], s0[3*k+1], s0[3*k+2]);
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v2 <= 1'b0;
            for (int k = 0; k < 64; k = k + 1) s2[k] <= '0;
        end else begin
            v2 <= v1;
            for (int k = 0; k < 32; k = k + 1) begin
                s2[2*k]   <= csa_sum(s1[3*k], s1[3*k+1], s1[3*k+2]);
                s2[2*k+1] <= csa_carry(s1[3*k], s1[3*k+1], s1[3*k+2]);
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v3 <= 1'b0;
            for (int k = 0; k < 43; k = k + 1) s3[k] <= '0;
        end else begin
            v3 <= v2;
            for (int k = 0; k < 21; k = k + 1) begin
                s3[2*k]   <= csa_sum(s2[3*k], s2[3*k+1], s2[3*k+2]);
                s3[2*k+1] <= csa_carry(s2[3*k], s2[3*k+1], s2[3*k+2]);
            end
            s3[42] <= s2[63];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v4 <= 1'b0;
            for (int k = 0; k < 29; k = k + 1) s4[k] <= '0;
        end else begin
            v4 <= v3;
            for (int k = 0; k < 14; k = k + 1) begin
                s4[2*k]   <= csa_sum(s3[3*k], s3[3*k+1], s3[3*k+2]);
                s4[2*k+1] <= csa_carry(s3[3*k], s3[3*k+1], s3[3*k+2]);
            end
            s4[28] <= s3[42];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v5 <= 1'b0;
            for (int k = 0; k < 20; k = k + 1) s5[k] <= '0;
        end else begin
            v5 <= v4;
            for (int k = 0; k < 9; k = k + 1) begin
                s5[2*k]   <= csa_sum(s4[3*k], s4[3*k+1], s4[3*k+2]);
                s5[2*k+1] <= csa_carry(s4[3*k], s4[3*k+1], s4[3*k+2]);
            end
            s5[18] <= s4[27];
            s5[19] <= s4[28];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v6 <= 1'b0;
            for (int k = 0; k < 14; k = k + 1) s6[k] <= '0;
        end else begin
            v6 <= v5;
            for (int k = 0; k < 6; k = k + 1) begin
                s6[2*k]   <= csa_sum(s5[3*k], s5[3*k+1], s5[3*k+2]);
                s6[2*k+1] <= csa_carry(s5[3*k], s5[3*k+1], s5[3*k+2]);
            end
            s6[12] <= s5[18];
            s6[13] <= s5[19];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v7 <= 1'b0;
            for (int k = 0; k < 10; k = k + 1) s7[k] <= '0;
        end else begin
            v7 <= v6;
            for (int k = 0; k < 4; k = k + 1) begin
                s7[2*k]   <= csa_sum(s6[3*k], s6[3*k+1], s6[3*k+2]);
                s7[2*k+1] <= csa_carry(s6[3*k], s6[3*k+1], s6[3*k+2]);
            end
            s7[8] <= s6[12];
            s7[9] <= s6[13];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v8 <= 1'b0;
            for (int k = 0; k < 7; k = k + 1) s8[k] <= '0;
        end else begin
            v8 <= v7;
            for (int k = 0; k < 3; k = k + 1) begin
                s8[2*k]   <= csa_sum(s7[3*k], s7[3*k+1], s7[3*k+2]);
                s8[2*k+1] <= csa_carry(s7[3*k], s7[3*k+1], s7[3*k+2]);
            end
            s8[6] <= s7[9];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v9 <= 1'b0;
            for (int k = 0; k < 5; k = k + 1) s9[k] <= '0;
        end else begin
            v9 <= v8;
            for (int k = 0; k < 2; k = k + 1) begin
                s9[2*k]   <= csa_sum(s8[3*k], s8[3*k+1], s8[3*k+2]);
                s9[2*k+1] <= csa_carry(s8[3*k], s8[3*k+1], s8[3*k+2]);
            end
            s9[4] <= s8[6];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v10 <= 1'b0;
            for (int k = 0; k < 4; k = k + 1) s10[k] <= '0;
        end else begin
            v10 <= v9;
            s10[0] <= csa_sum(s9[0], s9[1], s9[2]);
            s10[1] <= csa_carry(s9[0], s9[1], s9[2]);
            s10[2] <= s9[3];
            s10[3] <= s9[4];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v11 <= 1'b0;
            for (int k = 0; k < 3; k = k + 1) s11[k] <= '0;
        end else begin
            v11 <= v10;
            s11[0] <= csa_sum(s10[0], s10[1], s10[2]);
            s11[1] <= csa_carry(s10[0], s10[1], s10[2]);
            s11[2] <= s10[3];
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            v12    <= 1'b0;
            s12[0] <= '0;
            s12[1] <= '0;
        end else begin
            v12    <= v11;
            s12[0] <= csa_sum(s11[0], s11[1], s11[2]);
            s12[1] <= csa_carry(s11[0], s11[1], s11[2]);
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            valid_out <= 1'b0;
            p         <= '0;
        end else begin
            valid_out <= v12;
            p         <= $signed(s12[0]) + $signed(s12[1]);
        end
    end

endmodule
