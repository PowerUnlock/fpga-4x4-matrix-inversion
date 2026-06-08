`timescale 1ns/1ps

module ldl4_ldl_closedform_core_wide_q3232 #(
    parameter int DIV_LAT      = 129,  
    parameter int TAG_W        = 10,
    parameter int WIDE         = 96,   
    parameter int QMUL_LAT     = 20
)(
    input  logic                 clk,
    input  logic                 rst,
    input  logic                 valid_in,
    input  logic [TAG_W-1:0]     tag_in,
    input  logic signed [1023:0] a_word,
    output logic                 valid_out,
    output logic [TAG_W-1:0]     tag_out,
    output logic signed [1023:0] inv_word,
    output logic                 error_out
);
    localparam logic signed [63:0] ONE_Q32_64 = 64'sh0000_0001_0000_0000;
    localparam int DIV_SIDE_LAT = DIV_LAT;  // align tag_div with divider output

    function automatic logic signed [WIDE-1:0] sext64(input logic signed [63:0] x);
        sext64 = {{(WIDE-64){x[63]}}, x};
    endfunction

    function automatic logic signed [63:0] get_elem64(input logic signed [1023:0] w, input int i, input int j);
        get_elem64 = w[64*(4*i+j) +: 64];
    endfunction

    function automatic logic signed [63:0] q_from_64prod(input logic signed [127:0] p);
        q_from_64prod = p >>> 32;
    endfunction

    function automatic logic is_small_w(input logic signed [WIDE-1:0] x);
        logic signed [WIDE-1:0] ax;
        begin
            ax = x[WIDE-1] ? -x : x;
            is_small_w = (ax < WIDE'(1024));
        end
    endfunction

    // ============================================================
    // Stage 0: unpack input word.
    // ============================================================
    logic v0_extract;
    logic [TAG_W-1:0] tag0_extract;

    logic signed [63:0] a00_raw_0,a01_raw_0,a02_raw_0,a03_raw_0;
    logic signed [63:0] a11_raw_0,a12_raw_0,a13_raw_0;
    logic signed [63:0] a22_raw_0,a23_raw_0,a33_raw_0;

    logic v0;
    logic [TAG_W-1:0] tag0;
    logic signed [WIDE-1:0] a00_0,a01_0,a02_0,a03_0,a11_0,a12_0,a13_0,a22_0,a23_0,a33_0;

    // Stage 0a: extract 64-bit fields only.
    always_ff @(posedge clk) begin
        if (rst) begin
            v0_extract   <= 1'b0;
            tag0_extract <= '0;

            a00_raw_0 <= '0; a01_raw_0 <= '0; a02_raw_0 <= '0; a03_raw_0 <= '0;
            a11_raw_0 <= '0; a12_raw_0 <= '0; a13_raw_0 <= '0;
            a22_raw_0 <= '0; a23_raw_0 <= '0; a33_raw_0 <= '0;
        end else begin
            v0_extract   <= valid_in;
            tag0_extract <= tag_in;

            a00_raw_0 <= get_elem64(a_word,0,0);
            a01_raw_0 <= get_elem64(a_word,0,1);
            a02_raw_0 <= get_elem64(a_word,0,2);
            a03_raw_0 <= get_elem64(a_word,0,3);
            a11_raw_0 <= get_elem64(a_word,1,1);
            a12_raw_0 <= get_elem64(a_word,1,2);
            a13_raw_0 <= get_elem64(a_word,1,3);
            a22_raw_0 <= get_elem64(a_word,2,2);
            a23_raw_0 <= get_elem64(a_word,2,3);
            a33_raw_0 <= get_elem64(a_word,3,3);
        end
    end

    // Stage 0b: sign-extend only.
    always_ff @(posedge clk) begin
        if (rst) begin
            v0   <= 1'b0;
            tag0 <= '0;

            a00_0 <= '0; a01_0 <= '0; a02_0 <= '0; a03_0 <= '0;
            a11_0 <= '0; a12_0 <= '0; a13_0 <= '0;
            a22_0 <= '0; a23_0 <= '0; a33_0 <= '0;
        end else begin
            v0   <= v0_extract;
            tag0 <= tag0_extract;

            a00_0 <= sext64(a00_raw_0);
            a01_0 <= sext64(a01_raw_0);
            a02_0 <= sext64(a02_raw_0);
            a03_0 <= sext64(a03_raw_0);
            a11_0 <= sext64(a11_raw_0);
            a12_0 <= sext64(a12_raw_0);
            a13_0 <= sext64(a13_raw_0);
            a22_0 <= sext64(a22_raw_0);
            a23_0 <= sext64(a23_raw_0);
            a33_0 <= sext64(a33_raw_0);
        end
    end

    // ============================================================
    // Stage 1: all WIDE multiplications replaced by 15-cycle qmul.
    // Produces one matrix per cycle because all required products are
    // computed in parallel.
    // ============================================================
    logic v1m;
    logic signed [WIDE-1:0] q_s1_p1_m0,q_s1_p1_m1,q_s1_n12_m0,q_s1_n12_m1,q_s1_n13_m0,q_s1_n13_m1;
    logic signed [WIDE-1:0] q_s1_q22_m0,q_s1_q22_m1,q_s1_q23_m0,q_s1_q23_m1,q_s1_q33_m0,q_s1_q33_m1;
    logic v0_s1r;
    logic [TAG_W-1:0] tag0_s1r;

    logic signed [WIDE-1:0] a00_0_s1r,a01_0_s1r,a02_0_s1r,a03_0_s1r;
    logic signed [WIDE-1:0] a11_0_s1r,a12_0_s1r,a13_0_s1r;
    logic signed [WIDE-1:0] a22_0_s1r,a23_0_s1r,a33_0_s1r;

    always_ff @(posedge clk) begin
        if (rst) begin
            v0_s1r   <= 1'b0;
            tag0_s1r <= '0;

            a00_0_s1r <= '0; a01_0_s1r <= '0; a02_0_s1r <= '0; a03_0_s1r <= '0;
            a11_0_s1r <= '0; a12_0_s1r <= '0; a13_0_s1r <= '0;
            a22_0_s1r <= '0; a23_0_s1r <= '0; a33_0_s1r <= '0;
        end else begin
            v0_s1r   <= v0;
            tag0_s1r <= tag0;

            a00_0_s1r <= a00_0;
            a01_0_s1r <= a01_0;
            a02_0_s1r <= a02_0;
            a03_0_s1r <= a03_0;

            a11_0_s1r <= a11_0;
            a12_0_s1r <= a12_0;
            a13_0_s1r <= a13_0;

            a22_0_s1r <= a22_0;
            a23_0_s1r <= a23_0;
            a33_0_s1r <= a33_0;
        end
    end


    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_p1_m0  (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a00_0_s1r),.y(a11_0_s1r),.valid_out(v1m),.q(q_s1_p1_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_p1_m1  (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a01_0_s1r),.y(a01_0_s1r),.valid_out(),.q(q_s1_p1_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_n12_m0 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a00_0_s1r),.y(a12_0_s1r),.valid_out(),.q(q_s1_n12_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_n12_m1 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a01_0_s1r),.y(a02_0_s1r),.valid_out(),.q(q_s1_n12_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_n13_m0 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a00_0_s1r),.y(a13_0_s1r),.valid_out(),.q(q_s1_n13_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_n13_m1 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a01_0_s1r),.y(a03_0_s1r),.valid_out(),.q(q_s1_n13_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_q22_m0 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a00_0_s1r),.y(a22_0_s1r),.valid_out(),.q(q_s1_q22_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_q22_m1 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a02_0_s1r),.y(a02_0_s1r),.valid_out(),.q(q_s1_q22_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_q23_m0 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a00_0_s1r),.y(a23_0_s1r),.valid_out(),.q(q_s1_q23_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_q23_m1 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a02_0_s1r),.y(a03_0_s1r),.valid_out(),.q(q_s1_q23_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_q33_m0 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a00_0_s1r),.y(a33_0_s1r),.valid_out(),.q(q_s1_q33_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s1_q33_m1 (.clk(clk),.rst(rst),.valid_in(v0_s1r),.x(a03_0_s1r),.y(a03_0_s1r),.valid_out(),.q(q_s1_q33_m1));
    
    // Delay Stage-1 qmul outputs by one cycle to align with sidebands.
logic v1m_d;
logic signed [WIDE-1:0] q_s1_p1_m0_d,q_s1_p1_m1_d,q_s1_n12_m0_d,q_s1_n12_m1_d,q_s1_n13_m0_d,q_s1_n13_m1_d;
logic signed [WIDE-1:0] q_s1_q22_m0_d,q_s1_q22_m1_d,q_s1_q23_m0_d,q_s1_q23_m1_d,q_s1_q33_m0_d,q_s1_q33_m1_d;

always_ff @(posedge clk) begin
    if (rst) begin
        v1m_d <= 1'b0;
        q_s1_p1_m0_d  <= '0; q_s1_p1_m1_d  <= '0;
        q_s1_n12_m0_d <= '0; q_s1_n12_m1_d <= '0;
        q_s1_n13_m0_d <= '0; q_s1_n13_m1_d <= '0;
        q_s1_q22_m0_d <= '0; q_s1_q22_m1_d <= '0;
        q_s1_q23_m0_d <= '0; q_s1_q23_m1_d <= '0;
        q_s1_q33_m0_d <= '0; q_s1_q33_m1_d <= '0;
    end else begin
        v1m_d <= v1m;
        q_s1_p1_m0_d  <= q_s1_p1_m0;  q_s1_p1_m1_d  <= q_s1_p1_m1;
        q_s1_n12_m0_d <= q_s1_n12_m0; q_s1_n12_m1_d <= q_s1_n12_m1;
        q_s1_n13_m0_d <= q_s1_n13_m0; q_s1_n13_m1_d <= q_s1_n13_m1;
        q_s1_q22_m0_d <= q_s1_q22_m0; q_s1_q22_m1_d <= q_s1_q22_m1;
        q_s1_q23_m0_d <= q_s1_q23_m0; q_s1_q23_m1_d <= q_s1_q23_m1;
        q_s1_q33_m0_d <= q_s1_q33_m0; q_s1_q33_m1_d <= q_s1_q33_m1;
    end
end

    logic [TAG_W-1:0] tag1d;
    logic signed [WIDE-1:0] s1d_p0,s1d_a01,s1d_a02,s1d_a03;
    delay_line #(.W(TAG_W),.LAT(QMUL_LAT)) u_s1_tag_dly (.clk(clk),.rst(rst),.din(tag0_s1r),.dout(tag1d));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s1_p0_dly  (.clk(clk),.rst(rst),.din(a00_0_s1r),.dout(s1d_p0));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s1_a01_dly (.clk(clk),.rst(rst),.din(a01_0_s1r),.dout(s1d_a01));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s1_a02_dly (.clk(clk),.rst(rst),.din(a02_0_s1r),.dout(s1d_a02));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s1_a03_dly (.clk(clk),.rst(rst),.din(a03_0_s1r),.dout(s1d_a03));

    // Capture qmul outputs and delayed sideband signals together first.
    // This removes any ambiguity between qmul valid/data and sideband delay outputs.
    logic v1c; logic [TAG_W-1:0] tag1c;
    logic signed [WIDE-1:0] s1c_p0,s1c_a01,s1c_a02,s1c_a03;
    logic signed [WIDE-1:0] q1c_p1_m0,q1c_p1_m1,q1c_n12_m0,q1c_n12_m1,q1c_n13_m0,q1c_n13_m1;
    logic signed [WIDE-1:0] q1c_q22_m0,q1c_q22_m1,q1c_q23_m0,q1c_q23_m1,q1c_q33_m0,q1c_q33_m1;

    always_ff @(posedge clk) begin
        if (rst) begin
            v1c <= 1'b0; tag1c <= '0;
            s1c_p0 <= '0; s1c_a01 <= '0; s1c_a02 <= '0; s1c_a03 <= '0;
            q1c_p1_m0 <= '0; q1c_p1_m1 <= '0; q1c_n12_m0 <= '0; q1c_n12_m1 <= '0;
            q1c_n13_m0 <= '0; q1c_n13_m1 <= '0; q1c_q22_m0 <= '0; q1c_q22_m1 <= '0;
            q1c_q23_m0 <= '0; q1c_q23_m1 <= '0; q1c_q33_m0 <= '0; q1c_q33_m1 <= '0;
        end else begin
            v1c <= v1m; tag1c <= tag1d;
            s1c_p0 <= s1d_p0; s1c_a01 <= s1d_a01; s1c_a02 <= s1d_a02; s1c_a03 <= s1d_a03;
            q1c_p1_m0 <= q_s1_p1_m0; q1c_p1_m1 <= q_s1_p1_m1;
            q1c_n12_m0 <= q_s1_n12_m0; q1c_n12_m1 <= q_s1_n12_m1;
            q1c_n13_m0 <= q_s1_n13_m0; q1c_n13_m1 <= q_s1_n13_m1;
            q1c_q22_m0 <= q_s1_q22_m0; q1c_q22_m1 <= q_s1_q22_m1;
            q1c_q23_m0 <= q_s1_q23_m0; q1c_q23_m1 <= q_s1_q23_m1;
            q1c_q33_m0 <= q_s1_q33_m0; q1c_q33_m1 <= q_s1_q33_m1;
        end
    end

    logic v1; logic [TAG_W-1:0] tag1;
    logic signed [WIDE-1:0] s1_p0,s1_p1,s1_n12,s1_n13,s1_q22,s1_q23,s1_q33,s1_a01,s1_a02,s1_a03;
    always_ff @(posedge clk) begin
        if (rst) begin
            v1 <= 1'b0; tag1 <= '0;
            s1_p0 <= '0; s1_p1 <= '0; s1_n12 <= '0; s1_n13 <= '0; s1_q22 <= '0; s1_q23 <= '0; s1_q33 <= '0;
            s1_a01 <= '0; s1_a02 <= '0; s1_a03 <= '0;
        end else begin
            v1 <= v1c; tag1 <= tag1c;
            s1_p0  <= s1c_p0;
            s1_p1  <= q1c_p1_m0  - q1c_p1_m1;
            s1_n12 <= q1c_n12_m0 - q1c_n12_m1;
            s1_n13 <= q1c_n13_m0 - q1c_n13_m1;
            s1_q22 <= q1c_q22_m0 - q1c_q22_m1;
            s1_q23 <= q1c_q23_m0 - q1c_q23_m1;
            s1_q33 <= q1c_q33_m0 - q1c_q33_m1;
            s1_a01 <= s1c_a01; s1_a02 <= s1c_a02; s1_a03 <= s1c_a03;
        end
    end

    // ============================================================
    // Stage 2: WIDE multiplications replaced by qmul.
    // ============================================================
    logic v2m;
    logic signed [WIDE-1:0] q_s2_p2_m0,q_s2_p2_m1,q_s2_n23_m0,q_s2_n23_m1,q_s2_g33_m0,q_s2_g33_m1,q_s2_p0p1_m0;
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_p2_m0   (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_p1),.y(s1_q22),.valid_out(v2m),.q(q_s2_p2_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_p2_m1   (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_n12),.y(s1_n12),.valid_out(),.q(q_s2_p2_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_n23_m0  (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_p1),.y(s1_q23),.valid_out(),.q(q_s2_n23_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_n23_m1  (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_n12),.y(s1_n13),.valid_out(),.q(q_s2_n23_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_g33_m0  (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_p1),.y(s1_q33),.valid_out(),.q(q_s2_g33_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_g33_m1  (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_n13),.y(s1_n13),.valid_out(),.q(q_s2_g33_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s2_p0p1_m0 (.clk(clk),.rst(rst),.valid_in(v1),.x(s1_p0),.y(s1_p1),.valid_out(),.q(q_s2_p0p1_m0));

    // Delay Stage-2 qmul PRODUCT outputs by one cycle.
    // Do NOT delay v2m/tag/sidebands.
    logic signed [WIDE-1:0] q_s2_p2_m0_d,q_s2_p2_m1_d,q_s2_n23_m0_d,q_s2_n23_m1_d;
    logic signed [WIDE-1:0] q_s2_g33_m0_d,q_s2_g33_m1_d,q_s2_p0p1_m0_d;

    always_ff @(posedge clk) begin
        if (rst) begin
            q_s2_p2_m0_d   <= '0; q_s2_p2_m1_d   <= '0;
            q_s2_n23_m0_d  <= '0; q_s2_n23_m1_d  <= '0;
            q_s2_g33_m0_d  <= '0; q_s2_g33_m1_d  <= '0;
            q_s2_p0p1_m0_d <= '0;
        end else begin
            q_s2_p2_m0_d   <= q_s2_p2_m0;   q_s2_p2_m1_d   <= q_s2_p2_m1;
            q_s2_n23_m0_d  <= q_s2_n23_m0;  q_s2_n23_m1_d  <= q_s2_n23_m1;
            q_s2_g33_m0_d  <= q_s2_g33_m0;  q_s2_g33_m1_d  <= q_s2_g33_m1;
            q_s2_p0p1_m0_d <= q_s2_p0p1_m0;
        end
    end

    logic [TAG_W-1:0] tag2d;
    logic signed [WIDE-1:0] s2d_p0,s2d_p1,s2d_n12,s2d_n13,s2d_a01,s2d_a02,s2d_a03;
    delay_line #(.W(TAG_W),.LAT(QMUL_LAT)) u_s2_tag_dly (.clk(clk),.rst(rst),.din(tag1),.dout(tag2d));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_p0_dly  (.clk(clk),.rst(rst),.din(s1_p0),.dout(s2d_p0));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_p1_dly  (.clk(clk),.rst(rst),.din(s1_p1),.dout(s2d_p1));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_n12_dly (.clk(clk),.rst(rst),.din(s1_n12),.dout(s2d_n12));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_n13_dly (.clk(clk),.rst(rst),.din(s1_n13),.dout(s2d_n13));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_a01_dly (.clk(clk),.rst(rst),.din(s1_a01),.dout(s2d_a01));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_a02_dly (.clk(clk),.rst(rst),.din(s1_a02),.dout(s2d_a02));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s2_a03_dly (.clk(clk),.rst(rst),.din(s1_a03),.dout(s2d_a03));

    // Capture qmul outputs and delayed sideband signals together first.
    logic v2c; logic [TAG_W-1:0] tag2c;
    logic signed [WIDE-1:0] s2c_p0,s2c_p1,s2c_n12,s2c_n13,s2c_a01,s2c_a02,s2c_a03;
    logic signed [WIDE-1:0] q2c_p2_m0,q2c_p2_m1,q2c_n23_m0,q2c_n23_m1,q2c_g33_m0,q2c_g33_m1,q2c_p0p1_m0;

    always_ff @(posedge clk) begin
        if (rst) begin
            v2c <= 1'b0; tag2c <= '0;
            s2c_p0 <= '0; s2c_p1 <= '0; s2c_n12 <= '0; s2c_n13 <= '0;
            s2c_a01 <= '0; s2c_a02 <= '0; s2c_a03 <= '0;
            q2c_p2_m0 <= '0; q2c_p2_m1 <= '0; q2c_n23_m0 <= '0; q2c_n23_m1 <= '0;
            q2c_g33_m0 <= '0; q2c_g33_m1 <= '0; q2c_p0p1_m0 <= '0;
        end else begin
            v2c <= v2m; tag2c <= tag2d;
            s2c_p0 <= s2d_p0; s2c_p1 <= s2d_p1; s2c_n12 <= s2d_n12; s2c_n13 <= s2d_n13;
            s2c_a01 <= s2d_a01; s2c_a02 <= s2d_a02; s2c_a03 <= s2d_a03;
            q2c_p2_m0 <= q_s2_p2_m0; q2c_p2_m1 <= q_s2_p2_m1;
            q2c_n23_m0 <= q_s2_n23_m0; q2c_n23_m1 <= q_s2_n23_m1;
            q2c_g33_m0 <= q_s2_g33_m0; q2c_g33_m1 <= q_s2_g33_m1;
            q2c_p0p1_m0 <= q_s2_p0p1_m0;
        end
    end

    logic v2; logic [TAG_W-1:0] tag2;
    logic signed [WIDE-1:0] s2_p0,s2_p1,s2_p2,s2_n12,s2_n13,s2_n23,s2_g33,s2_p0p1,s2_a01,s2_a02,s2_a03;
    always_ff @(posedge clk) begin
        if (rst) begin
            v2 <= 1'b0; tag2 <= '0;
            s2_p0 <= '0; s2_p1 <= '0; s2_p2 <= '0; s2_n12 <= '0; s2_n13 <= '0; s2_n23 <= '0;
            s2_g33 <= '0; s2_p0p1 <= '0; s2_a01 <= '0; s2_a02 <= '0; s2_a03 <= '0;
        end else begin
            v2 <= v2c; tag2 <= tag2c;
            s2_p0 <= s2c_p0; s2_p1 <= s2c_p1; s2_n12 <= s2c_n12; s2_n13 <= s2c_n13;
            s2_p2 <= q2c_p2_m0 - q2c_p2_m1;
            s2_n23 <= q2c_n23_m0 - q2c_n23_m1;
            s2_g33 <= q2c_g33_m0 - q2c_g33_m1;
            s2_p0p1 <= q2c_p0p1_m0;
            s2_a01 <= s2c_a01; s2_a02 <= s2c_a02; s2_a03 <= s2c_a03;
        end
    end
    // ============================================================
    // Stage 3: WIDE multiplications replaced by qmul.
    // ============================================================
    logic v3m;
    logic signed [WIDE-1:0] q_s3_p3_m0,q_s3_p3_m1,q_s3_p0p1p2_m0;
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s3_p3_m0      (.clk(clk),.rst(rst),.valid_in(v2),.x(s2_p2),.y(s2_g33),.valid_out(v3m),.q(q_s3_p3_m0));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s3_p3_m1      (.clk(clk),.rst(rst),.valid_in(v2),.x(s2_n23),.y(s2_n23),.valid_out(),.q(q_s3_p3_m1));
    qmul_s96_pipe16_q32 #(.W(WIDE)) u_s3_p0p1p2_m0  (.clk(clk),.rst(rst),.valid_in(v2),.x(s2_p0p1),.y(s2_p2),.valid_out(),.q(q_s3_p0p1p2_m0));

    // Delay Stage-3 qmul PRODUCT outputs by one cycle.
    // Do NOT delay v3m/tag/sidebands.
    logic signed [WIDE-1:0] q_s3_p3_m0_d,q_s3_p3_m1_d,q_s3_p0p1p2_m0_d;

    always_ff @(posedge clk) begin
        if (rst) begin
            q_s3_p3_m0_d     <= '0;
            q_s3_p3_m1_d     <= '0;
            q_s3_p0p1p2_m0_d <= '0;
        end else begin
            q_s3_p3_m0_d     <= q_s3_p3_m0;
            q_s3_p3_m1_d     <= q_s3_p3_m1;
            q_s3_p0p1p2_m0_d <= q_s3_p0p1p2_m0;
        end
    end

    logic [TAG_W-1:0] tag3d;
    logic signed [WIDE-1:0] s3d_p0,s3d_p1,s3d_p2,s3d_p0p1,s3d_n12,s3d_n13,s3d_n23,s3d_a01,s3d_a02,s3d_a03;
    logic s3d_error;
    delay_line #(.W(TAG_W),.LAT(QMUL_LAT)) u_s3_tag_dly (.clk(clk),.rst(rst),.din(tag2),.dout(tag3d));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_p0_dly  (.clk(clk),.rst(rst),.din(s2_p0),.dout(s3d_p0));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_p1_dly  (.clk(clk),.rst(rst),.din(s2_p1),.dout(s3d_p1));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_p2_dly  (.clk(clk),.rst(rst),.din(s2_p2),.dout(s3d_p2));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_p0p1_dly(.clk(clk),.rst(rst),.din(s2_p0p1),.dout(s3d_p0p1));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_n12_dly (.clk(clk),.rst(rst),.din(s2_n12),.dout(s3d_n12));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_n13_dly (.clk(clk),.rst(rst),.din(s2_n13),.dout(s3d_n13));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_n23_dly (.clk(clk),.rst(rst),.din(s2_n23),.dout(s3d_n23));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_a01_dly (.clk(clk),.rst(rst),.din(s2_a01),.dout(s3d_a01));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_a02_dly (.clk(clk),.rst(rst),.din(s2_a02),.dout(s3d_a02));
    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_s3_a03_dly (.clk(clk),.rst(rst),.din(s2_a03),.dout(s3d_a03));
    delay_line #(.W(1),    .LAT(QMUL_LAT)) u_s3_err_dly (.clk(clk),.rst(rst),.din(v2 && (is_small_w(s2_p0) || is_small_w(s2_p1) || is_small_w(s2_p2))),.dout(s3d_error));

    // Capture qmul outputs and delayed sideband signals together first.
    logic v3c; logic [TAG_W-1:0] tag3c;
    logic signed [WIDE-1:0] s3c_p0,s3c_p1,s3c_p2,s3c_p0p1,s3c_n12,s3c_n13,s3c_n23,s3c_a01,s3c_a02,s3c_a03;
    logic signed [WIDE-1:0] q3c_p3_m0,q3c_p3_m1,q3c_p0p1p2_m0;
    logic s3c_error;

    always_ff @(posedge clk) begin
        if (rst) begin
            v3c <= 1'b0; tag3c <= '0; s3c_error <= 1'b0;
            s3c_p0 <= '0; s3c_p1 <= '0; s3c_p2 <= '0; s3c_p0p1 <= '0;
            s3c_n12 <= '0; s3c_n13 <= '0; s3c_n23 <= '0; s3c_a01 <= '0; s3c_a02 <= '0; s3c_a03 <= '0;
            q3c_p3_m0 <= '0; q3c_p3_m1 <= '0; q3c_p0p1p2_m0 <= '0;
        end else begin
            v3c <= v3m; tag3c <= tag3d; s3c_error <= s3d_error;
            s3c_p0 <= s3d_p0; s3c_p1 <= s3d_p1; s3c_p2 <= s3d_p2; s3c_p0p1 <= s3d_p0p1;
            s3c_n12 <= s3d_n12; s3c_n13 <= s3d_n13; s3c_n23 <= s3d_n23;
            s3c_a01 <= s3d_a01; s3c_a02 <= s3d_a02; s3c_a03 <= s3d_a03;
            q3c_p3_m0 <= q_s3_p3_m0; q3c_p3_m1 <= q_s3_p3_m1;
            q3c_p0p1p2_m0 <= q_s3_p0p1p2_m0;
        end
    end

    logic v3; logic [TAG_W-1:0] tag3;
    logic signed [WIDE-1:0] s3_p0,s3_p1,s3_p2,s3_p3,s3_p0p1,s3_p0p1p2,s3_n12,s3_n13,s3_n23,s3_a01,s3_a02,s3_a03;
    logic s3_error;
    always_ff @(posedge clk) begin
        if (rst) begin
            v3 <= 1'b0; tag3 <= '0; s3_error <= 1'b0;
            s3_p0 <= '0; s3_p1 <= '0; s3_p2 <= '0; s3_p3 <= '0; s3_p0p1 <= '0; s3_p0p1p2 <= '0;
            s3_n12 <= '0; s3_n13 <= '0; s3_n23 <= '0; s3_a01 <= '0; s3_a02 <= '0; s3_a03 <= '0;
        end else begin
            v3 <= v3c; tag3 <= tag3c; s3_error <= s3c_error;
            s3_p0 <= s3c_p0; s3_p1 <= s3c_p1; s3_p2 <= s3c_p2; s3_p0p1 <= s3c_p0p1;
            s3_n12 <= s3c_n12; s3_n13 <= s3c_n13; s3_n23 <= s3c_n23;
            s3_a01 <= s3c_a01; s3_a02 <= s3c_a02; s3_a03 <= s3c_a03;
            s3_p3 <= q3c_p3_m0 - q3c_p3_m1;
            s3_p0p1p2 <= q3c_p0p1p2_m0;
        end
    end

    // ============================================================
    // Ten 96-bit SRT/CSA dividers. DIV_LAT is 129 cycles for WIDE=96, FRAC=32.
    // ============================================================
    logic vdiv0;
    logic dbz0,dbz1,dbz2,dbz3,dbz4,dbz5,dbz6,dbz7,dbz8,dbz9;
    logic signed [WIDE-1:0] r01;
    logic signed [WIDE-1:0] r02;
    logic signed [WIDE-1:0] r03;
    logic signed [WIDE-1:0] r12;
    logic signed [WIDE-1:0] r13;
    logic signed [WIDE-1:0] r23;
    logic signed [WIDE-1:0] e0;
    logic signed [WIDE-1:0] e1;
    logic signed [WIDE-1:0] e2;
    logic signed [WIDE-1:0] e3;
    logic signed [WIDE-1:0] one_q32_wide;
    assign one_q32_wide = sext64(ONE_Q32_64);

    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_r01 (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_a01),.den(s3_p0),.valid_out(vdiv0),.quo_q32(r01),.div_by_zero(dbz0));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_r02 (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_a02),.den(s3_p0),.valid_out(),.quo_q32(r02),.div_by_zero(dbz1));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_r03 (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_a03),.den(s3_p0),.valid_out(),.quo_q32(r03),.div_by_zero(dbz2));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_r12 (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_n12),.den(s3_p1),.valid_out(),.quo_q32(r12),.div_by_zero(dbz3));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_r13 (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_n13),.den(s3_p1),.valid_out(),.quo_q32(r13),.div_by_zero(dbz4));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_r23 (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_n23),.den(s3_p2),.valid_out(),.quo_q32(r23),.div_by_zero(dbz5));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_e0  (.clk(clk),.rst(rst),.valid_in(v3),.num(one_q32_wide),.den(s3_p0),.valid_out(),.quo_q32(e0),.div_by_zero(dbz6));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_e1  (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_p0),.den(s3_p1),.valid_out(),.quo_q32(e1),.div_by_zero(dbz7));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_e2  (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_p0p1),.den(s3_p2),.valid_out(),.quo_q32(e2),.div_by_zero(dbz8));
    qwide_div_radix4_srt_csa_2cycle_pipe #(.W(WIDE),.OUT_W(WIDE),.FRAC(32)) u_div_e3  (.clk(clk),.rst(rst),.valid_in(v3),.num(s3_p0p1p2),.den(s3_p3),.valid_out(),.quo_q32(e3),.div_by_zero(dbz9));

    logic [TAG_W-1:0] tag_div;
    logic err_div_pre;
    logic err_div;
    delay_line #(.W(TAG_W),.LAT(DIV_SIDE_LAT)) u_tag_dly (.clk(clk),.rst(rst),.din(tag3),.dout(tag_div));
    delay_line #(.W(1),.LAT(DIV_SIDE_LAT)) u_err_dly (.clk(clk),.rst(rst),.din(s3_error),.dout(err_div_pre));
    assign err_div = err_div_pre | dbz0 | dbz1 | dbz2 | dbz3 | dbz4 | dbz5 | dbz6 | dbz7 | dbz8 | dbz9;

    // ============================================================
    // Post-divider U computation, also pipelined.
    // ============================================================
    logic v4a; logic [TAG_W-1:0] tag4a; logic err4a;
    logic signed [WIDE-1:0] r01_4a;
    logic signed [WIDE-1:0] r02_4a;
    logic signed [WIDE-1:0] r03_4a;
    logic signed [WIDE-1:0] r12_4a;
    logic signed [WIDE-1:0] r13_4a;
    logic signed [WIDE-1:0] r23_4a;
    logic signed [WIDE-1:0] e0_4a;
    logic signed [WIDE-1:0] e1_4a;
    logic signed [WIDE-1:0] e2_4a;
    logic signed [WIDE-1:0] e3_4a;
    logic signed [127:0] m_r01r12_4a,m_r12r23_4a,m_r02r23_4a;
    logic signed [WIDE-1:0] r01_4a_w;
    logic signed [WIDE-1:0] r02_4a_w;
    logic signed [WIDE-1:0] r12_4a_w;
    logic signed [WIDE-1:0] r23_4a_w;

    assign r01_4a_w = sext64(r01_4a);
    assign r02_4a_w = sext64(r02_4a);
    assign r12_4a_w = sext64(r12_4a);
    assign r23_4a_w = sext64(r23_4a);
    logic v4a_mul;
    logic signed [WIDE-1:0] q_r01r12_w4a;
    logic signed [WIDE-1:0] q_r12r23_w4a;
    logic signed [WIDE-1:0] q_r02r23_w4a;

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul4_r01r12 (
        .clk       (clk),
        .rst       (rst),
        .valid_in  (v4a),
        .x         (r01_4a_w),
        .y         (r12_4a_w),
        .valid_out (v4a_mul),
        .q         (q_r01r12_w4a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul4_r12r23 (
        .clk       (clk),
        .rst       (rst),
        .valid_in  (v4a),
        .x         (r12_4a_w),
        .y         (r23_4a_w),
        .valid_out (),
        .q         (q_r12r23_w4a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul4_r02r23 (
        .clk       (clk),
        .rst       (rst),
        .valid_in  (v4a),
        .x         (r02_4a_w),
        .y         (r23_4a_w),
        .valid_out (),
        .q         (q_r02r23_w4a)
    );
    logic [TAG_W-1:0] tag4a_mul_d;
    logic err4a_mul_d;

    logic signed [WIDE-1:0] r01_4a_mul_d;
    logic signed [WIDE-1:0] r02_4a_mul_d;
    logic signed [WIDE-1:0] r03_4a_mul_d;
    logic signed [WIDE-1:0] r12_4a_mul_d;
    logic signed [WIDE-1:0] r13_4a_mul_d;
    logic signed [WIDE-1:0] r23_4a_mul_d;
    logic signed [WIDE-1:0] e0_4a_mul_d;
    logic signed [WIDE-1:0] e1_4a_mul_d;
    logic signed [WIDE-1:0] e2_4a_mul_d;
    logic signed [WIDE-1:0] e3_4a_mul_d;

    delay_line #(.W(TAG_W), .LAT(QMUL_LAT)) u_v4a_tag_dly (
        .clk(clk), .rst(rst), .din(tag4a), .dout(tag4a_mul_d)
    );

    delay_line #(.W(1), .LAT(QMUL_LAT)) u_v4a_err_dly (
        .clk(clk), .rst(rst), .din(err4a), .dout(err4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_r01_dly (
        .clk(clk), .rst(rst), .din(r01_4a), .dout(r01_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_r02_dly (
        .clk(clk), .rst(rst), .din(r02_4a), .dout(r02_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_r03_dly (
        .clk(clk), .rst(rst), .din(r03_4a), .dout(r03_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_r12_dly (
        .clk(clk), .rst(rst), .din(r12_4a), .dout(r12_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_r13_dly (
        .clk(clk), .rst(rst), .din(r13_4a), .dout(r13_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_r23_dly (
        .clk(clk), .rst(rst), .din(r23_4a), .dout(r23_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_e0_dly (
        .clk(clk), .rst(rst), .din(e0_4a), .dout(e0_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_e1_dly (
        .clk(clk), .rst(rst), .din(e1_4a), .dout(e1_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_e2_dly (
        .clk(clk), .rst(rst), .din(e2_4a), .dout(e2_4a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4a_e3_dly (
        .clk(clk), .rst(rst), .din(e3_4a), .dout(e3_4a_mul_d)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            v4a <= 1'b0; tag4a <= '0; err4a <= 1'b0;
            r01_4a <= '0; r02_4a <= '0; r03_4a <= '0; r12_4a <= '0; r13_4a <= '0; r23_4a <= '0;
            e0_4a <= '0; e1_4a <= '0; e2_4a <= '0; e3_4a <= '0;
            m_r01r12_4a <= '0; m_r12r23_4a <= '0; m_r02r23_4a <= '0;
        end else begin
            v4a <= vdiv0; tag4a <= tag_div; err4a <= err_div;
            r01_4a <= r01; r02_4a <= r02; r03_4a <= r03; r12_4a <= r12; r13_4a <= r13; r23_4a <= r23;
            e0_4a <= e0; e1_4a <= e1; e2_4a <= e2; e3_4a <= e3;
            m_r01r12_4a <= '0;
            m_r12r23_4a <= '0;
            m_r02r23_4a <= '0;
        end
    end

    logic v4b; logic [TAG_W-1:0] tag4b; logic err4b;
    logic signed [WIDE-1:0] r01_4b;
    logic signed [WIDE-1:0] r02_4b;
    logic signed [WIDE-1:0] r03_4b;
    logic signed [WIDE-1:0] r12_4b;
    logic signed [WIDE-1:0] r13_4b;
    logic signed [WIDE-1:0] r23_4b;
    logic signed [WIDE-1:0] e0_4b;
    logic signed [WIDE-1:0] e1_4b;
    logic signed [WIDE-1:0] e2_4b;
    logic signed [WIDE-1:0] e3_4b;
    logic signed [WIDE-1:0] q_r01r12_4b;
    logic signed [WIDE-1:0] q_r12r23_4b;
    logic signed [WIDE-1:0] q_r02r23_4b;

    always_ff @(posedge clk) begin
        if (rst) begin
            v4b <= 1'b0; tag4b <= '0; err4b <= 1'b0;
            r01_4b <= '0; r02_4b <= '0; r03_4b <= '0; r12_4b <= '0; r13_4b <= '0; r23_4b <= '0;
            e0_4b <= '0; e1_4b <= '0; e2_4b <= '0; e3_4b <= '0;
            q_r01r12_4b <= '0; q_r12r23_4b <= '0; q_r02r23_4b <= '0;
        end else begin
            v4b   <= v4a_mul;
            tag4b <= tag4a_mul_d;
            err4b <= err4a_mul_d;

            r01_4b <= r01_4a_mul_d;
            r02_4b <= r02_4a_mul_d;
            r03_4b <= r03_4a_mul_d;
            r12_4b <= r12_4a_mul_d;
            r13_4b <= r13_4a_mul_d;
            r23_4b <= r23_4a_mul_d;

            e0_4b <= e0_4a_mul_d;
            e1_4b <= e1_4a_mul_d;
            e2_4b <= e2_4a_mul_d;
            e3_4b <= e3_4a_mul_d;

            q_r01r12_4b <= q_r01r12_w4a[63:0];
            q_r12r23_4b <= q_r12r23_w4a[63:0];
            q_r02r23_4b <= q_r02r23_w4a[63:0];
        end
    end

    logic v4c; logic [TAG_W-1:0] tag4c; logic err4c;
    logic signed [WIDE-1:0] u01_4c;
    logic signed [WIDE-1:0] u02_4c;
    logic signed [WIDE-1:0] u12_4c;
    logic signed [WIDE-1:0] u13_4c;
    logic signed [WIDE-1:0] u23_4c;
    logic signed [WIDE-1:0] r01_4c;
    logic signed [WIDE-1:0] r03_4c;
    logic signed [WIDE-1:0] q_r02r23_4c;
    logic signed [WIDE-1:0] e0_4c;
    logic signed [WIDE-1:0] e1_4c;
    logic signed [WIDE-1:0] e2_4c;
    logic signed [WIDE-1:0] e3_4c;
    logic signed [63:0] temp13_4c;

    always_ff @(posedge clk) begin
        if (rst) begin
            v4c <= 1'b0; tag4c <= '0; err4c <= 1'b0;
            u01_4c <= '0; u02_4c <= '0; u12_4c <= '0; u13_4c <= '0; u23_4c <= '0;
            r01_4c <= '0; r03_4c <= '0; q_r02r23_4c <= '0; temp13_4c <= '0;
            e0_4c <= '0; e1_4c <= '0; e2_4c <= '0; e3_4c <= '0;
        end else begin
            v4c <= v4b; tag4c <= tag4b; err4c <= err4b;
            u01_4c <= -r01_4b;
            u02_4c <= q_r01r12_4b - r02_4b;
            u12_4c <= -r12_4b;
            u13_4c <= q_r12r23_4b - r13_4b;
            u23_4c <= -r23_4b;
            r01_4c <= r01_4b;
            r03_4c <= r03_4b;
            q_r02r23_4c <= q_r02r23_4b;
            temp13_4c <= q_r12r23_4b - r13_4b;
            e0_4c <= e0_4b; e1_4c <= e1_4b; e2_4c <= e2_4b; e3_4c <= e3_4b;
        end
    end

    logic v4d; logic [TAG_W-1:0] tag4d; logic err4d;
    logic signed [WIDE-1:0] u01_4d;
    logic signed [WIDE-1:0] u02_4d;
    logic signed [WIDE-1:0] u12_4d;
    logic signed [WIDE-1:0] u13_4d;
    logic signed [WIDE-1:0] u23_4d;
    logic signed [WIDE-1:0] r03_4d;
    logic signed [WIDE-1:0] q_r02r23_4d;
    logic signed [WIDE-1:0] e0_4d;
    logic signed [WIDE-1:0] e1_4d;
    logic signed [WIDE-1:0] e2_4d;
    logic signed [WIDE-1:0] e3_4d;
    logic signed [127:0] m_r01temp_4d;
    logic signed [WIDE-1:0] r01_4c_w;
    logic signed [WIDE-1:0] temp13_4c_w;

    assign r01_4c_w    = sext64(r01_4c);
    assign temp13_4c_w = sext64(temp13_4c);
    logic v4d_mul;
    logic signed [WIDE-1:0] q_r01temp_w4d;

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul4_r01temp (
        .clk       (clk),
        .rst       (rst),
        .valid_in  (v4c),
        .x         (r01_4c_w),
        .y         (temp13_4c_w),
        .valid_out (v4d_mul),
        .q         (q_r01temp_w4d)
    );
    logic [TAG_W-1:0] tag4d_mul_d;
    logic err4d_mul_d;

    logic signed [WIDE-1:0] u01_4d_mul_d;
    logic signed [WIDE-1:0] u02_4d_mul_d;
    logic signed [WIDE-1:0] u12_4d_mul_d;
    logic signed [WIDE-1:0] u13_4d_mul_d;
    logic signed [WIDE-1:0] u23_4d_mul_d;
    logic signed [WIDE-1:0] r03_4d_mul_d;
    logic signed [WIDE-1:0] q_r02r23_4d_mul_d;
    logic signed [WIDE-1:0] e0_4d_mul_d;
    logic signed [WIDE-1:0] e1_4d_mul_d;
    logic signed [WIDE-1:0] e2_4d_mul_d;
    logic signed [WIDE-1:0] e3_4d_mul_d;

    delay_line #(.W(TAG_W), .LAT(QMUL_LAT)) u_v4d_tag_dly (
        .clk(clk), .rst(rst), .din(tag4c), .dout(tag4d_mul_d)
    );

    delay_line #(.W(1), .LAT(QMUL_LAT)) u_v4d_err_dly (
        .clk(clk), .rst(rst), .din(err4c), .dout(err4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_u01_dly (
        .clk(clk), .rst(rst), .din(u01_4c), .dout(u01_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_u02_dly (
        .clk(clk), .rst(rst), .din(u02_4c), .dout(u02_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_u12_dly (
        .clk(clk), .rst(rst), .din(u12_4c), .dout(u12_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_u13_dly (
        .clk(clk), .rst(rst), .din(u13_4c), .dout(u13_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_u23_dly (
        .clk(clk), .rst(rst), .din(u23_4c), .dout(u23_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_r03_dly (
        .clk(clk), .rst(rst), .din(r03_4c), .dout(r03_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_q_r02r23_dly (
        .clk(clk), .rst(rst), .din(q_r02r23_4c), .dout(q_r02r23_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_e0_dly (
        .clk(clk), .rst(rst), .din(e0_4c), .dout(e0_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_e1_dly (
        .clk(clk), .rst(rst), .din(e1_4c), .dout(e1_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_e2_dly (
        .clk(clk), .rst(rst), .din(e2_4c), .dout(e2_4d_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v4d_e3_dly (
        .clk(clk), .rst(rst), .din(e3_4c), .dout(e3_4d_mul_d)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            v4d <= 1'b0; tag4d <= '0; err4d <= 1'b0;
            u01_4d <= '0; u02_4d <= '0; u12_4d <= '0; u13_4d <= '0; u23_4d <= '0;
            r03_4d <= '0; q_r02r23_4d <= '0; e0_4d <= '0; e1_4d <= '0; e2_4d <= '0; e3_4d <= '0;
            m_r01temp_4d <= '0;
        end else begin
            v4d <= v4c; tag4d <= tag4c; err4d <= err4c;
            u01_4d <= u01_4c; u02_4d <= u02_4c; u12_4d <= u12_4c; u13_4d <= u13_4c; u23_4d <= u23_4c;
            r03_4d <= r03_4c; q_r02r23_4d <= q_r02r23_4c;
            e0_4d <= e0_4c; e1_4d <= e1_4c; e2_4d <= e2_4c; e3_4d <= e3_4c;
            m_r01temp_4d <= '0;
        end
    end

    logic v4e; logic [TAG_W-1:0] tag4e; logic err4e;
    logic signed [WIDE-1:0] u01_4e;
    logic signed [WIDE-1:0] u02_4e;
    logic signed [WIDE-1:0] u12_4e;
    logic signed [WIDE-1:0] u13_4e;
    logic signed [WIDE-1:0] u23_4e;
    logic signed [WIDE-1:0] r03_4e;
    logic signed [WIDE-1:0] q_r02r23_4e;
    logic signed [WIDE-1:0] q_r01temp_4e;
    logic signed [WIDE-1:0] e0_4e;
    logic signed [WIDE-1:0] e1_4e;
    logic signed [WIDE-1:0] e2_4e;
    logic signed [WIDE-1:0] e3_4e;

    always_ff @(posedge clk) begin
        if (rst) begin
            v4e <= 1'b0; tag4e <= '0; err4e <= 1'b0;
            u01_4e <= '0; u02_4e <= '0; u12_4e <= '0; u13_4e <= '0; u23_4e <= '0;
            r03_4e <= '0; q_r02r23_4e <= '0; q_r01temp_4e <= '0;
            e0_4e <= '0; e1_4e <= '0; e2_4e <= '0; e3_4e <= '0;
        end else begin
            v4e   <= v4d_mul;
            tag4e <= tag4d_mul_d;
            err4e <= err4d_mul_d;

            u01_4e <= u01_4d_mul_d;
            u02_4e <= u02_4d_mul_d;
            u12_4e <= u12_4d_mul_d;
            u13_4e <= u13_4d_mul_d;
            u23_4e <= u23_4d_mul_d;

            r03_4e      <= r03_4d_mul_d;
            q_r02r23_4e <= q_r02r23_4d_mul_d;
            q_r01temp_4e <= q_r01temp_w4d[63:0];

            e0_4e <= e0_4d_mul_d;
            e1_4e <= e1_4d_mul_d;
            e2_4e <= e2_4d_mul_d;
            e3_4e <= e3_4d_mul_d;
        end
    end

    logic v4; logic [TAG_W-1:0] tag4; logic err4;
    logic signed [WIDE-1:0] u01;
    logic signed [WIDE-1:0] u02;
    logic signed [WIDE-1:0] u03;
    logic signed [WIDE-1:0] u12;
    logic signed [WIDE-1:0] u13;
    logic signed [WIDE-1:0] u23;
    logic signed [WIDE-1:0] e0_4;
    logic signed [WIDE-1:0] e1_4;
    logic signed [WIDE-1:0] e2_4;
    logic signed [WIDE-1:0] e3_4;

    always_ff @(posedge clk) begin
        if (rst) begin
            v4 <= 1'b0; tag4 <= '0; err4 <= 1'b0;
            u01 <= '0; u02 <= '0; u03 <= '0; u12 <= '0; u13 <= '0; u23 <= '0;
            e0_4 <= '0; e1_4 <= '0; e2_4 <= '0; e3_4 <= '0;
        end else begin
            v4 <= v4e; tag4 <= tag4e; err4 <= err4e;
            u01 <= u01_4e; u02 <= u02_4e; u12 <= u12_4e; u13 <= u13_4e; u23 <= u23_4e;
            u03 <= -r03_4e - q_r01temp_4e + q_r02r23_4e;
            e0_4 <= e0_4e; e1_4 <= e1_4e; e2_4 <= e2_4e; e3_4 <= e3_4e;
        end
    end

    // ============================================================
    // Final B = inv(A) computation, aggressively pipelined.
    // ============================================================
    logic v5a; logic [TAG_W-1:0] tag5a; logic err5a;
    logic signed [WIDE-1:0] u01_5a;

    logic signed [WIDE-1:0] u02_5a;

    logic signed [WIDE-1:0] u03_5a;

    logic signed [WIDE-1:0] u12_5a;

    logic signed [WIDE-1:0] u13_5a;

    logic signed [WIDE-1:0] u23_5a;
    logic signed [WIDE-1:0] e0_5a;
    logic signed [WIDE-1:0] e1_5a;
    logic signed [WIDE-1:0] e2_5a;
    logic signed [WIDE-1:0] e3_5a;
    logic signed [127:0] m_u01u01,m_u02u02,m_u03u03,m_u02u12,m_u03u13,m_u03u23,m_u12u12,m_u13u13,m_u13u23,m_u23u23;
    logic signed [127:0] m_u01e1,m_u02e2,m_u03e3,m_u12e2,m_u13e3,m_u23e3;
    logic signed [WIDE-1:0] u01_5a_w;
    logic signed [WIDE-1:0] u02_5a_w;
    logic signed [WIDE-1:0] u03_5a_w;
    logic signed [WIDE-1:0] u12_5a_w;
    logic signed [WIDE-1:0] u13_5a_w;
    logic signed [WIDE-1:0] u23_5a_w;

    logic signed [WIDE-1:0] e1_5a_w;
    logic signed [WIDE-1:0] e2_5a_w;
    logic signed [WIDE-1:0] e3_5a_w;

    assign u01_5a_w = sext64(u01_5a);
    assign u02_5a_w = sext64(u02_5a);
    assign u03_5a_w = sext64(u03_5a);
    assign u12_5a_w = sext64(u12_5a);
    assign u13_5a_w = sext64(u13_5a);
    assign u23_5a_w = sext64(u23_5a);

    assign e1_5a_w = sext64(e1_5a);
    assign e2_5a_w = sext64(e2_5a);
    assign e3_5a_w = sext64(e3_5a);
    logic v5a_mul;

    logic signed [WIDE-1:0] q_u01u01_w5a;
    logic signed [WIDE-1:0] q_u02u02_w5a;
    logic signed [WIDE-1:0] q_u03u03_w5a;
    logic signed [WIDE-1:0] q_u02u12_w5a;
    logic signed [WIDE-1:0] q_u03u13_w5a;
    logic signed [WIDE-1:0] q_u03u23_w5a;
    logic signed [WIDE-1:0] q_u12u12_w5a;
    logic signed [WIDE-1:0] q_u13u13_w5a;
    logic signed [WIDE-1:0] q_u13u23_w5a;
    logic signed [WIDE-1:0] q_u23u23_w5a;

    logic signed [WIDE-1:0] q_u01e1_w5a;
    logic signed [WIDE-1:0] q_u02e2_w5a;
    logic signed [WIDE-1:0] q_u03e3_w5a;
    logic signed [WIDE-1:0] q_u12e2_w5a;
    logic signed [WIDE-1:0] q_u13e3_w5a;
    logic signed [WIDE-1:0] q_u23e3_w5a;

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u01u01 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u01_5a_w), .y(u01_5a_w),
        .valid_out(v5a_mul), .q(q_u01u01_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u02u02 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u02_5a_w), .y(u02_5a_w),
        .valid_out(), .q(q_u02u02_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u03u03 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u03_5a_w), .y(u03_5a_w),
        .valid_out(), .q(q_u03u03_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u02u12 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u02_5a_w), .y(u12_5a_w),
        .valid_out(), .q(q_u02u12_w5a)
    );


    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u03u13 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u03_5a_w), .y(u13_5a_w),
        .valid_out(), .q(q_u03u13_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u03u23 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u03_5a_w), .y(u23_5a_w),
        .valid_out(), .q(q_u03u23_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u12u12 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u12_5a_w), .y(u12_5a_w),
        .valid_out(), .q(q_u12u12_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u13u13 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u13_5a_w), .y(u13_5a_w),
        .valid_out(), .q(q_u13u13_w5a)
    );


    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u13u23 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u13_5a_w), .y(u23_5a_w),
        .valid_out(), .q(q_u13u23_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u23u23 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u23_5a_w), .y(u23_5a_w),
        .valid_out(), .q(q_u23u23_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u01e1 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u01_5a_w), .y(e1_5a_w),
        .valid_out(), .q(q_u01e1_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u02e2 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u02_5a_w), .y(e2_5a_w),
        .valid_out(), .q(q_u02e2_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u03e3 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u03_5a_w), .y(e3_5a_w),
        .valid_out(), .q(q_u03e3_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u12e2 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u12_5a_w), .y(e2_5a_w),
        .valid_out(), .q(q_u12e2_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u13e3 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u13_5a_w), .y(e3_5a_w),
        .valid_out(), .q(q_u13e3_w5a)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5_u23e3 (
        .clk(clk), .rst(rst), .valid_in(v5a),
        .x(u23_5a_w), .y(e3_5a_w),
        .valid_out(), .q(q_u23e3_w5a)
    );


    logic [TAG_W-1:0] tag5a_mul_d;
    logic err5a_mul_d;
    logic signed [WIDE-1:0] e0_5a_mul_d;
    logic signed [WIDE-1:0] e1_5a_mul_d;
    logic signed [WIDE-1:0] e2_5a_mul_d;
    logic signed [WIDE-1:0] e3_5a_mul_d;

    delay_line #(.W(TAG_W), .LAT(QMUL_LAT)) u_v5a_tag_dly (
        .clk(clk), .rst(rst), .din(tag5a), .dout(tag5a_mul_d)
    );

    delay_line #(.W(1), .LAT(QMUL_LAT)) u_v5a_err_dly (
        .clk(clk), .rst(rst), .din(err5a), .dout(err5a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5a_e0_dly (
        .clk(clk), .rst(rst), .din(e0_5a), .dout(e0_5a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5a_e1_dly (
        .clk(clk), .rst(rst), .din(e1_5a), .dout(e1_5a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5a_e2_dly (
        .clk(clk), .rst(rst), .din(e2_5a), .dout(e2_5a_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5a_e3_dly (
        .clk(clk), .rst(rst), .din(e3_5a), .dout(e3_5a_mul_d)
    );
    always_ff @(posedge clk) begin
        if (rst) begin
            v5a <= 1'b0; tag5a <= '0; err5a <= 1'b0;
            u01_5a <= '0; u02_5a <= '0; u03_5a <= '0;
            u12_5a <= '0; u13_5a <= '0; u23_5a <= '0;
            e0_5a <= '0; e1_5a <= '0; e2_5a <= '0; e3_5a <= '0;
            m_u01u01 <= '0; m_u02u02 <= '0; m_u03u03 <= '0; m_u02u12 <= '0; m_u03u13 <= '0; m_u03u23 <= '0;
            m_u12u12 <= '0; m_u13u13 <= '0; m_u13u23 <= '0; m_u23u23 <= '0;
            m_u01e1 <= '0; m_u02e2 <= '0; m_u03e3 <= '0; m_u12e2 <= '0; m_u13e3 <= '0; m_u23e3 <= '0;
        end else begin
            v5a <= v4; tag5a <= tag4; err5a <= err4;
            u01_5a <= u01; u02_5a <= u02; u03_5a <= u03;
            u12_5a <= u12; u13_5a <= u13; u23_5a <= u23;
            e0_5a <= e0_4; e1_5a <= e1_4; e2_5a <= e2_4; e3_5a <= e3_4;
            m_u01u01 <= '0;
            m_u02u02 <= '0;
            m_u03u03 <= '0;
            m_u02u12 <= '0;
            m_u03u13 <= '0;
            m_u03u23 <= '0;
            m_u12u12 <= '0;
            m_u13u13 <= '0;
            m_u13u23 <= '0;
            m_u23u23 <= '0;
            m_u01e1 <= '0;
            m_u02e2 <= '0;
            m_u03e3 <= '0;
            m_u12e2 <= '0;
            m_u13e3 <= '0;
            m_u23e3 <= '0;
        end
    end

    logic v5b; logic [TAG_W-1:0] tag5b; logic err5b;
    logic signed [WIDE-1:0] e0_5b;
    logic signed [WIDE-1:0] e1_5b;
    logic signed [WIDE-1:0] e2_5b;
    logic signed [WIDE-1:0] e3_5b;
    logic signed [WIDE-1:0] q_u01u01;

    logic signed [WIDE-1:0] q_u02u02;

    logic signed [WIDE-1:0] q_u03u03;

    logic signed [WIDE-1:0] q_u02u12;

    logic signed [WIDE-1:0] q_u03u13;

    logic signed [WIDE-1:0] q_u03u23;

    logic signed [WIDE-1:0] q_u12u12;

    logic signed [WIDE-1:0] q_u13u13;

    logic signed [WIDE-1:0] q_u13u23;

    logic signed [WIDE-1:0] q_u23u23;
    logic signed [WIDE-1:0] q_u01e1;
    logic signed [WIDE-1:0] q_u02e2;
    logic signed [WIDE-1:0] q_u03e3;
    logic signed [WIDE-1:0] q_u12e2;
    logic signed [WIDE-1:0] q_u13e3;
    logic signed [WIDE-1:0] q_u23e3;

    always_ff @(posedge clk) begin
        if (rst) begin
            v5b <= 1'b0; tag5b <= '0; err5b <= 1'b0;
            e0_5b <= '0; e1_5b <= '0; e2_5b <= '0; e3_5b <= '0;
            q_u01u01 <= '0; q_u02u02 <= '0; q_u03u03 <= '0; q_u02u12 <= '0; q_u03u13 <= '0; q_u03u23 <= '0;
            q_u12u12 <= '0; q_u13u13 <= '0; q_u13u23 <= '0; q_u23u23 <= '0;
            q_u01e1 <= '0; q_u02e2 <= '0; q_u03e3 <= '0; q_u12e2 <= '0; q_u13e3 <= '0; q_u23e3 <= '0;
        end else begin
            v5b   <= v5a_mul;
            tag5b <= tag5a_mul_d;
            err5b <= err5a_mul_d;

            e0_5b <= e0_5a_mul_d;
            e1_5b <= e1_5a_mul_d;
            e2_5b <= e2_5a_mul_d;
            e3_5b <= e3_5a_mul_d;

            q_u01u01 <= q_u01u01_w5a[63:0];
            q_u02u02 <= q_u02u02_w5a[63:0];
            q_u03u03 <= q_u03u03_w5a[63:0];
            q_u02u12 <= q_u02u12_w5a[63:0];
            q_u03u13 <= q_u03u13_w5a[63:0];
            q_u03u23 <= q_u03u23_w5a[63:0];
            q_u12u12 <= q_u12u12_w5a[63:0];
            q_u13u13 <= q_u13u13_w5a[63:0];
            q_u13u23 <= q_u13u23_w5a[63:0];
            q_u23u23 <= q_u23u23_w5a[63:0];

            q_u01e1 <= q_u01e1_w5a[63:0];
            q_u02e2 <= q_u02e2_w5a[63:0];
            q_u03e3 <= q_u03e3_w5a[63:0];
            q_u12e2 <= q_u12e2_w5a[63:0];
            q_u13e3 <= q_u13e3_w5a[63:0];
            q_u23e3 <= q_u23e3_w5a[63:0];
        end
    end

    logic v5c; logic [TAG_W-1:0] tag5c; logic err5c;
    logic signed [WIDE-1:0] e0_5c;
    logic signed [WIDE-1:0] e1_5c;
    logic signed [WIDE-1:0] e2_5c;
    logic signed [WIDE-1:0] e3_5c;
    logic signed [WIDE-1:0] q_u01u01_5c;

    logic signed [WIDE-1:0] q_u02u02_5c;

    logic signed [WIDE-1:0] q_u03u03_5c;
    logic signed [WIDE-1:0] q_u02u12_5c;

    logic signed [WIDE-1:0] q_u03u13_5c;

    logic signed [WIDE-1:0] q_u03u23_5c;
    logic signed [WIDE-1:0] q_u12u12_5c;

    logic signed [WIDE-1:0] q_u13u13_5c;

    logic signed [WIDE-1:0] q_u13u23_5c;

    logic signed [WIDE-1:0] q_u23u23_5c;
    logic signed [WIDE-1:0] q_u01e1_5c;
    logic signed [WIDE-1:0] q_u02e2_5c;
    logic signed [WIDE-1:0] q_u03e3_5c;
    logic signed [WIDE-1:0] q_u12e2_5c;
    logic signed [WIDE-1:0] q_u13e3_5c;
    logic signed [WIDE-1:0] q_u23e3_5c;
    logic signed [127:0] m_w00_1,m_w00_2,m_w00_3,m_w01_1,m_w01_2,m_w02_1,m_w11_1,m_w11_2,m_w12_1,m_w22_1;

    logic signed [WIDE-1:0] q_u01u01_5c_w;
    logic signed [WIDE-1:0] q_u02u02_5c_w;
    logic signed [WIDE-1:0] q_u03u03_5c_w;
    logic signed [WIDE-1:0] q_u02u12_5c_w;
    logic signed [WIDE-1:0] q_u03u13_5c_w;
    logic signed [WIDE-1:0] q_u03u23_5c_w;
    logic signed [WIDE-1:0] q_u12u12_5c_w;
    logic signed [WIDE-1:0] q_u13u13_5c_w;
    logic signed [WIDE-1:0] q_u13u23_5c_w;
    logic signed [WIDE-1:0] q_u23u23_5c_w;

    logic signed [WIDE-1:0] e1_5c_w;
    logic signed [WIDE-1:0] e2_5c_w;
    logic signed [WIDE-1:0] e3_5c_w;

    assign q_u01u01_5c_w = sext64(q_u01u01_5c);
    assign q_u02u02_5c_w = sext64(q_u02u02_5c);
    assign q_u03u03_5c_w = sext64(q_u03u03_5c);
    assign q_u02u12_5c_w = sext64(q_u02u12_5c);
    assign q_u03u13_5c_w = sext64(q_u03u13_5c);
    assign q_u03u23_5c_w = sext64(q_u03u23_5c);
    assign q_u12u12_5c_w = sext64(q_u12u12_5c);
    assign q_u13u13_5c_w = sext64(q_u13u13_5c);
    assign q_u13u23_5c_w = sext64(q_u13u23_5c);
    assign q_u23u23_5c_w = sext64(q_u23u23_5c);

    assign e1_5c_w = sext64(e1_5c);
    assign e2_5c_w = sext64(e2_5c);
    assign e3_5c_w = sext64(e3_5c);

    logic v5c_mul;

    logic signed [WIDE-1:0] q_w00_1_w5c;
    logic signed [WIDE-1:0] q_w00_2_w5c;
    logic signed [WIDE-1:0] q_w00_3_w5c;
    logic signed [WIDE-1:0] q_w01_1_w5c;
    logic signed [WIDE-1:0] q_w01_2_w5c;
    logic signed [WIDE-1:0] q_w02_1_w5c;
    logic signed [WIDE-1:0] q_w11_1_w5c;
    logic signed [WIDE-1:0] q_w11_2_w5c;
    logic signed [WIDE-1:0] q_w12_1_w5c;
    logic signed [WIDE-1:0] q_w22_1_w5c;

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w00_1 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u01u01_5c_w), .y(e1_5c_w),
        .valid_out(v5c_mul), .q(q_w00_1_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w00_2 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u02u02_5c_w), .y(e2_5c_w),
        .valid_out(), .q(q_w00_2_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w00_3 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u03u03_5c_w), .y(e3_5c_w),
        .valid_out(), .q(q_w00_3_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w01_1 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u02u12_5c_w), .y(e2_5c_w),
        .valid_out(), .q(q_w01_1_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w01_2 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u03u13_5c_w), .y(e3_5c_w),
        .valid_out(), .q(q_w01_2_w5c)
    );


    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w02_1 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u03u23_5c_w), .y(e3_5c_w),
        .valid_out(), .q(q_w02_1_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w11_1 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u12u12_5c_w), .y(e2_5c_w),
        .valid_out(), .q(q_w11_1_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w11_2 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u13u13_5c_w), .y(e3_5c_w),
        .valid_out(), .q(q_w11_2_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w12_1 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u13u23_5c_w), .y(e3_5c_w),
        .valid_out(), .q(q_w12_1_w5c)
    );

    qmul_s96_pipe16_q32 #(.W(WIDE)) u_qmul5c_w22_1 (
        .clk(clk), .rst(rst), .valid_in(v5c),
        .x(q_u23u23_5c_w), .y(e3_5c_w),
        .valid_out(), .q(q_w22_1_w5c)
    );


    logic [TAG_W-1:0] tag5c_mul_d;
    logic err5c_mul_d;

    logic signed [WIDE-1:0] e0_5c_mul_d;
    logic signed [WIDE-1:0] e1_5c_mul_d;
    logic signed [WIDE-1:0] e2_5c_mul_d;
    logic signed [WIDE-1:0] e3_5c_mul_d;

    logic signed [WIDE-1:0] q_u01e1_5c_mul_d;
    logic signed [WIDE-1:0] q_u02e2_5c_mul_d;
    logic signed [WIDE-1:0] q_u03e3_5c_mul_d;
    logic signed [WIDE-1:0] q_u12e2_5c_mul_d;
    logic signed [WIDE-1:0] q_u13e3_5c_mul_d;
    logic signed [WIDE-1:0] q_u23e3_5c_mul_d;

    delay_line #(.W(TAG_W), .LAT(QMUL_LAT)) u_v5c_tag_dly (
        .clk(clk), .rst(rst), .din(tag5c), .dout(tag5c_mul_d)
    );

    delay_line #(.W(1), .LAT(QMUL_LAT)) u_v5c_err_dly (
        .clk(clk), .rst(rst), .din(err5c), .dout(err5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_e0_dly (
        .clk(clk), .rst(rst), .din(e0_5c), .dout(e0_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_e1_dly (
        .clk(clk), .rst(rst), .din(e1_5c), .dout(e1_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_e2_dly (
        .clk(clk), .rst(rst), .din(e2_5c), .dout(e2_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_e3_dly (
        .clk(clk), .rst(rst), .din(e3_5c), .dout(e3_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_q_u01e1_dly (
        .clk(clk), .rst(rst), .din(q_u01e1_5c), .dout(q_u01e1_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_q_u02e2_dly (
        .clk(clk), .rst(rst), .din(q_u02e2_5c), .dout(q_u02e2_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_q_u03e3_dly (
        .clk(clk), .rst(rst), .din(q_u03e3_5c), .dout(q_u03e3_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_q_u12e2_dly (
        .clk(clk), .rst(rst), .din(q_u12e2_5c), .dout(q_u12e2_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_q_u13e3_dly (
        .clk(clk), .rst(rst), .din(q_u13e3_5c), .dout(q_u13e3_5c_mul_d)
    );

    delay_line #(.W(WIDE), .LAT(QMUL_LAT)) u_v5c_q_u23e3_dly (
        .clk(clk), .rst(rst), .din(q_u23e3_5c), .dout(q_u23e3_5c_mul_d)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            v5c <= 1'b0; tag5c <= '0; err5c <= 1'b0;
            e0_5c <= '0; e1_5c <= '0; e2_5c <= '0; e3_5c <= '0;
            q_u01u01_5c <= '0; q_u02u02_5c <= '0; q_u03u03_5c <= '0;
            q_u02u12_5c <= '0; q_u03u13_5c <= '0; q_u03u23_5c <= '0;
            q_u12u12_5c <= '0; q_u13u13_5c <= '0; q_u13u23_5c <= '0; q_u23u23_5c <= '0;
            q_u01e1_5c <= '0; q_u02e2_5c <= '0; q_u03e3_5c <= '0; q_u12e2_5c <= '0; q_u13e3_5c <= '0; q_u23e3_5c <= '0;
            m_w00_1 <= '0; m_w00_2 <= '0; m_w00_3 <= '0; m_w01_1 <= '0; m_w01_2 <= '0;
            m_w02_1 <= '0; m_w11_1 <= '0; m_w11_2 <= '0; m_w12_1 <= '0; m_w22_1 <= '0;
        end else begin
            v5c <= v5b; tag5c <= tag5b; err5c <= err5b;
            e0_5c <= e0_5b; e1_5c <= e1_5b; e2_5c <= e2_5b; e3_5c <= e3_5b;
            q_u01u01_5c <= q_u01u01; q_u02u02_5c <= q_u02u02; q_u03u03_5c <= q_u03u03;
            q_u02u12_5c <= q_u02u12; q_u03u13_5c <= q_u03u13; q_u03u23_5c <= q_u03u23;
            q_u12u12_5c <= q_u12u12; q_u13u13_5c <= q_u13u13; q_u13u23_5c <= q_u13u23; q_u23u23_5c <= q_u23u23;
            q_u01e1_5c <= q_u01e1; q_u02e2_5c <= q_u02e2; q_u03e3_5c <= q_u03e3;
            q_u12e2_5c <= q_u12e2; q_u13e3_5c <= q_u13e3; q_u23e3_5c <= q_u23e3;
            m_w00_1 <= '0;
            m_w00_2 <= '0;
            m_w00_3 <= '0;
            m_w01_1 <= '0;
            m_w01_2 <= '0;
            m_w02_1 <= '0;
            m_w11_1 <= '0;
            m_w11_2 <= '0;
            m_w12_1 <= '0;
            m_w22_1 <= '0;
        end
    end

    logic v5d; logic [TAG_W-1:0] tag5d; logic err5d;
    logic signed [WIDE-1:0] e0_5d;
    logic signed [WIDE-1:0] e1_5d;
    logic signed [WIDE-1:0] e2_5d;
    logic signed [WIDE-1:0] e3_5d;
    logic signed [WIDE-1:0] q_u01e1_5d;
    logic signed [WIDE-1:0] q_u02e2_5d;
    logic signed [WIDE-1:0] q_u03e3_5d;
    logic signed [WIDE-1:0] q_u12e2_5d;
    logic signed [WIDE-1:0] q_u13e3_5d;
    logic signed [WIDE-1:0] q_u23e3_5d;
    logic signed [63:0] w00_1,w00_2,w00_3,w01_1,w01_2,w02_1,w11_1,w11_2,w12_1,w22_1;

    always_ff @(posedge clk) begin
        if (rst) begin
            v5d <= 1'b0; tag5d <= '0; err5d <= 1'b0;
            e0_5d <= '0; e1_5d <= '0; e2_5d <= '0; e3_5d <= '0;
            q_u01e1_5d <= '0; q_u02e2_5d <= '0; q_u03e3_5d <= '0; q_u12e2_5d <= '0; q_u13e3_5d <= '0; q_u23e3_5d <= '0;
            w00_1 <= '0; w00_2 <= '0; w00_3 <= '0; w01_1 <= '0; w01_2 <= '0; w02_1 <= '0;
            w11_1 <= '0; w11_2 <= '0; w12_1 <= '0; w22_1 <= '0;
        end else begin
            v5d   <= v5c_mul;
            tag5d <= tag5c_mul_d;
            err5d <= err5c_mul_d;

            e0_5d <= e0_5c_mul_d;
            e1_5d <= e1_5c_mul_d;
            e2_5d <= e2_5c_mul_d;
            e3_5d <= e3_5c_mul_d;

            q_u01e1_5d <= q_u01e1_5c_mul_d;
            q_u02e2_5d <= q_u02e2_5c_mul_d;
            q_u03e3_5d <= q_u03e3_5c_mul_d;
            q_u12e2_5d <= q_u12e2_5c_mul_d;
            q_u13e3_5d <= q_u13e3_5c_mul_d;
            q_u23e3_5d <= q_u23e3_5c_mul_d;

            w00_1 <= q_w00_1_w5c[63:0];
            w00_2 <= q_w00_2_w5c[63:0];
            w00_3 <= q_w00_3_w5c[63:0];
            w01_1 <= q_w01_1_w5c[63:0];
            w01_2 <= q_w01_2_w5c[63:0];
            w02_1 <= q_w02_1_w5c[63:0];
            w11_1 <= q_w11_1_w5c[63:0];
            w11_2 <= q_w11_2_w5c[63:0];
            w12_1 <= q_w12_1_w5c[63:0];
            w22_1 <= q_w22_1_w5c[63:0];
        end
    end

    logic v5e; logic [TAG_W-1:0] tag5e; logic err5e;
    logic signed [63:0] b00_s0,b00_s1,b01_s0,b01_s1,b02_s0,b11_s0,b11_s1,b12_s0;
    logic signed [63:0] b03_e,b13_e,b22_s0,b23_e,b33_e;

    always_ff @(posedge clk) begin
        if (rst) begin
            v5e <= 1'b0; tag5e <= '0; err5e <= 1'b0;
            b00_s0 <= '0; b00_s1 <= '0; b01_s0 <= '0; b01_s1 <= '0; b02_s0 <= '0;
            b11_s0 <= '0; b11_s1 <= '0; b12_s0 <= '0;
            b03_e <= '0; b13_e <= '0; b22_s0 <= '0; b23_e <= '0; b33_e <= '0;
        end else begin
            v5e <= v5d; tag5e <= tag5d; err5e <= err5d;
            b00_s0 <= e0_5d + w00_1;
            b00_s1 <= w00_2 + w00_3;
            b01_s0 <= q_u01e1_5d + w01_1;
            b01_s1 <= w01_2;
            b02_s0 <= q_u02e2_5d + w02_1;
            b03_e  <= q_u03e3_5d;
            b11_s0 <= e1_5d + w11_1;
            b11_s1 <= w11_2;
            b12_s0 <= q_u12e2_5d + w12_1;
            b13_e  <= q_u13e3_5d;
            b22_s0 <= e2_5d + w22_1;
            b23_e  <= q_u23e3_5d;
            b33_e  <= e3_5d;
        end
    end

    logic v5; logic [TAG_W-1:0] tag5; logic err5;
    logic signed [63:0] b00,b01,b02,b03,b11,b12,b13,b22,b23,b33;

    always_ff @(posedge clk) begin
        if (rst) begin
            v5 <= 1'b0; tag5 <= '0; err5 <= 1'b0;
            b00 <= '0; b01 <= '0; b02 <= '0; b03 <= '0; b11 <= '0; b12 <= '0; b13 <= '0; b22 <= '0; b23 <= '0; b33 <= '0;
        end else begin
            v5 <= v5e; tag5 <= tag5e; err5 <= err5e;
            b00 <= b00_s0 + b00_s1;
            b01 <= b01_s0 + b01_s1;
            b02 <= b02_s0;
            b03 <= b03_e;
            b11 <= b11_s0 + b11_s1;
            b12 <= b12_s0;
            b13 <= b13_e;
            b22 <= b22_s0;
            b23 <= b23_e;
            b33 <= b33_e;
        end
    end
    always_comb begin
        inv_word = '0;
        inv_word[64*(4*0+0)+:64]=b00; inv_word[64*(4*0+1)+:64]=b01; inv_word[64*(4*0+2)+:64]=b02; inv_word[64*(4*0+3)+:64]=b03;
        inv_word[64*(4*1+0)+:64]=b01; inv_word[64*(4*1+1)+:64]=b11; inv_word[64*(4*1+2)+:64]=b12; inv_word[64*(4*1+3)+:64]=b13;
        inv_word[64*(4*2+0)+:64]=b02; inv_word[64*(4*2+1)+:64]=b12; inv_word[64*(4*2+2)+:64]=b22; inv_word[64*(4*2+3)+:64]=b23;
        inv_word[64*(4*3+0)+:64]=b03; inv_word[64*(4*3+1)+:64]=b13; inv_word[64*(4*3+2)+:64]=b23; inv_word[64*(4*3+3)+:64]=b33;
    end

     
// ============================================================
localparam int OUT_VALID_FIX_LAT = 89;


// ============================================================
// Final output: direct from final registered stage.
//
// ============================================================
assign valid_out = v5;
assign tag_out   = tag5;
assign error_out = v5 && err5;



   
endmodule
