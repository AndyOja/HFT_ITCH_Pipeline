//==============================================================================
// Module: itch_parser
// Description: NASDAQ ITCH 5.0 protocol parser
//              Decodes binary ITCH messages into structured order data
//
// Supported Message Types:
//   - Type A: Add Order (no MPID) - 38 bytes
//   - Type F: Add Order (with MPID) - 40 bytes
//   - Type E: Order Executed - 31 bytes
//   - Type X: Order Cancel - 25 bytes
//   - Type D: Order Delete - 21 bytes
//
// Performance Target: <200ns parse latency (20 cycles @ 100MHz)
//==============================================================================

module itch_parser (
    input  wire         clk,
    input  wire         rst_n,

    // Input from message replay (byte stream)
    input  wire [7:0]   data_in,
    input  wire         data_valid,
    output reg          data_ready,

    // Output to order book (parsed message)
    output reg  [7:0]   msg_type,       // 'A', 'F', 'E', 'X', 'D'
    output reg  [63:0]  order_id,       // Order reference number
    output reg  [31:0]  shares,         // Quantity
    output reg  [31:0]  price,          // Price (1/10000 of dollar)
    output reg          buy_sell,       // 1=Buy, 0=Sell
    output reg  [15:0]  stock_locate,   // Symbol identifier
    output reg  [63:0]  stock_symbol,   // 8-byte ASCII symbol
    output reg          msg_valid,      // Parsed message ready
    input  wire         msg_ready,      // Downstream ready

    // Timestamps for latency measurement
    input  wire [63:0]  timestamp_in,   // Global timestamp
    output reg  [63:0]  timestamp_out,  // Timestamp when parsing complete

    // Statistics
    output reg  [31:0]  msg_count,      // Messages parsed
    output reg  [31:0]  error_count     // Parse errors
);

    //==========================================================================
    // Parser State Machine
    //==========================================================================

    localparam [2:0] IDLE         = 3'b000,
                     READ_LENGTH  = 3'b001,
                     READ_TYPE    = 3'b010,
                     READ_PAYLOAD = 3'b011,
                     OUTPUT       = 3'b100;

    reg [2:0] state;
    reg [2:0] next_state;

    //==========================================================================
    // Message Parsing Registers
    //==========================================================================

    reg [15:0] msg_length;          // Message length (from bytes 0-1)
    reg [15:0] byte_count;          // Bytes read so far
    reg [7:0]  current_msg_type;    // Current message type being parsed

    // Temporary storage for multi-byte fields
    reg [63:0] temp_order_id;
    reg [31:0] temp_shares;
    reg [31:0] temp_price;
    reg        temp_buy_sell;
    reg [15:0] temp_stock_locate;
    reg [63:0] temp_stock_symbol;
    reg [63:0] temp_timestamp_in;   // Capture timestamp at message start

    //==========================================================================
    // State Machine - Sequential Logic
    //==========================================================================

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    //==========================================================================
    // State Machine - Next State Logic
    //==========================================================================

    always @(*) begin
        next_state = state;

        case (state)
            IDLE: begin
                if (data_valid)
                    next_state = READ_LENGTH;
            end

            READ_LENGTH: begin
                // After reading 2 bytes of length, move to type
                if (data_valid && byte_count == 16'd1)
                    next_state = READ_TYPE;
            end

            READ_TYPE: begin
                // After reading message type, move to payload
                if (data_valid)
                    next_state = READ_PAYLOAD;
            end

            READ_PAYLOAD: begin
                // When we've read all bytes, move to output
                if (data_valid && (byte_count + 1 == msg_length))
                    next_state = OUTPUT;
            end

            OUTPUT: begin
                // Wait for downstream to accept
                if (msg_ready)
                    next_state = IDLE;
            end

            default: next_state = IDLE;
        endcase
    end

    //==========================================================================
    // State Machine - Output Logic & Byte Processing
    //==========================================================================

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Reset all outputs
            msg_type      <= 8'd0;
            order_id      <= 64'd0;
            shares        <= 32'd0;
            price         <= 32'd0;
            buy_sell      <= 1'b0;
            stock_locate  <= 16'd0;
            stock_symbol  <= 64'd0;
            msg_valid     <= 1'b0;
            data_ready    <= 1'b1;
            timestamp_out <= 64'd0;
            msg_count     <= 32'd0;
            error_count   <= 32'd0;

            // Reset internal state
            msg_length         <= 16'd0;
            byte_count         <= 16'd0;
            current_msg_type   <= 8'd0;
            temp_order_id      <= 64'd0;
            temp_shares        <= 32'd0;
            temp_price         <= 32'd0;
            temp_buy_sell      <= 1'b0;
            temp_stock_locate  <= 16'd0;
            temp_stock_symbol  <= 64'd0;
            temp_timestamp_in  <= 64'd0;

        end else begin
            case (state)
                //--------------------------------------------------------------
                IDLE: begin
                    msg_valid  <= 1'b0;
                    data_ready <= 1'b1;
                    byte_count <= 16'd0;

                    if (data_valid) begin
                        // Start of new message - capture timestamp
                        temp_timestamp_in <= timestamp_in;
                        // Begin reading length field (MSB)
                        msg_length[15:8] <= data_in;
                        byte_count <= 16'd1;
                    end
                end

                //--------------------------------------------------------------
                READ_LENGTH: begin
                    if (data_valid) begin
                        // Read length LSB
                        msg_length[7:0] <= data_in;
                        byte_count <= byte_count + 16'd1;
                    end
                end

                //--------------------------------------------------------------
                READ_TYPE: begin
                    if (data_valid) begin
                        // Read message type
                        current_msg_type <= data_in;
                        byte_count <= byte_count + 16'd1;
                    end
                end

                //--------------------------------------------------------------
                READ_PAYLOAD: begin
                    if (data_valid) begin
                        // Parse fields based on byte position and message type
                        // Common fields for all message types:

                        // Bytes 3-4: Stock Locate
                        if (byte_count == 16'd3)
                            temp_stock_locate[15:8] <= data_in;
                        else if (byte_count == 16'd4)
                            temp_stock_locate[7:0] <= data_in;

                        // Message-specific field parsing
                        case (current_msg_type)
                            //--------------------------------------------------
                            // Type A: Add Order (no MPID) - 38 bytes
                            //--------------------------------------------------
                            8'h41: begin  // 'A'
                                // Bytes 13-20: Order Reference Number
                                if (byte_count == 16'd13) temp_order_id[63:56] <= data_in;
                                else if (byte_count == 16'd14) temp_order_id[55:48] <= data_in;
                                else if (byte_count == 16'd15) temp_order_id[47:40] <= data_in;
                                else if (byte_count == 16'd16) temp_order_id[39:32] <= data_in;
                                else if (byte_count == 16'd17) temp_order_id[31:24] <= data_in;
                                else if (byte_count == 16'd18) temp_order_id[23:16] <= data_in;
                                else if (byte_count == 16'd19) temp_order_id[15:8]  <= data_in;
                                else if (byte_count == 16'd20) temp_order_id[7:0]   <= data_in;

                                // Byte 21: Buy/Sell Indicator
                                else if (byte_count == 16'd21)
                                    temp_buy_sell <= (data_in == 8'h42) ? 1'b1 : 1'b0;  // 'B'=1, 'S'=0

                                // Bytes 22-25: Shares
                                else if (byte_count == 16'd22) temp_shares[31:24] <= data_in;
                                else if (byte_count == 16'd23) temp_shares[23:16] <= data_in;
                                else if (byte_count == 16'd24) temp_shares[15:8]  <= data_in;
                                else if (byte_count == 16'd25) temp_shares[7:0]   <= data_in;

                                // Bytes 26-33: Stock Symbol (8 bytes ASCII)
                                else if (byte_count == 16'd26) temp_stock_symbol[63:56] <= data_in;
                                else if (byte_count == 16'd27) temp_stock_symbol[55:48] <= data_in;
                                else if (byte_count == 16'd28) temp_stock_symbol[47:40] <= data_in;
                                else if (byte_count == 16'd29) temp_stock_symbol[39:32] <= data_in;
                                else if (byte_count == 16'd30) temp_stock_symbol[31:24] <= data_in;
                                else if (byte_count == 16'd31) temp_stock_symbol[23:16] <= data_in;
                                else if (byte_count == 16'd32) temp_stock_symbol[15:8]  <= data_in;
                                else if (byte_count == 16'd33) temp_stock_symbol[7:0]   <= data_in;

                                // Bytes 34-37: Price
                                else if (byte_count == 16'd34) temp_price[31:24] <= data_in;
                                else if (byte_count == 16'd35) temp_price[23:16] <= data_in;
                                else if (byte_count == 16'd36) temp_price[15:8]  <= data_in;
                                else if (byte_count == 16'd37) temp_price[7:0]   <= data_in;
                            end

                            //--------------------------------------------------
                            // Type E: Order Executed - 31 bytes
                            //--------------------------------------------------
                            8'h45: begin  // 'E'
                                // Bytes 13-20: Order Reference Number
                                if (byte_count == 16'd13) temp_order_id[63:56] <= data_in;
                                else if (byte_count == 16'd14) temp_order_id[55:48] <= data_in;
                                else if (byte_count == 16'd15) temp_order_id[47:40] <= data_in;
                                else if (byte_count == 16'd16) temp_order_id[39:32] <= data_in;
                                else if (byte_count == 16'd17) temp_order_id[31:24] <= data_in;
                                else if (byte_count == 16'd18) temp_order_id[23:16] <= data_in;
                                else if (byte_count == 16'd19) temp_order_id[15:8]  <= data_in;
                                else if (byte_count == 16'd20) temp_order_id[7:0]   <= data_in;

                                // Bytes 21-24: Executed Shares
                                else if (byte_count == 16'd21) temp_shares[31:24] <= data_in;
                                else if (byte_count == 16'd22) temp_shares[23:16] <= data_in;
                                else if (byte_count == 16'd23) temp_shares[15:8]  <= data_in;
                                else if (byte_count == 16'd24) temp_shares[7:0]   <= data_in;
                            end

                            //--------------------------------------------------
                            // Type X: Order Cancel - 25 bytes
                            //--------------------------------------------------
                            8'h58: begin  // 'X'
                                // Bytes 13-20: Order Reference Number
                                if (byte_count == 16'd13) temp_order_id[63:56] <= data_in;
                                else if (byte_count == 16'd14) temp_order_id[55:48] <= data_in;
                                else if (byte_count == 16'd15) temp_order_id[47:40] <= data_in;
                                else if (byte_count == 16'd16) temp_order_id[39:32] <= data_in;
                                else if (byte_count == 16'd17) temp_order_id[31:24] <= data_in;
                                else if (byte_count == 16'd18) temp_order_id[23:16] <= data_in;
                                else if (byte_count == 16'd19) temp_order_id[15:8]  <= data_in;
                                else if (byte_count == 16'd20) temp_order_id[7:0]   <= data_in;

                                // Bytes 21-24: Canceled Shares (4 bytes)
                                else if (byte_count == 16'd21) temp_shares[31:24] <= data_in;
                                else if (byte_count == 16'd22) temp_shares[23:16] <= data_in;
                                else if (byte_count == 16'd23) temp_shares[15:8]  <= data_in;
                                else if (byte_count == 16'd24) temp_shares[7:0]   <= data_in;
                            end

                            //--------------------------------------------------
                            // Type D: Order Delete - 21 bytes
                            //--------------------------------------------------
                            8'h44: begin  // 'D'
                                // Bytes 13-20: Order Reference Number (8 bytes)
                                if (byte_count == 16'd13) temp_order_id[63:56] <= data_in;
                                else if (byte_count == 16'd14) temp_order_id[55:48] <= data_in;
                                else if (byte_count == 16'd15) temp_order_id[47:40] <= data_in;
                                else if (byte_count == 16'd16) temp_order_id[39:32] <= data_in;
                                else if (byte_count == 16'd17) temp_order_id[31:24] <= data_in;
                                else if (byte_count == 16'd18) temp_order_id[23:16] <= data_in;
                                else if (byte_count == 16'd19) temp_order_id[15:8]  <= data_in;
                                else if (byte_count == 16'd20) temp_order_id[7:0]   <= data_in;
                            end

                            //--------------------------------------------------
                            // Unknown message type - increment error count
                            //--------------------------------------------------
                            default: begin
                                // Skip unknown messages
                            end
                        endcase

                        byte_count <= byte_count + 16'd1;
                    end
                end

                //--------------------------------------------------------------
                OUTPUT: begin
                    // Transfer parsed data to output registers
                    msg_type      <= current_msg_type;
                    order_id      <= temp_order_id;
                    shares        <= temp_shares;
                    price         <= temp_price;
                    buy_sell      <= temp_buy_sell;
                    stock_locate  <= temp_stock_locate;
                    stock_symbol  <= temp_stock_symbol;
                    msg_valid     <= 1'b1;
                    timestamp_out <= timestamp_in;  // Capture completion timestamp
                    data_ready    <= 1'b0;          // Backpressure until accepted

                    // Update statistics
                    if (msg_ready) begin
                        msg_count <= msg_count + 32'd1;

                        // Check for valid message type
                        if (current_msg_type != 8'h41 && // 'A'
                            current_msg_type != 8'h45 && // 'E'
                            current_msg_type != 8'h58 && // 'X'
                            current_msg_type != 8'h44) begin // 'D'
                            error_count <= error_count + 32'd1;
                        end
                    end
                end

                //--------------------------------------------------------------
                default: begin
                    // Should never reach here
                    next_state <= IDLE;
                end
            endcase
        end
    end

endmodule