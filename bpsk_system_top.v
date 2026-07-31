module bpsk_system_top (
    input wire CLOCK_50,
    input wire [3:0] KEY,
    input wire [9:0] SW,

    // Khai báo inout cho bus HSMC để tiện map chân hỗn hợp
    inout wire [16:0] HSMC_TX_D_P,
    inout wire [16:0] HSMC_TX_D_N,
    input wire [2:0] HSMC_D, 
    
    output wire HSMC_CLKOUT_P1, // Cấp Clock cho DAC
    input wire HSMC_CLKIN_P2,   // Nhận Clock từ ADC
	 
	 input wire [13:0] ADC_A_DATA,

    output wire [9:0] LEDR
);

    wire sys_rst = ~KEY[0]; // Active High Reset
    wire tx_enable = SW[0];

    // ----------------------------------------------------
    // BỘ TẠO BAUD RATE: 500 bps (Để quan sát rõ trên Oscilo)
    // 50,000,000 / 500 = 100,000 chu kỳ
    // ----------------------------------------------------
    reg [16:0] baud_counter;
    wire baud_tick;

    always @(posedge CLOCK_50 or posedge sys_rst) begin
        if (sys_rst)
            baud_counter <= 17'd0;
        else if (baud_counter == 17'd99999)
            baud_counter <= 17'd0;
        else
            baud_counter <= baud_counter + 1;
    end
    assign baud_tick = (baud_counter == 17'd99999) & tx_enable;

    // ----------------------------------------------------
    // KHỐI PHÁT (TX)
    // ----------------------------------------------------
    wire data_to_send;
    wire signed [15:0] carrier_wave;
    wire signed [15:0] sin_wave;
    wire signed [15:0] tx_out;

    prbs_generator u_prbs (
        .clk(CLOCK_50),
        .rst(sys_rst),
        .enable(baud_tick),
        .data_out(data_to_send)
    );

    // Phát sóng mang 20 kHz (M = 1717987)
    nco nco_inst (
        .clk(CLOCK_50),
        .rst(sys_rst),
        .phase_inc(32'd1717987),
        .sin_out(sin_wave),
        .cos_out(carrier_wave)
    );

    bpsk_modulator bpsk_inst (
        .clk(CLOCK_50),
        .rst(sys_rst),
        .data_in(data_to_send),
        .carrier(carrier_wave),
        .mod_out(tx_out)
    );

    // ----------------------------------------------------
    // ÉP KIỂU VÀ XUẤT RA CHÂN DAC (KÊNH A)
    // Chuyển 2's Complement sang Offset Binary (Đảo bit MSB)
    // ----------------------------------------------------
    wire [13:0] dac_raw = {~tx_out[15], tx_out[14:2]};
    
    assign HSMC_TX_D_P[8]  = dac_raw[13];
    assign HSMC_TX_D_N[8]  = dac_raw[12];
    assign HSMC_TX_D_P[9]  = dac_raw[11];
    assign HSMC_TX_D_N[9]  = dac_raw[10];
    assign HSMC_TX_D_P[10] = dac_raw[9];
    assign HSMC_TX_D_N[10] = dac_raw[8];
    assign HSMC_TX_D_P[11] = dac_raw[7];
    assign HSMC_TX_D_N[11] = dac_raw[6];
    assign HSMC_TX_D_P[12] = dac_raw[5];
    assign HSMC_TX_D_N[12] = dac_raw[4];
    assign HSMC_TX_D_P[13] = dac_raw[3];
    assign HSMC_TX_D_N[13] = dac_raw[2];
    assign HSMC_TX_D_P[14] = dac_raw[1];
    assign HSMC_TX_D_N[14] = dac_raw[0];

    // Cấp xung nhịp đảo pha cho DAC để chuẩn setup/hold time
    assign HSMC_CLKOUT_P1 = ~CLOCK_50;

//====================================================
// RX ADC
//====================================================
    reg signed [13:0] rx_in;
    always @(posedge CLOCK_50 or negedge sys_rst) begin
       if(!sys_rst) rx_in <= 14'sd0;
       else rx_in <= {~ADC_A_DATA[13], ADC_A_DATA[12:0]}; // Đảo MSB để lấy lại tín hiệu
    end

//====================================================
// BĂNG CHUYỀN TRỄ PHA SÓNG MANG (CARRIER DELAY LINE)
// Giúp bù trừ độ trễ ~15 xung clock của chip ADC & DAC
// Đảm bảo sóng RX và sóng mang nội bộ luôn đồng pha
//====================================================
reg signed [13:0] carrier_delay_line [0:15];
integer i;
always @(posedge CLOCK_50) begin
    carrier_delay_line[0] <= carrier_wave;
    for (i = 1; i < 16; i = i + 1) begin
        carrier_delay_line[i] <= carrier_delay_line[i-1];
    end
end

wire signed [13:0] local_carrier = carrier_delay_line[15]; // Rút sóng mang ra sau 15 clock

//====================================================
// Mixer (Nhân trộn với sóng mang đã đồng bộ pha)
//====================================================
reg signed [27:0] mix_result;
always @(posedge CLOCK_50) begin
    mix_result <= rx_in * local_carrier; 
end

//====================================================
// Integrate and Dump
//====================================================
reg signed [53:0] matched_filter_acc;
reg rec_bit_reg;

always @(posedge CLOCK_50 or negedge sys_rst) begin
    if(!sys_rst) begin
        matched_filter_acc <= 54'sd0;
        rec_bit_reg <= 1'b0;
    end else begin
        if(baud_tick) begin
            rec_bit_reg <= ~matched_filter_acc[53];
            matched_filter_acc <= mix_result;
        end else begin
            matched_filter_acc <= matched_filter_acc + mix_result;
        end
    end
end
wire rec_bit = rec_bit_reg;

//====================================================
// BER monitor
//====================================================
reg tx_delay1;
always @(posedge CLOCK_50 or negedge sys_rst) begin
    if(!sys_rst) tx_delay1 <= 1'b0;
    else if(baud_tick) tx_delay1 <= data_to_send;
end

reg ber_error;
always @(posedge CLOCK_50 or negedge sys_rst) begin
    if(!sys_rst) ber_error <= 1'b0;
    else if(baud_tick) ber_error <= tx_delay1 ^ rec_bit;
end

//====================================================
// Display
//====================================================
assign LEDR[0] = rec_bit;
assign LEDR[1] = tx_delay1;
assign LEDR[2] = ber_error;

assign HEX0 = rec_bit ? 7'b1111001 : 7'b1000000;

	 
	 
endmodule