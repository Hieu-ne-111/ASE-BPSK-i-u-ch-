module prbs_generator (
    input wire clk,
    input wire rst,
    input wire enable,
    output reg data_out
);
    reg [7:0] lfsr;
    wire feedback = lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3];

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            lfsr <= 8'hFF; 
            data_out <= 1'b0;
        end else if (enable) begin
            lfsr <= {lfsr[6:0], feedback};
            data_out <= lfsr[7];
        end
    end
endmodule