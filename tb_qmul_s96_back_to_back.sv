`timescale 1ns/1ps

module tb_qmul_s96_back_to_back;

    localparam int W = 96;
    localparam int FRAC = 32;
    localparam int NTEST = 500;

    logic clk, rst, valid_in;
    logic signed [W-1:0] x, y;
    logic valid_out;
    logic signed [W-1:0] q;

    qmul_s96_pipe16_q32 dut (
        .clk(clk), .rst(rst), .valid_in(valid_in),
        .x(x), .y(y), .valid_out(valid_out), .q(q)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    function automatic signed [W-1:0] q32_from_int(input longint signed v);
        begin
            q32_from_int = {{(W-64){v[63]}}, v};
        end
    endfunction

    function automatic real q32_to_real(input signed [W-1:0] val);
        begin
            q32_to_real = $itor(val) / (2.0 ** FRAC);
        end
    endfunction

    logic signed [W-1:0] x_mem [0:NTEST-1];
    logic signed [W-1:0] y_mem [0:NTEST-1];
    logic signed [W-1:0] exp_mem [0:NTEST-1];

    int launch_count, out_count, cycle, error_count;
    int latency_first;
    real got_r, exp_r, err_r;

    function automatic logic signed [W-1:0] ref_mul_q32(
        input logic signed [W-1:0] aa,
        input logic signed [W-1:0] bb
    );
        logic signed [2*W-1:0] prod;
        begin
            prod = aa * bb;
            ref_mul_q32 = prod >>> FRAC;
        end
    endfunction

    initial begin
        rst = 1'b1;
        valid_in = 1'b0;
        x = '0;
        y = '0;
        cycle = 0;
        launch_count = 0;
        out_count = 0;
        error_count = 0;
        latency_first = -1;

        // Deterministic signed Q32.32 style values.
        for (int i = 0; i < NTEST; i++) begin
            longint signed xi;
            longint signed yi;

            // Values around roughly [-20, +20] in Q32.32.
            xi = (($signed(i * 1234567 + 987654321) % 40) - 20);
            yi = (($signed(i * 7654321 + 123456789) % 40) - 20);

            // Add fractional-looking bits.
            xi = (xi <<< FRAC) + (i * 100003);
            yi = (yi <<< FRAC) - (i * 77777);

            x_mem[i] = q32_from_int(xi);
            y_mem[i] = q32_from_int(yi);
            exp_mem[i] = ref_mul_q32(x_mem[i], y_mem[i]);
        end

        repeat (5) @(posedge clk);
        rst = 1'b0;

        // Launch NTEST inputs on consecutive clocks.
        for (int i = 0; i < NTEST; i++) begin
            @(posedge clk);
            valid_in <= 1'b1;
            x <= x_mem[i];
            y <= y_mem[i];
            launch_count++;
        end

        @(posedge clk);
        valid_in <= 1'b0;
        x <= '0;
        y <= '0;

        wait(out_count == NTEST);

        $display("========================================");
        $display("QMUL BACK-TO-BACK SUMMARY");
        $display("launch_count = %0d", launch_count);
        $display("out_count    = %0d", out_count);
        $display("first_latency= %0d", latency_first);
        $display("error_count  = %0d", error_count);
        if (error_count == 0)
            $display("PASS: qmul preserves order and value for back-to-back inputs.");
        else
            $display("FAIL: qmul back-to-back mismatch.");
        $display("========================================");

        $finish;
    end

    always @(posedge clk) begin
        if (!rst)
            cycle <= cycle + 1;

        if (!rst && valid_out) begin
            if (out_count == 0)
                latency_first = cycle - 1; // approximate from first launch after reset

            if (q !== exp_mem[out_count]) begin
                got_r = q32_to_real(q);
                exp_r = q32_to_real(exp_mem[out_count]);
                err_r = (got_r > exp_r) ? (got_r-exp_r) : (exp_r-got_r);

                if (error_count < 20) begin
                    $display("QMUL_MISMATCH idx=%0d cycle=%0d got=%0d exp=%0d got_r=%.12f exp_r=%.12f err=%.12e",
                             out_count, cycle, q, exp_mem[out_count], got_r, exp_r, err_r);
                end
                error_count++;
            end

            out_count++;
        end
    end

endmodule
