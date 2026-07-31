module bpsk_modulator(
    input clk,
    input rst,
    input data_in, 
    input signed [15:0] carrier,
    output reg signed [15:0] mod_out
);
    always @(posedge clk) begin
        if (data_in == 1'b0)
            mod_out <= -carrier;
        else
            mod_out <= carrier;
    end
endmodule