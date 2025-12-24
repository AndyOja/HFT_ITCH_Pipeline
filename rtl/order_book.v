//==============================================================================
// Module: order_book
// Description: Level 1 (Top-of-Book) Limit Order Book Engine
//              Maintains best bid and best ask prices/quantities
//
// Features:
//   - Tracks best bid (highest buy price) and best ask (lowest sell price)
//   - Handles Add, Execute, Cancel, Delete order messages
//   - Deterministic updates with <300ns target latency
//   - Simple design for fast implementation and low resource usage
//
// Limitations (Level 1):
//   - Only tracks top of book (no depth beyond best bid/ask)
//   - Doesn't maintain order queues (just aggregate quantity at each level)
//   - When top level depletes, book may become stale (no next-level tracking)
//
// Future Enhancement (Level 2):
//   - Track 10-20 price levels on each side
//   - Maintain order ID lookup table (CAM or hash)
//   - Rebuild book when top level changes
//==============================================================================

module order_book (
    input  wire         clk,
    input  wire         rst_n,

    // Input from parser
    input  wire [7:0]   msg_type,       // 'A', 'F', 'E', 'X', 'D'
    input  wire [63:0]  order_id,       // Order reference number
    input  wire [31:0]  shares,         // Quantity
    input  wire [31:0]  price,          // Price (1/10000 of dollar)
    input  wire         buy_sell,       // 1=Buy, 0=Sell
    input  wire [15:0]  stock_locate,   // Symbol identifier
    input  wire         msg_valid,      // Parsed message ready
    output reg          msg_ready,      // Ready to accept

    // Book state output
    output reg  [31:0]  best_bid_price, // Highest buy price
    output reg  [31:0]  best_bid_qty,   // Quantity at best bid
    output reg  [31:0]  best_ask_price, // Lowest sell price
    output reg  [31:0]  best_ask_qty,   // Quantity at best ask
    output reg          book_updated,   // Book changed this cycle
    output reg          book_valid,     // Book has valid data

    // Timestamps for latency measurement
    input  wire [63:0]  timestamp_in,   // Global timestamp
    output reg  [63:0]  timestamp_out,  // Timestamp when update complete

    // Statistics
    output reg  [31:0]  update_count,   // Total updates processed
    output reg  [31:0]  add_count,      // Add order count
    output reg  [31:0]  execute_count,  // Execution count
    output reg  [31:0]  cancel_count,   // Cancel count
    output reg  [31:0]  delete_count    // Delete count
);

    //==========================================================================
    // Order Tracking (Simplified for Level 1)
    //==========================================================================

    // For Level 1, we track the "representative order" at best bid/ask
    // This is the first order we saw at that price level
    // Real books would maintain queues, but this is sufficient for demonstration

    reg [63:0] best_bid_order_id;  // Order ID at best bid
    reg [63:0] best_ask_order_id;  // Order ID at best ask

    //==========================================================================
    // Processing State Machine
    //==========================================================================

    localparam [1:0] IDLE    = 2'b00,
                     PROCESS = 2'b01,
                     OUTPUT  = 2'b10;

    reg [1:0] state;

    // Temporary processing registers
    reg [31:0] new_best_bid_price;
    reg [31:0] new_best_bid_qty;
    reg [31:0] new_best_ask_price;
    reg [31:0] new_best_ask_qty;
    reg [63:0] new_best_bid_order_id;
    reg [63:0] new_best_ask_order_id;
    reg        update_occurred;

    //==========================================================================
    // State Machine Logic
    //==========================================================================

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Reset all state
            state              <= IDLE;
            best_bid_price     <= 32'd0;
            best_bid_qty       <= 32'd0;
            best_ask_price     <= 32'hFFFFFFFF;  // Max value (no ask yet)
            best_ask_qty       <= 32'd0;
            best_bid_order_id  <= 64'd0;
            best_ask_order_id  <= 64'd0;
            book_updated       <= 1'b0;
            book_valid         <= 1'b0;
            msg_ready          <= 1'b1;
            timestamp_out      <= 64'd0;
            update_count       <= 32'd0;
            add_count          <= 32'd0;
            execute_count      <= 32'd0;
            cancel_count       <= 32'd0;
            delete_count       <= 32'd0;

            new_best_bid_price    <= 32'd0;
            new_best_bid_qty      <= 32'd0;
            new_best_ask_price    <= 32'hFFFFFFFF;
            new_best_ask_qty      <= 32'd0;
            new_best_bid_order_id <= 64'd0;
            new_best_ask_order_id <= 64'd0;
            update_occurred       <= 1'b0;

        end else begin
            case (state)
                //--------------------------------------------------------------
                IDLE: begin
                    book_updated <= 1'b0;
                    msg_ready    <= 1'b1;

                    if (msg_valid) begin
                        // Start processing message
                        state <= PROCESS;
                        msg_ready <= 1'b0;

                        // Initialize with current values
                        new_best_bid_price    <= best_bid_price;
                        new_best_bid_qty      <= best_bid_qty;
                        new_best_ask_price    <= best_ask_price;
                        new_best_ask_qty      <= best_ask_qty;
                        new_best_bid_order_id <= best_bid_order_id;
                        new_best_ask_order_id <= best_ask_order_id;
                        update_occurred       <= 1'b0;
                    end
                end

                //--------------------------------------------------------------
                PROCESS: begin
                    // Process message based on type
                    case (msg_type)
                        //------------------------------------------------------
                        // Type A/F: Add Order
                        //------------------------------------------------------
                        8'h41, 8'h46: begin  // 'A' or 'F'
                            add_count <= add_count + 32'd1;

                            if (buy_sell == 1'b1) begin
                                // BUY order
                                if (price > best_bid_price || best_bid_price == 32'd0) begin
                                    // New best bid
                                    new_best_bid_price    <= price;
                                    new_best_bid_qty      <= shares;
                                    new_best_bid_order_id <= order_id;
                                    update_occurred       <= 1'b1;
                                    book_valid            <= 1'b1;
                                end
                                // Note: If price <= current best bid, we ignore it (Level 1 limitation)
                            end else begin
                                // SELL order
                                if (price < best_ask_price || best_ask_price == 32'hFFFFFFFF) begin
                                    // New best ask
                                    new_best_ask_price    <= price;
                                    new_best_ask_qty      <= shares;
                                    new_best_ask_order_id <= order_id;
                                    update_occurred       <= 1'b1;
                                    book_valid            <= 1'b1;
                                end
                                // Note: If price >= current best ask, we ignore it (Level 1 limitation)
                            end
                        end

                        //------------------------------------------------------
                        // Type E: Order Executed
                        //------------------------------------------------------
                        8'h45: begin  // 'E'
                            execute_count <= execute_count + 32'd1;

                            // Check if execution is for best bid or best ask
                            if (order_id == best_bid_order_id) begin
                                // Execution against best bid
                                if (shares >= best_bid_qty) begin
                                    // Full execution - best bid depleted
                                    new_best_bid_price    <= 32'd0;
                                    new_best_bid_qty      <= 32'd0;
                                    new_best_bid_order_id <= 64'd0;
                                    update_occurred       <= 1'b1;
                                end else begin
                                    // Partial execution
                                    new_best_bid_qty <= best_bid_qty - shares;
                                    update_occurred  <= 1'b1;
                                end
                            end else if (order_id == best_ask_order_id) begin
                                // Execution against best ask
                                if (shares >= best_ask_qty) begin
                                    // Full execution - best ask depleted
                                    new_best_ask_price    <= 32'hFFFFFFFF;
                                    new_best_ask_qty      <= 32'd0;
                                    new_best_ask_order_id <= 64'd0;
                                    update_occurred       <= 1'b1;
                                end else begin
                                    // Partial execution
                                    new_best_ask_qty <= best_ask_qty - shares;
                                    update_occurred  <= 1'b1;
                                end
                            end
                            // If order_id doesn't match, execution is for deeper level (ignore in Level 1)
                        end

                        //------------------------------------------------------
                        // Type X: Order Cancel
                        //------------------------------------------------------
                        8'h58: begin  // 'X'
                            cancel_count <= cancel_count + 32'd1;

                            // Similar to execution, but cancel specific shares
                            if (order_id == best_bid_order_id) begin
                                if (shares >= best_bid_qty) begin
                                    // Full cancel
                                    new_best_bid_price    <= 32'd0;
                                    new_best_bid_qty      <= 32'd0;
                                    new_best_bid_order_id <= 64'd0;
                                    update_occurred       <= 1'b1;
                                end else begin
                                    // Partial cancel
                                    new_best_bid_qty <= best_bid_qty - shares;
                                    update_occurred  <= 1'b1;
                                end
                            end else if (order_id == best_ask_order_id) begin
                                if (shares >= best_ask_qty) begin
                                    // Full cancel
                                    new_best_ask_price    <= 32'hFFFFFFFF;
                                    new_best_ask_qty      <= 32'd0;
                                    new_best_ask_order_id <= 64'd0;
                                    update_occurred       <= 1'b1;
                                end else begin
                                    // Partial cancel
                                    new_best_ask_qty <= best_ask_qty - shares;
                                    update_occurred  <= 1'b1;
                                end
                            end
                        end

                        //------------------------------------------------------
                        // Type D: Order Delete
                        //------------------------------------------------------
                        8'h44: begin  // 'D'
                            delete_count <= delete_count + 32'd1;

                            // Full removal
                            if (order_id == best_bid_order_id) begin
                                new_best_bid_price    <= 32'd0;
                                new_best_bid_qty      <= 32'd0;
                                new_best_bid_order_id <= 64'd0;
                                update_occurred       <= 1'b1;
                            end else if (order_id == best_ask_order_id) begin
                                new_best_ask_price    <= 32'hFFFFFFFF;
                                new_best_ask_qty      <= 32'd0;
                                new_best_ask_order_id <= 64'd0;
                                update_occurred       <= 1'b1;
                            end
                        end

                        //------------------------------------------------------
                        // Unknown message type - ignore
                        //------------------------------------------------------
                        default: begin
                            update_occurred <= 1'b0;
                        end
                    endcase

                    state <= OUTPUT;
                end

                //--------------------------------------------------------------
                OUTPUT: begin
                    // Commit changes
                    best_bid_price    <= new_best_bid_price;
                    best_bid_qty      <= new_best_bid_qty;
                    best_ask_price    <= new_best_ask_price;
                    best_ask_qty      <= new_best_ask_qty;
                    best_bid_order_id <= new_best_bid_order_id;
                    best_ask_order_id <= new_best_ask_order_id;

                    book_updated  <= update_occurred;
                    timestamp_out <= timestamp_in;

                    if (update_occurred) begin
                        update_count <= update_count + 32'd1;
                    end

                    state <= IDLE;
                end

                //--------------------------------------------------------------
                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

endmodule
