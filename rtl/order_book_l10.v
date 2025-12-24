//==============================================================================
// Module: order_book_l10
// Description: 10-Level Limit Order Book Engine
//              Maintains 10 price levels on bid and ask sides
//
// Architecture:
//   - 10 price/quantity pairs per side (stored in registers)
//   - Order lookup table (64 entries) for E/X/D matching
//   - Incremental updates (no full rebuild needed)
//   - Sorted insertion for new price levels
//
// Performance Target: <500ns update latency
//==============================================================================

module order_book_l10 (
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

    // Book state output - Level 1 (best bid/ask)
    output wire [31:0]  best_bid_price,
    output wire [31:0]  best_bid_qty,
    output wire [31:0]  best_ask_price,
    output wire [31:0]  best_ask_qty,

    // Multi-level book output (Levels 0-9, where 0 is best)
    output wire [31:0]  bid_prices_0, bid_prices_1, bid_prices_2, bid_prices_3, bid_prices_4,
                        bid_prices_5, bid_prices_6, bid_prices_7, bid_prices_8, bid_prices_9,
    output wire [31:0]  bid_qtys_0, bid_qtys_1, bid_qtys_2, bid_qtys_3, bid_qtys_4,
                        bid_qtys_5, bid_qtys_6, bid_qtys_7, bid_qtys_8, bid_qtys_9,
    output wire [31:0]  ask_prices_0, ask_prices_1, ask_prices_2, ask_prices_3, ask_prices_4,
                        ask_prices_5, ask_prices_6, ask_prices_7, ask_prices_8, ask_prices_9,
    output wire [31:0]  ask_qtys_0, ask_qtys_1, ask_qtys_2, ask_qtys_3, ask_qtys_4,
                        ask_qtys_5, ask_qtys_6, ask_qtys_7, ask_qtys_8, ask_qtys_9,
    output wire [3:0]   bid_depth,      // Number of valid bid levels (0-10)
    output wire [3:0]   ask_depth,      // Number of valid ask levels (0-10)

    output reg          book_updated,   // Book changed this cycle
    output reg          book_valid,     // Book has valid data

    // Timestamps for latency measurement
    input  wire [63:0]  timestamp_in,
    output reg  [63:0]  timestamp_out,

    // Statistics
    output reg  [31:0]  update_count,
    output reg  [31:0]  add_count,
    output reg  [31:0]  execute_count,
    output reg  [31:0]  cancel_count,
    output reg  [31:0]  delete_count
);

    //==========================================================================
    // Parameters
    //==========================================================================

    localparam NUM_LEVELS = 10;
    localparam MAX_ORDERS = 64;

    //==========================================================================
    // Price Level Storage
    //==========================================================================

    reg [31:0] bid_prices [0:NUM_LEVELS-1];
    reg [31:0] bid_qtys [0:NUM_LEVELS-1];
    reg [31:0] ask_prices [0:NUM_LEVELS-1];
    reg [31:0] ask_qtys [0:NUM_LEVELS-1];
    reg [3:0] num_bid_levels;
    reg [3:0] num_ask_levels;

    //==========================================================================
    // Order Lookup Table (for E/X/D operations)
    //==========================================================================

    reg [63:0] order_ids [0:MAX_ORDERS-1];
    reg [31:0] order_prices [0:MAX_ORDERS-1];
    reg [31:0] order_qtys [0:MAX_ORDERS-1];
    reg        order_sides [0:MAX_ORDERS-1];  // 1=bid, 0=ask
    reg        order_valid [0:MAX_ORDERS-1];

    //==========================================================================
    // Output Assignments
    //==========================================================================

    assign best_bid_price = bid_prices[0];
    assign best_bid_qty = bid_qtys[0];
    assign best_ask_price = ask_prices[0];
    assign best_ask_qty = ask_qtys[0];

    assign bid_prices_0 = bid_prices[0]; assign bid_prices_1 = bid_prices[1];
    assign bid_prices_2 = bid_prices[2]; assign bid_prices_3 = bid_prices[3];
    assign bid_prices_4 = bid_prices[4]; assign bid_prices_5 = bid_prices[5];
    assign bid_prices_6 = bid_prices[6]; assign bid_prices_7 = bid_prices[7];
    assign bid_prices_8 = bid_prices[8]; assign bid_prices_9 = bid_prices[9];

    assign bid_qtys_0 = bid_qtys[0]; assign bid_qtys_1 = bid_qtys[1];
    assign bid_qtys_2 = bid_qtys[2]; assign bid_qtys_3 = bid_qtys[3];
    assign bid_qtys_4 = bid_qtys[4]; assign bid_qtys_5 = bid_qtys[5];
    assign bid_qtys_6 = bid_qtys[6]; assign bid_qtys_7 = bid_qtys[7];
    assign bid_qtys_8 = bid_qtys[8]; assign bid_qtys_9 = bid_qtys[9];

    assign ask_prices_0 = ask_prices[0]; assign ask_prices_1 = ask_prices[1];
    assign ask_prices_2 = ask_prices[2]; assign ask_prices_3 = ask_prices[3];
    assign ask_prices_4 = ask_prices[4]; assign ask_prices_5 = ask_prices[5];
    assign ask_prices_6 = ask_prices[6]; assign ask_prices_7 = ask_prices[7];
    assign ask_prices_8 = ask_prices[8]; assign ask_prices_9 = ask_prices[9];

    assign ask_qtys_0 = ask_qtys[0]; assign ask_qtys_1 = ask_qtys[1];
    assign ask_qtys_2 = ask_qtys[2]; assign ask_qtys_3 = ask_qtys[3];
    assign ask_qtys_4 = ask_qtys[4]; assign ask_qtys_5 = ask_qtys[5];
    assign ask_qtys_6 = ask_qtys[6]; assign ask_qtys_7 = ask_qtys[7];
    assign ask_qtys_8 = ask_qtys[8]; assign ask_qtys_9 = ask_qtys[9];

    assign bid_depth = num_bid_levels;
    assign ask_depth = num_ask_levels;

    //==========================================================================
    // State Machine
    //==========================================================================

    localparam [2:0] IDLE    = 3'b000,          // inital state/waiting for output from ITCH parser
                     LOOKUP  = 3'b001,          // using lookup table
                     PROCESS = 3'b010,          // processing accoridng to differing requests
                     OUTPUT_STATE  = 3'b011;    // marks request as finished, returns to idle

    reg [2:0] state;

    // Processing variables
    reg [5:0] found_idx;
    reg found;
    reg [31:0] found_price;
    reg [31:0] found_qty;
    reg found_side;

    integer i;

    //==========================================================================
    // Main Logic
    //==========================================================================

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            msg_ready <= 1'b1;
            book_updated <= 1'b0;
            book_valid <= 1'b0;
            timestamp_out <= 64'd0;
            update_count <= 32'd0;
            add_count <= 32'd0;
            execute_count <= 32'd0;
            cancel_count <= 32'd0;
            delete_count <= 32'd0;
            num_bid_levels <= 4'd0;
            num_ask_levels <= 4'd0;

            for (i = 0; i < NUM_LEVELS; i = i + 1) begin
                bid_prices[i] <= 32'd0;
                bid_qtys[i] <= 32'd0;
                ask_prices[i] <= 32'hFFFFFFFF;
                ask_qtys[i] <= 32'd0;
            end

            for (i = 0; i < MAX_ORDERS; i = i + 1) begin
                order_ids[i] <= 64'd0;
                order_prices[i] <= 32'd0;
                order_qtys[i] <= 32'd0;
                order_sides[i] <= 1'b0;
                order_valid[i] <= 1'b0;
            end

            found_idx <= 6'd0;
            found <= 1'b0;
            found_price <= 32'd0;
            found_qty <= 32'd0;
            found_side <= 1'b0;

        end else begin
            case (state)
                IDLE: begin
                    book_updated <= 1'b0;
                    msg_ready <= 1'b1;

                    if (msg_valid) begin
                        msg_ready <= 1'b0;

                        // Add orders in idle don't need lookup
                        if (msg_type == 8'h41 || msg_type == 8'h46) begin
                            state <= PROCESS;
                        end else begin
                            state <= LOOKUP;
                        end
                    end
                end

                LOOKUP: begin
                    // Search for order in table
                    found <= 1'b0;
                    for (i = 0; i < MAX_ORDERS; i = i + 1) begin
                        if (order_valid[i] && order_ids[i] == order_id) begin
                            found <= 1'b1;
                            found_idx <= i;
                            found_price <= order_prices[i];
                            found_qty <= order_qtys[i];
                            found_side <= order_sides[i];
                        end
                    end
                    state <= PROCESS;
                end

                PROCESS: begin
                    case (msg_type)
                        8'h41, 8'h46: begin  // Add Order
                            add_count <= add_count + 32'd1;
                            add_order_to_book(price, shares, buy_sell, order_id);
                            book_valid <= 1'b1;
                            state <= OUTPUT_STATE;
                        end

                        8'h45: begin  // Execute
                            execute_count <= execute_count + 32'd1;
                            if (found) begin

                                // Full execution
                                if (shares >= found_qty) begin
                                    order_valid[found_idx] <= 1'b0;
                                    remove_qty_from_level(found_price, found_qty, found_side);

                                // partial execution
                                end else begin
                                    order_qtys[found_idx] <= found_qty - shares;
                                    remove_qty_from_level(found_price, shares, found_side);
                                end
                            end
                            state <= OUTPUT_STATE;
                        end

                        8'h58: begin  // Cancel
                            cancel_count <= cancel_count + 32'd1;
                            if (found) begin
                                if (shares >= found_qty) begin
                                    order_valid[found_idx] <= 1'b0;
                                    remove_qty_from_level(found_price, found_qty, found_side);
                                end else begin
                                    order_qtys[found_idx] <= found_qty - shares;
                                    remove_qty_from_level(found_price, shares, found_side);
                                end
                            end
                            state <= OUTPUT_STATE;
                        end

                        8'h44: begin  // Delete
                            delete_count <= delete_count + 32'd1;
                            if (found) begin
                                order_valid[found_idx] <= 1'b0;
                                remove_qty_from_level(found_price, found_qty, found_side);
                            end
                            state <= OUTPUT_STATE;
                        end

                        default: state <= OUTPUT_STATE;
                    endcase
                end

                OUTPUT_STATE: begin
                    book_updated <= 1'b1;
                    timestamp_out <= timestamp_in;
                    update_count <= update_count + 32'd1;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

    //==========================================================================
    // Helper Tasks
    //==========================================================================

    task add_order_to_book;
        input [31:0] new_price;
        input [31:0] new_qty;
        input new_side;
        input [63:0] new_order_id;
        integer idx, insert_pos, free_slot;
        reg slot_found;
        begin
            // Find free slot in order table
            slot_found = 1'b0;
            for (idx = 0; idx < MAX_ORDERS && !slot_found; idx = idx + 1) begin
                if (!order_valid[idx]) begin
                    free_slot = idx;
                    slot_found = 1'b1;
                end
            end

            if (slot_found) begin
                // Add to order table
                order_ids[free_slot] = new_order_id;
                order_prices[free_slot] = new_price;
                order_qtys[free_slot] = new_qty;
                order_sides[free_slot] = new_side;
                order_valid[free_slot] = 1'b1;

                // Add to price levels
                if (new_side) begin
                    // BID: insert in descending order

                    insert_pos = NUM_LEVELS;

                    //checks existing entires, if exists adds, else, stores insertion position
                    for (idx = 0; idx < num_bid_levels; idx = idx + 1) begin
                        if (bid_prices[idx] == new_price) begin
                            // Same price exists, add qty
                            bid_qtys[idx] = bid_qtys[idx] + new_qty;
                            insert_pos = NUM_LEVELS + 1;  // Signal: already handled
                        end else if (new_price > bid_prices[idx] && insert_pos == NUM_LEVELS) begin
                            insert_pos = idx;
                        end
                    end

                    // insert and shift (bid is not in the last position)
                    if (insert_pos < NUM_LEVELS && num_bid_levels < NUM_LEVELS) begin
                        // Shift and insert
                        for (idx = num_bid_levels; idx > insert_pos; idx = idx - 1) begin
                            bid_prices[idx] = bid_prices[idx-1];
                            bid_qtys[idx] = bid_qtys[idx-1];
                        end
                        bid_prices[insert_pos] = new_price;
                        bid_qtys[insert_pos] = new_qty;
                        num_bid_levels = num_bid_levels + 1;
                    
                    // append (bid is in last position)
                    end else if (insert_pos == NUM_LEVELS && num_bid_levels < NUM_LEVELS) begin
                        // Append at end
                        bid_prices[num_bid_levels] = new_price;
                        bid_qtys[num_bid_levels] = new_qty;
                        num_bid_levels = num_bid_levels + 1;
                    end
                end else begin
                    // ASK: insert in ascending order
                    insert_pos = NUM_LEVELS;

                    //checks existing entires, if exists adds, else, stores insertion position
                    for (idx = 0; idx < num_ask_levels; idx = idx + 1) begin
                        if (ask_prices[idx] == new_price) begin
                            ask_qtys[idx] = ask_qtys[idx] + new_qty;
                            insert_pos = NUM_LEVELS + 1;
                        end else if (new_price < ask_prices[idx] && insert_pos == NUM_LEVELS) begin
                            insert_pos = idx;
                        end
                    end

                    // insert and shift (bid is not in the last position)
                    if (insert_pos < NUM_LEVELS && num_ask_levels < NUM_LEVELS) begin
                        for (idx = num_ask_levels; idx > insert_pos; idx = idx - 1) begin
                            ask_prices[idx] = ask_prices[idx-1];
                            ask_qtys[idx] = ask_qtys[idx-1];
                        end
                        ask_prices[insert_pos] = new_price;
                        ask_qtys[insert_pos] = new_qty;
                        num_ask_levels = num_ask_levels + 1;

                    // append (bid is in last position)
                    end else if (insert_pos == NUM_LEVELS && num_ask_levels < NUM_LEVELS) begin
                        ask_prices[num_ask_levels] = new_price;
                        ask_qtys[num_ask_levels] = new_qty;
                        num_ask_levels = num_ask_levels + 1;
                    end
                end
            end
        end
    endtask

    task remove_qty_from_level;
        input [31:0] rem_price;
        input [31:0] rem_qty;
        input rem_side;
        integer idx, shift_idx;
        begin
            if (rem_side) begin
                // BID side
                for (idx = 0; idx < num_bid_levels; idx = idx + 1) begin
                    if (bid_prices[idx] == rem_price) begin
                        if (rem_qty >= bid_qtys[idx]) begin
                            // shift all entries
                            for (shift_idx = idx; shift_idx < num_bid_levels - 1; shift_idx = shift_idx + 1) begin
                                bid_prices[shift_idx] = bid_prices[shift_idx + 1];
                                bid_qtys[shift_idx] = bid_qtys[shift_idx + 1];
                            end
                            bid_prices[num_bid_levels - 1] = 32'd0;
                            bid_qtys[num_bid_levels - 1] = 32'd0;
                            num_bid_levels = num_bid_levels - 1;
                        end else begin
                            // Reduce qty
                            bid_qtys[idx] = bid_qtys[idx] - rem_qty;
                        end
                    end
                end
            end else begin
                // ASK side
                for (idx = 0; idx < num_ask_levels; idx = idx + 1) begin
                    if (ask_prices[idx] == rem_price) begin
                        if (rem_qty >= ask_qtys[idx]) begin
                            for (shift_idx = idx; shift_idx < num_ask_levels - 1; shift_idx = shift_idx + 1) begin
                                ask_prices[shift_idx] = ask_prices[shift_idx + 1];
                                ask_qtys[shift_idx] = ask_qtys[shift_idx + 1];
                            end
                            ask_prices[num_ask_levels - 1] = 32'hFFFFFFFF;
                            ask_qtys[num_ask_levels - 1] = 32'd0;
                            num_ask_levels = num_ask_levels - 1;
                        end else begin
                            ask_qtys[idx] = ask_qtys[idx] - rem_qty;
                        end
                    end
                end
            end
        end
    endtask

endmodule
