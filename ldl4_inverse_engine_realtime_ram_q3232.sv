`timescale 1ns/1ps

module ldl4_inverse_engine_realtime_ram_q3232 #(
    parameter int ADDR_W  = 10,
    parameter int DIV_LAT = 129
)(
    input  logic clk,
    input  logic rst,

    input  logic enable,

    output logic error_seen,

    // Input RAM/source read interface
    output logic              in_rd_en,
    output logic [ADDR_W-1:0] in_rd_addr,
    input  logic [1023:0]     in_rd_data,

    // Output RAM/sink write interface
    output logic              out_wr_en,
    output logic [ADDR_W-1:0] out_wr_addr,
    output logic [1023:0]     out_wr_data
);

    logic [ADDR_W-1:0] rd_addr;
    //logic [ADDR_W-1:0] wr_addr;

    // RAM read latency alignment
    logic              rd_en_d;
    logic [ADDR_W-1:0] rd_addr_d;

    logic              core_valid_in;
    logic [ADDR_W-1:0] core_tag_in;
    logic [1023:0]     core_a_word;

    logic              core_valid_out;
    logic [ADDR_W-1:0] core_tag_out;
    logic [1023:0]     core_inv_word;
    logic              core_error;

    ldl4_ldl_closedform_core_wide_q3232 #(
        .DIV_LAT(DIV_LAT),
        .TAG_W(ADDR_W),
        .WIDE(96)
    ) u_core (
        .clk       (clk),
        .rst       (rst),

        .valid_in  (core_valid_in),
        .tag_in    (core_tag_in),
        .a_word    (core_a_word),

        .valid_out (core_valid_out),
        .tag_out   (core_tag_out),
        .inv_word  (core_inv_word),
        .error_out (core_error)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            rd_addr       <= '0;
            //wr_addr       <= '0;

            in_rd_en      <= 1'b0;
            in_rd_addr    <= '0;

            rd_en_d       <= 1'b0;
            rd_addr_d     <= '0;

            core_valid_in <= 1'b0;
            core_tag_in   <= '0;
            core_a_word   <= '0;

            out_wr_en     <= 1'b0;
            out_wr_addr   <= '0;
            out_wr_data   <= '0;

            error_seen    <= 1'b0;
        end else begin
            in_rd_en      <= 1'b0;
            core_valid_in <= 1'b0;
            out_wr_en     <= 1'b0;

            // ====================================================
            // READ ONE MATRIX EVERY CLOCK WHEN enable = 1
            // ====================================================
            if (enable) begin
                in_rd_en   <= 1'b1;
                in_rd_addr <= rd_addr;
                rd_addr    <= rd_addr + 1'b1;
            end

            // ====================================================
            // ONE-CYCLE SYNCHRONOUS RAM READ ALIGNMENT
            // ====================================================
            rd_en_d   <= in_rd_en;
            rd_addr_d <= in_rd_addr;

            if (rd_en_d) begin
                core_valid_in <= 1'b1;
                core_tag_in   <= rd_addr_d;
                core_a_word   <= in_rd_data;
            end

            // ====================================================
            // WRITE ONE INVERSE EVERY CLOCK AFTER PIPELINE FILL
            // ====================================================
            if (core_valid_out) begin
                out_wr_en   <= 1'b1;
                out_wr_addr <= core_tag_out;
                out_wr_data <= core_inv_word;

                error_seen <= error_seen | core_error;
            end
        end
    end

endmodule
