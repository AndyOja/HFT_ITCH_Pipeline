//==============================================================================
// Module: message_replay
// Description: ROM-based ITCH message replay controller
//              Stores hardcoded ITCH messages and replays them at wire speed
//              (1 byte per clock cycle) to demonstrate true FPGA performance.
//
// Features:
//   - Preloaded ITCH 5.0 messages in ROM
//   - Wire-speed replay (10ns per byte @ 100MHz)
//   - Configurable pause between messages
//   - Deterministic and repeatable
//==============================================================================

module message_replay #(
    parameter ROM_SIZE = 4096,          // 4KB ROM (enough for ~100 messages)
    parameter MSG_GAP_CYCLES = 10       // Cycles to pause between messages
)(
    input  wire         clk,
    input  wire         rst_n,
    input  wire         enable,         // Start/continue replay

    // Output to parser
    output reg  [7:0]   data_out,       // one byte at a time
    output reg          data_valid,

    // Status
    output reg          replay_done,
    output reg  [15:0]  msg_count       // Number of messages replayed
);

    //==========================================================================
    // ROM Storage - Hardcoded ITCH Messages
    //==========================================================================

    reg [7:0] message_rom [0:ROM_SIZE-1];

    // Total number of valid bytes in ROM (updated when adding messages)
    // Msg1(38) + Msg2(38) + Msg3(38) + Msg4(31) + Msg5(25) + Msg6(21) = 191 bytes
    localparam TOTAL_BYTES = 191;  // Actual ROM data ends at index 190

    // Loop variable for initialization
    integer i;

    // Initialize ROM with sample ITCH messages
    // These are synthetic Add Order (Type A) messages for testing
    initial begin
        // Message 1: Add Order - BUY 1000 AAPL @ $100.00 (Order ID: 1)
        message_rom[0]   = 8'h00; message_rom[1]   = 8'h26;  // Length: 38
        message_rom[2]   = 8'h41;                             // Type: 'A'
        message_rom[3]   = 8'h00; message_rom[4]   = 8'h01;  // Stock locate: 1
        message_rom[5]   = 8'h00; message_rom[6]   = 8'h00;  // Tracking number
        message_rom[7]   = 8'h00; message_rom[8]   = 8'h00;  // Timestamp (6 bytes)
        message_rom[9]   = 8'h00; message_rom[10]  = 8'h00;
        message_rom[11]  = 8'h00; message_rom[12]  = 8'h01;
        message_rom[13]  = 8'h00; message_rom[14]  = 8'h00;  // Order ID: 1 (8 bytes)
        message_rom[15]  = 8'h00; message_rom[16]  = 8'h00;
        message_rom[17]  = 8'h00; message_rom[18]  = 8'h00;
        message_rom[19]  = 8'h00; message_rom[20]  = 8'h01;
        message_rom[21]  = 8'h42;                             // Buy/Sell: 'B' (Buy)
        message_rom[22]  = 8'h00; message_rom[23]  = 8'h00;  // Shares: 1000
        message_rom[24]  = 8'h03; message_rom[25]  = 8'hE8;
        message_rom[26]  = 8'h41; message_rom[27]  = 8'h41;  // Stock: "AAPL    "
        message_rom[28]  = 8'h50; message_rom[29]  = 8'h4C;
        message_rom[30]  = 8'h20; message_rom[31]  = 8'h20;
        message_rom[32]  = 8'h20; message_rom[33]  = 8'h20;
        message_rom[34]  = 8'h00; message_rom[35]  = 8'h0F;  // Price: 1,000,000 ($100.00)
        message_rom[36]  = 8'h42; message_rom[37]  = 8'h40;

        // Message 2: Add Order - SELL 500 AAPL @ $100.05 (Order ID: 2)
        message_rom[38]  = 8'h00; message_rom[39]  = 8'h26;  // Length: 38
        message_rom[40]  = 8'h41;                             // Type: 'A'
        message_rom[41]  = 8'h00; message_rom[42]  = 8'h01;  // Stock locate: 1
        message_rom[43]  = 8'h00; message_rom[44]  = 8'h00;  // Tracking number
        message_rom[45]  = 8'h00; message_rom[46]  = 8'h00;  // Timestamp
        message_rom[47]  = 8'h00; message_rom[48]  = 8'h00;
        message_rom[49]  = 8'h00; message_rom[50]  = 8'h02;
        message_rom[51]  = 8'h00; message_rom[52]  = 8'h00;  // Order ID: 2
        message_rom[53]  = 8'h00; message_rom[54]  = 8'h00;
        message_rom[55]  = 8'h00; message_rom[56]  = 8'h00;
        message_rom[57]  = 8'h00; message_rom[58]  = 8'h02;
        message_rom[59]  = 8'h53;                             // Buy/Sell: 'S' (Sell)
        message_rom[60]  = 8'h00; message_rom[61]  = 8'h00;  // Shares: 500
        message_rom[62]  = 8'h01; message_rom[63]  = 8'hF4;
        message_rom[64]  = 8'h41; message_rom[65]  = 8'h41;  // Stock: "AAPL    "
        message_rom[66]  = 8'h50; message_rom[67]  = 8'h4C;
        message_rom[68]  = 8'h20; message_rom[69]  = 8'h20;
        message_rom[70]  = 8'h20; message_rom[71]  = 8'h20;
        message_rom[72]  = 8'h00; message_rom[73]  = 8'h0F;  // Price: 1,000,500 ($100.05)
        message_rom[74]  = 8'h44; message_rom[75]  = 8'h34;

        // Message 3: Add Order - BUY 2000 AAPL @ $99.98 (Order ID: 3)
        message_rom[76]  = 8'h00; message_rom[77]  = 8'h26;  // Length: 38
        message_rom[78]  = 8'h41;                             // Type: 'A'
        message_rom[79]  = 8'h00; message_rom[80]  = 8'h01;  // Stock locate: 1
        message_rom[81]  = 8'h00; message_rom[82]  = 8'h00;  // Tracking number
        message_rom[83]  = 8'h00; message_rom[84]  = 8'h00;  // Timestamp
        message_rom[85]  = 8'h00; message_rom[86]  = 8'h00;
        message_rom[87]  = 8'h00; message_rom[88]  = 8'h03;
        message_rom[89]  = 8'h00; message_rom[90]  = 8'h00;  // Order ID: 3
        message_rom[91]  = 8'h00; message_rom[92]  = 8'h00;
        message_rom[93]  = 8'h00; message_rom[94]  = 8'h00;
        message_rom[95]  = 8'h00; message_rom[96]  = 8'h03;
        message_rom[97]  = 8'h42;                             // Buy/Sell: 'B' (Buy)
        message_rom[98]  = 8'h00; message_rom[99]  = 8'h00;  // Shares: 2000
        message_rom[100] = 8'h07; message_rom[101] = 8'hD0;
        message_rom[102] = 8'h41; message_rom[103] = 8'h41;  // Stock: "AAPL    "
        message_rom[104] = 8'h50; message_rom[105] = 8'h4C;
        message_rom[106] = 8'h20; message_rom[107] = 8'h20;
        message_rom[108] = 8'h20; message_rom[109] = 8'h20;
        message_rom[110] = 8'h00; message_rom[111] = 8'h0F;  // Price: 999,800 ($99.98)
        message_rom[112] = 8'h41; message_rom[113] = 8'h78;

        // Message 4: Order Executed - Execute 300 shares of Order ID 1 (Type E)
        message_rom[114] = 8'h00; message_rom[115] = 8'h1F;  // Length: 31
        message_rom[116] = 8'h45;                             // Type: 'E'
        message_rom[117] = 8'h00; message_rom[118] = 8'h01;  // Stock locate: 1
        message_rom[119] = 8'h00; message_rom[120] = 8'h00;  // Tracking number
        message_rom[121] = 8'h00; message_rom[122] = 8'h00;  // Timestamp
        message_rom[123] = 8'h00; message_rom[124] = 8'h00;
        message_rom[125] = 8'h00; message_rom[126] = 8'h04;
        message_rom[127] = 8'h00; message_rom[128] = 8'h00;  // Order ID: 1
        message_rom[129] = 8'h00; message_rom[130] = 8'h00;
        message_rom[131] = 8'h00; message_rom[132] = 8'h00;
        message_rom[133] = 8'h00; message_rom[134] = 8'h01;
        message_rom[135] = 8'h00; message_rom[136] = 8'h00;  // Executed shares: 300
        message_rom[137] = 8'h01; message_rom[138] = 8'h2C;
        message_rom[139] = 8'h00; message_rom[140] = 8'h00;  // Match number: 100
        message_rom[141] = 8'h00; message_rom[142] = 8'h00;
        message_rom[143] = 8'h00; message_rom[144] = 8'h64;

        // Message 5: Order Cancel - Cancel 200 shares from Order ID 2 (Type X)
        message_rom[145] = 8'h00; message_rom[146] = 8'h19;  // Length: 25
        message_rom[147] = 8'h58;                             // Type: 'X'
        message_rom[148] = 8'h00; message_rom[149] = 8'h01;  // Stock locate: 1
        message_rom[150] = 8'h00; message_rom[151] = 8'h00;  // Tracking number
        message_rom[152] = 8'h00; message_rom[153] = 8'h00;  // Timestamp
        message_rom[154] = 8'h00; message_rom[155] = 8'h00;
        message_rom[156] = 8'h00; message_rom[157] = 8'h05;
        message_rom[158] = 8'h00; message_rom[159] = 8'h00;  // Order ID: 2
        message_rom[160] = 8'h00; message_rom[161] = 8'h00;
        message_rom[162] = 8'h00; message_rom[163] = 8'h00;
        message_rom[164] = 8'h00; message_rom[165] = 8'h02;
        message_rom[166] = 8'h00; message_rom[167] = 8'h00;  // Canceled shares: 200
        message_rom[168] = 8'h00; message_rom[169] = 8'hC8;

        // Message 6: Order Delete - Delete Order ID 3 (Type D)
        message_rom[170] = 8'h00; message_rom[171] = 8'h15;  // Length: 21
        message_rom[172] = 8'h44;                             // Type: 'D'
        message_rom[173] = 8'h00; message_rom[174] = 8'h01;  // Stock locate: 1
        message_rom[175] = 8'h00; message_rom[176] = 8'h00;  // Tracking number
        message_rom[177] = 8'h00; message_rom[178] = 8'h00;  // Timestamp
        message_rom[179] = 8'h00; message_rom[180] = 8'h00;
        message_rom[181] = 8'h00; message_rom[182] = 8'h06;
        message_rom[183] = 8'h00; message_rom[184] = 8'h00;  // Order ID: 3
        message_rom[185] = 8'h00; message_rom[186] = 8'h00;
        message_rom[187] = 8'h00; message_rom[188] = 8'h00;
        message_rom[189] = 8'h00; message_rom[190] = 8'h03;

        // Initialize remaining ROM to zero
        for (i = 191; i < ROM_SIZE; i = i + 1) begin
            message_rom[i] = 8'h00;
        end
    end

    //==========================================================================
    // Replay Control Logic with Length Field Parsing
    //==========================================================================

    reg [15:0] read_addr;           // Current ROM address
    reg [15:0] msg_start_addr;      // Start address of current message
    reg [15:0] msg_length;          // Length of current message (from bytes 0-1)
    reg [15:0] bytes_in_msg;        // Bytes read in current message
    reg [7:0]  gap_counter;         // Counter for inter-message gap
    reg        in_gap;              // Currently in gap between messages
    reg        length_byte_0_read;  // Flag: have we read length MSB?

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            read_addr           <= 16'd0;
            msg_start_addr      <= 16'd0;
            msg_length          <= 16'd0;
            bytes_in_msg        <= 16'd0;
            data_out            <= 8'd0;
            data_valid          <= 1'b0;
            replay_done         <= 1'b0;
            msg_count           <= 16'd0;
            gap_counter         <= 8'd0;
            in_gap              <= 1'b0;
            length_byte_0_read  <= 1'b0;
        end else if (enable && !replay_done) begin
            if (in_gap) begin
                // In gap between messages
                data_valid <= 1'b0;
                if (gap_counter == MSG_GAP_CYCLES - 1) begin
                    in_gap             <= 1'b0;
                    gap_counter        <= 8'd0;
                    msg_start_addr     <= read_addr;
                    bytes_in_msg       <= 16'd0;
                    length_byte_0_read <= 1'b0;
                end else begin
                    gap_counter <= gap_counter + 8'd1;
                end
            end else begin
                // Reading from ROM
                if (read_addr < TOTAL_BYTES) begin
                    data_out   <= message_rom[read_addr];
                    data_valid <= 1'b1;
                    read_addr  <= read_addr + 16'd1;
                    bytes_in_msg <= bytes_in_msg + 16'd1;

                    // Parse the length field (first 2 bytes of message)
                    // ITCH uses big-endian: byte 0 = MSB, byte 1 = LSB
                    if (bytes_in_msg == 16'd0) begin
                        // Reading byte 0 (MSB of length)
                        msg_length[15:8] <= message_rom[read_addr];
                        length_byte_0_read <= 1'b1;
                    end else if (bytes_in_msg == 16'd1) begin
                        // Reading byte 1 (LSB of length)
                        msg_length[7:0] <= message_rom[read_addr];
                    end

                    // Check if we've completed the current message
                    // Message is complete when we've read msg_length bytes
                    if (length_byte_0_read && (bytes_in_msg + 1 == msg_length)) begin
                        in_gap             <= 1'b1;
                        msg_count          <= msg_count + 16'd1;
                        gap_counter        <= 8'd0;
                        length_byte_0_read <= 1'b0;
                    end
                end else begin
                    // Reached end of ROM
                    data_valid  <= 1'b0;
                    replay_done <= 1'b1;
                end
            end
        end else if (!enable) begin
            // Paused
            data_valid <= 1'b0;
        end
    end

endmodule
