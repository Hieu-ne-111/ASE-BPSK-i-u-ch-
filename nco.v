module nco #(
    parameter PHASE_WIDTH = 32,
    parameter LUT_BITS = 8
)(
    input clk,
    input rst,
    input [PHASE_WIDTH-1:0] phase_inc,
    output reg signed [15:0] sin_out,
    output reg signed [15:0] cos_out
);
    reg [PHASE_WIDTH-1:0] phase;
    reg signed [15:0] sin_lut [0:255];

    always @(posedge clk or posedge rst) begin
        if (rst)
            phase <= 0;
        else
            phase <= phase + phase_inc;
    end

    wire [7:0] addr = phase[PHASE_WIDTH-1 -: LUT_BITS];
    wire [7:0] addr_cos = addr + 8'd64; 

    initial begin
        $readmemh("sin_lut.mem", sin_lut);
    end

    always @(posedge clk) begin
        sin_out <= sin_lut[addr];
        cos_out <= sin_lut[addr_cos];
    end
endmodule