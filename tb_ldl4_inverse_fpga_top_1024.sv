`timescale 1ns/1ps

module tb_ldl4_inverse_fpga_top_1024;

    localparam int DEPTH   = 1024;
    localparam int ADDR_W  = 10;
    localparam int DIV_LAT = 129;

    localparam string INPUT_FILE  = "A_full_matrix_1024.mem";
    localparam string OUTPUT_FILE = "Ainv_full_matrix_out_from_top.mem";

    logic clk;
    logic rst;
    logic enable;

    logic error_seen;

    logic              input_read_pulse;
    logic [ADDR_W-1:0] input_read_addr;

    logic              output_write_pulse;
    logic [ADDR_W-1:0] output_write_addr;

    logic [1023:0] A_saved [0:DEPTH-1];

    int cycle_count;
    int out_count;
    int first_out_cycle;
    int last_out_cycle;
    bit gap_error;

    real A_real [0:3][0:3];
    real B_real [0:3][0:3];
    real P_real [0:3][0:3];

    real err;
    real max_abs_err;
    int  worst_addr;
    int  worst_i;
    int  worst_j;

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    function automatic real q32_to_real(input logic signed [63:0] x);
        longint signed tmp;
        begin
            tmp = x;
            q32_to_real = real'(tmp) / 4294967296.0;
        end
    endfunction

    function automatic real get_elem_real(input logic [1023:0] w, input int i, input int j);
        logic signed [63:0] q;
        begin
            q = w[64*(4*i+j) +: 64];
            get_elem_real = q32_to_real(q);
        end
    endfunction

    ldl4_inverse_fpga_top #(
        .DEPTH(DEPTH),
        .ADDR_W(ADDR_W),
        .DIV_LAT(DIV_LAT),
        .INPUT_FILE(INPUT_FILE)
    ) dut (
        .clk(clk),
        .rst(rst),
        .enable(enable),

        .error_seen(error_seen),

        .input_read_pulse(input_read_pulse),
        .input_read_addr(input_read_addr),

        .output_write_pulse(output_write_pulse),
        .output_write_addr(output_write_addr)
    );

    always_ff @(posedge clk) begin
        if (rst)
            cycle_count <= 0;
        else
            cycle_count <= cycle_count + 1;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            out_count       <= 0;
            first_out_cycle <= -1;
            last_out_cycle  <= -1;
            gap_error       <= 1'b0;
        end else begin
            if (output_write_pulse) begin
                if (out_count == 0) begin
                    first_out_cycle <= cycle_count;
                end else begin
                    if (cycle_count != last_out_cycle + 1) begin
                        gap_error <= 1'b1;
                    end
                end

                last_out_cycle <= cycle_count;
                out_count      <= out_count + 1;

                if ((output_write_addr < 8) || (output_write_addr >= DEPTH-8)) begin
                    $display("OUTPUT cycle=%0d addr=%0d",
                             cycle_count, output_write_addr);
                end
            end
        end
    end

    initial begin
        int i;
        int j;
        int k;
        int addr;

        logic [1023:0] Aword;
        logic [1023:0] Bword;

        rst    = 1'b1;
        enable = 1'b0;

        max_abs_err = 0.0;
        worst_addr  = -1;
        worst_i     = -1;
        worst_j     = -1;

        // Load same input file into TB reference array for checking.
        // The DUT input RAM separately loads the same file through INIT_FILE.
        $readmemh(INPUT_FILE, A_saved);

        repeat (5) @(posedge clk);
        rst = 1'b0;
        repeat (3) @(posedge clk);

        $display("====================================================");
        $display("Testing final top module: ldl4_inverse_fpga_top");
        $display("Input RAM INIT_FILE = %s", INPUT_FILE);
        $display("Launching %0d matrices.", DEPTH);
        $display("====================================================");

        enable = 1'b1;
        repeat (DEPTH) @(posedge clk);
        enable = 1'b0;

        wait (out_count == DEPTH);

        repeat (5) @(posedge clk);

        // Dump output RAM inside final top.
        $writememh(OUTPUT_FILE, dut.u_output_ram.mem);
        $display("Wrote output inverse RAM to %s", OUTPUT_FILE);

        for (addr = 0; addr < DEPTH; addr = addr + 1) begin
            Aword = A_saved[addr];
            Bword = dut.u_output_ram.mem[addr];

            for (i = 0; i < 4; i = i + 1) begin
                for (j = 0; j < 4; j = j + 1) begin
                    A_real[i][j] = get_elem_real(Aword, i, j);
                    B_real[i][j] = get_elem_real(Bword, i, j);
                end
            end

            for (i = 0; i < 4; i = i + 1) begin
                for (j = 0; j < 4; j = j + 1) begin
                    P_real[i][j] = 0.0;
                    for (k = 0; k < 4; k = k + 1) begin
                        P_real[i][j] = P_real[i][j] + A_real[i][k] * B_real[k][j];
                    end

                    if (i == j)
                        err = P_real[i][j] - 1.0;
                    else
                        err = P_real[i][j];

                    if (err < 0.0)
                        err = -err;

                    if (err > max_abs_err) begin
                        max_abs_err = err;
                        worst_addr  = addr;
                        worst_i     = i;
                        worst_j     = j;
                    end
                end
            end
        end

        $display("====================================================");
        $display("out_count       = %0d", out_count);
        $display("first_out_cycle = %0d", first_out_cycle);
        $display("last_out_cycle  = %0d", last_out_cycle);
        $display("latency cycles  = %0d", first_out_cycle - 1);
        $display("gap_error       = %0d", gap_error);
        $display("error_seen      = %0d", error_seen);
        $display("max_abs_err(A*Ainv-I) = %0.12f", max_abs_err);
        $display("worst_addr      = %0d", worst_addr);
        $display("worst entry     = (%0d,%0d)", worst_i, worst_j);

        if (gap_error) begin
            $display("FAIL: output is not one inverse per clock.");
            $fatal;
        end

        if (error_seen) begin
            $display("FAIL: core error asserted.");
            $fatal;
        end

        if (max_abs_err > 1.0e-5) begin
            $display("FAIL: A*Ainv is not accurate to 5 decimal places.");
            $fatal;
        end

        $display("PASS: final top gives one inverse matrix per clock after pipeline fill.");
        $display("PASS: final top A*Ainv is accurate to 5 decimal places for all 1024 matrices.");
        $display("====================================================");

        $finish;
    end

endmodule
