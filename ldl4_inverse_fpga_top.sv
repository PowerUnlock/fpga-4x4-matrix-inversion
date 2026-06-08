`timescale 1ns/1ps

// ================================================================
// FINAL FPGA TOP MODULE
// ================================================================
// This is the module you should set as the Quartus top-level entity.
//
// It has no 1024-bit external matrix pins.
//
// Internally:
//
//     input RAM  ---> realtime inverse engine ---> output RAM
//
// One complete 4x4 matrix is stored as one 1024-bit RAM word:
//     16 entries × 64 bits = 1024 bits
//
// Packing:
//     word[64*(4*i+j) +: 64] = A[i][j]
//
// The input RAM may be initialized using A_full_matrix.mem.
// The output RAM stores the inverse matrices.
//
// ================================================================

module ldl4_inverse_fpga_top #(
    parameter int DEPTH   = 1024,
    parameter int ADDR_W  = 10,
    parameter int DIV_LAT = 129,

    // Input memory initialization file.
    // This is like your FIR coefficient memory initialization.
    parameter string INPUT_FILE = "A_full_matrix_1024.mem"
)(
    input  logic clk,
    input  logic rst,

    // Keep enable = 1 to process one matrix every clock.
    input  logic enable,

    // Error flag from inverse core.
    output logic error_seen,

    // Small debug/status outputs only.
    // These are safe as FPGA pins if needed.
    output logic              input_read_pulse,
    output logic [ADDR_W-1:0] input_read_addr,

    output logic              output_write_pulse,
    output logic [ADDR_W-1:0] output_write_addr
);

    // ============================================================
    // Internal connection wires
    // ============================================================

    // Input RAM -> engine
    logic              in_rd_en;
    logic [ADDR_W-1:0] in_rd_addr;
    logic [1023:0]     in_rd_data;

    // Engine -> output RAM
    logic              out_wr_en;
    logic [ADDR_W-1:0] out_wr_addr;
    logic [1023:0]     out_wr_data;

    // Unused output RAM read port
    logic [1023:0]     unused_out_rd_data;

    // ============================================================
    // Input matrix RAM
    // ============================================================
    // This RAM stores input matrices.
    //
    // Each address contains one complete 4x4 matrix.
    //
    // The file A_full_matrix.mem initializes this RAM.
    // Each line of A_full_matrix.mem must be one 1024-bit hex word.
    // ============================================================

    matrix_ram_1024 #(
        .DEPTH    (DEPTH),
        .ADDR_W   (ADDR_W),
        .INIT_FILE(INPUT_FILE)
    ) u_input_ram (
        .clk    (clk),

        // Read port connected to inverse engine
        .rd_en  (in_rd_en),
        .rd_addr(in_rd_addr),
        .rd_data(in_rd_data),

        // Input RAM is read-only in this top
        .wr_en  (1'b0),
        .wr_addr('0),
        .wr_data('0)
    );

    // ============================================================
    // Realtime inverse engine
    // ============================================================
    // This block reads one 1024-bit matrix word every clock when
    // enable = 1.
    //
    // After pipeline latency, it writes one 1024-bit inverse matrix
    // word every clock.
    // ============================================================

    ldl4_inverse_engine_realtime_ram_q3232 #(
        .ADDR_W (ADDR_W),
        .DIV_LAT(DIV_LAT)
    ) u_inverse_engine (
        .clk       (clk),
        .rst       (rst),

        .enable    (enable),
        .error_seen(error_seen),

        // Input RAM read interface
        .in_rd_en  (in_rd_en),
        .in_rd_addr(in_rd_addr),
        .in_rd_data(in_rd_data),

        // Output RAM write interface
        .out_wr_en  (out_wr_en),
        .out_wr_addr(out_wr_addr),
        .out_wr_data(out_wr_data)
    );

    // ============================================================
    // Output inverse RAM
    // ============================================================
    // This RAM stores inverse matrices.
    //
    // Each address contains one complete inverse 4x4 matrix.
    //
    // The inverse of input RAM address k is written to output RAM
    // address k.
    // ============================================================

    matrix_ram_1024 #(
        .DEPTH    (DEPTH),
        .ADDR_W   (ADDR_W),
        .INIT_FILE("")
    ) u_output_ram (
        .clk    (clk),

        // Read port unused in this FPGA top.
        // Use SignalTap/JTAG/Avalon later to inspect this RAM.
        .rd_en  (1'b0),
        .rd_addr('0),
        .rd_data(unused_out_rd_data),

        // Write port connected to inverse engine
        .wr_en  (out_wr_en),
        .wr_addr(out_wr_addr),
        .wr_data(out_wr_data)
    );

    // ============================================================
    // Small debug/status assignments
    // ============================================================

    assign input_read_pulse   = in_rd_en;
    assign input_read_addr    = in_rd_addr;

    assign output_write_pulse = out_wr_en;
    assign output_write_addr  = out_wr_addr;

endmodule
