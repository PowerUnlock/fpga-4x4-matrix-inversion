`timescale 1ns/1ps

module matrix_ram_1024 #(
    parameter int DEPTH  = 1024,
    parameter int ADDR_W = 10,
    parameter string INIT_FILE = ""
)(
    input  logic clk,

    // Read port
    input  logic              rd_en,
    input  logic [ADDR_W-1:0] rd_addr,
    output logic [1023:0]     rd_data,

    // Write port
    input  logic              wr_en,
    input  logic [ADDR_W-1:0] wr_addr,
    input  logic [1023:0]     wr_data
);

    logic [1023:0] mem [0:DEPTH-1];

    initial begin
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    always_ff @(posedge clk) begin
        if (rd_en) begin
            rd_data <= mem[rd_addr];
        end

        if (wr_en) begin
            mem[wr_addr] <= wr_data;
        end
    end

endmodule
