//==============================================================================
// Testbench: tb_full_pipeline
// Description: Complete end-to-end test of HFT pipeline
//              Message Replay → ITCH Parser → Order Book
//
// Validates:
//   - Messages flow through entire pipeline
//   - Order book maintains correct state
//   - Best bid/ask prices update correctly
//   - Latency measurements are reasonable
//==============================================================================

`timescale 1ns / 1ps

module tb_full_pipeline;

    //==========================================================================
    // Clock and Reset
    //==========================================================================

    reg clk;
    reg rst_n;

    // 100 MHz clock (10ns period)
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    //==========================================================================
    // DUT Signals
    //==========================================================================

    // Message Replay
    reg         replay_enable;
    wire [7:0]  replay_data;
    wire        replay_valid;
    wire        replay_done;
    wire [15:0] replay_msg_count;

    // Parser
    wire        parser_ready;
    wire [7:0]  msg_type;
    wire [63:0] order_id;
    wire [31:0] shares;
    wire [31:0] price;
    wire        buy_sell;
    wire [15:0] stock_locate;
    wire [63:0] stock_symbol;
    wire        parser_msg_valid;
    wire [63:0] parser_timestamp_out;

    // Order Book
    wire        book_ready;
    wire [31:0] best_bid_price;
    wire [31:0] best_bid_qty;
    wire [31:0] best_ask_price;
    wire [31:0] best_ask_qty;
    wire        book_updated;
    wire        book_valid;
    wire [63:0] book_timestamp_out;
    wire [31:0] book_update_count;
    wire [31:0] book_add_count;
    wire [31:0] book_execute_count;
    wire [31:0] book_cancel_count;
    wire [31:0] book_delete_count;

    // Timestamp
    wire [63:0] timestamp;

    //==========================================================================
    // Instantiate Complete Pipeline
    //==========================================================================

    timestamp_counter #(
        .CLOCK_FREQ_MHZ(100)
    ) timestamp_inst (
        .clk(clk),
        .rst_n(rst_n),
        .timestamp(timestamp)
    );

    message_replay #(
        .ROM_SIZE(4096),
        .MSG_GAP_CYCLES(10)
    ) replay_inst (
        .clk(clk),
        .rst_n(rst_n),
        .enable(replay_enable),
        .data_out(replay_data),
        .data_valid(replay_valid),
        .replay_done(replay_done),
        .msg_count(replay_msg_count)
    );

    itch_parser parser_inst (
        .clk(clk),
        .rst_n(rst_n),
        .data_in(replay_data),
        .data_valid(replay_valid),
        .data_ready(parser_ready),
        .msg_type(msg_type),
        .order_id(order_id),
        .shares(shares),
        .price(price),
        .buy_sell(buy_sell),
        .stock_locate(stock_locate),
        .stock_symbol(stock_symbol),
        .msg_valid(parser_msg_valid),
        .msg_ready(book_ready),
        .timestamp_in(timestamp),
        .timestamp_out(parser_timestamp_out),
        .msg_count(),
        .error_count()
    );

    // Multi-level book outputs
    wire [31:0] bid_prices_0, bid_prices_1, bid_prices_2;
    wire [31:0] bid_qtys_0, bid_qtys_1, bid_qtys_2;
    wire [31:0] ask_prices_0, ask_prices_1, ask_prices_2;
    wire [31:0] ask_qtys_0, ask_qtys_1, ask_qtys_2;
    wire [3:0] bid_depth, ask_depth;

    order_book_l10 book_inst (
        .clk(clk),
        .rst_n(rst_n),
        .msg_type(msg_type),
        .order_id(order_id),
        .shares(shares),
        .price(price),
        .buy_sell(buy_sell),
        .stock_locate(stock_locate),
        .msg_valid(parser_msg_valid),
        .msg_ready(book_ready),
        .best_bid_price(best_bid_price),
        .best_bid_qty(best_bid_qty),
        .best_ask_price(best_ask_price),
        .best_ask_qty(best_ask_qty),
        .bid_prices_0(bid_prices_0), .bid_prices_1(bid_prices_1), .bid_prices_2(bid_prices_2),
        .bid_qtys_0(bid_qtys_0), .bid_qtys_1(bid_qtys_1), .bid_qtys_2(bid_qtys_2),
        .ask_prices_0(ask_prices_0), .ask_prices_1(ask_prices_1), .ask_prices_2(ask_prices_2),
        .ask_qtys_0(ask_qtys_0), .ask_qtys_1(ask_qtys_1), .ask_qtys_2(ask_qtys_2),
        .bid_depth(bid_depth),
        .ask_depth(ask_depth),
        .book_updated(book_updated),
        .book_valid(book_valid),
        .timestamp_in(parser_timestamp_out),
        .timestamp_out(book_timestamp_out),
        .update_count(book_update_count),
        .add_count(book_add_count),
        .execute_count(book_execute_count),
        .cancel_count(book_cancel_count),
        .delete_count(book_delete_count)
    );

    //==========================================================================
    // Monitor Order Book Updates
    //==========================================================================

    integer test_failures;

    always @(posedge clk) begin
        if (book_updated) begin
            $display("\n========================================");
            $display("Order Book Updated (Message #%0d)", book_update_count);
            $display("========================================");
            $display("Book Depth: %0d bid levels, %0d ask levels", bid_depth, ask_depth);
            $display("\nBID SIDE:");
            if (bid_depth > 0) $display("  L1: $%0d.%04d (%0d)", bid_prices_0/10000, bid_prices_0%10000, bid_qtys_0);
            if (bid_depth > 1) $display("  L2: $%0d.%04d (%0d)", bid_prices_1/10000, bid_prices_1%10000, bid_qtys_1);
            if (bid_depth > 2) $display("  L3: $%0d.%04d (%0d)", bid_prices_2/10000, bid_prices_2%10000, bid_qtys_2);
            $display("\nASK SIDE:");
            if (ask_depth > 0) $display("  L1: $%0d.%04d (%0d)", ask_prices_0/10000, ask_prices_0%10000, ask_qtys_0);
            if (ask_depth > 1) $display("  L2: $%0d.%04d (%0d)", ask_prices_1/10000, ask_prices_1%10000, ask_qtys_1);
            if (ask_depth > 2) $display("  L3: $%0d.%04d (%0d)", ask_prices_2/10000, ask_prices_2%10000, ask_qtys_2);
            $display("\nSpread:   $%0d.%04d",
                     (best_ask_price - best_bid_price) / 10000,
                     (best_ask_price - best_bid_price) % 10000);
            $display("Latency:  %0d ns", book_timestamp_out - timestamp);
            $display("========================================");
        end
    end

    //==========================================================================
    // Validation Logic
    //==========================================================================

    // Track expected book state after each message
    task validate_book_state;
        input [31:0] expected_bid_price;
        input [31:0] expected_bid_qty;
        input [31:0] expected_ask_price;
        input [31:0] expected_ask_qty;
        input [255:0] description;
        begin
            if (best_bid_price != expected_bid_price ||
                best_bid_qty != expected_bid_qty ||
                best_ask_price != expected_ask_price ||
                best_ask_qty != expected_ask_qty) begin
                $display("\n✗ VALIDATION FAILED: %s", description);
                $display("  Expected: Bid=$%0d.%04d (%0d), Ask=$%0d.%04d (%0d)",
                         expected_bid_price/10000, expected_bid_price%10000, expected_bid_qty,
                         expected_ask_price/10000, expected_ask_price%10000, expected_ask_qty);
                $display("  Got:      Bid=$%0d.%04d (%0d), Ask=$%0d.%04d (%0d)",
                         best_bid_price/10000, best_bid_price%10000, best_bid_qty,
                         best_ask_price/10000, best_ask_price%10000, best_ask_qty);
                test_failures = test_failures + 1;
            end else begin
                $display("✓ %s", description);
            end
        end
    endtask

    //==========================================================================
    // Test Sequence
    //==========================================================================

    initial begin
        $display("\n========================================");
        $display("Full Pipeline Testbench");
        $display("========================================\n");

        // Initialize
        rst_n = 0;
        replay_enable = 0;
        test_failures = 0;

        // Reset
        #20;
        rst_n = 1;
        #10;

        $display("Starting full pipeline test...\n");
        $display("Messages:");
        $display("  1. Add BUY  1000 AAPL @ $100.00");
        $display("  2. Add SELL  500 AAPL @ $100.05");
        $display("  3. Add BUY  2000 AAPL @ $ 99.98");
        $display("  4. Execute 300 shares (Order 1)");
        $display("  5. Cancel 200 shares (Order 2)");
        $display("  6. Delete Order 3\n");

        replay_enable = 1;

        // Wait for messages to propagate
        // Message 1: BUY 1000 @ $100.00
        wait(book_update_count == 1);
        @(posedge clk);
        #10;
        validate_book_state(32'd1000000, 32'd1000, 32'hFFFFFFFF, 32'd0,
                            "After Msg 1: Best bid = $100.00 (1000)");

        // Message 2: SELL 500 @ $100.05
        wait(book_update_count == 2);
        @(posedge clk);
        #10;
        validate_book_state(32'd1000000, 32'd1000, 32'd1000500, 32'd500,
                            "After Msg 2: Best ask = $100.05 (500)");

        // Message 3: BUY 2000 @ $99.98 (now tracked in L10 book as level 2!)
        wait(book_update_count == 3);
        @(posedge clk);
        #10;
        if (bid_depth == 2 && bid_prices_1 == 32'd999800 && bid_qtys_1 == 32'd2000) begin
            $display("✓ After Msg 3: Level 2 bid = $99.98 (2000)");
        end else begin
            $display("✗ After Msg 3 FAILED: Expected L2 bid");
            test_failures = test_failures + 1;
        end

        // Message 4: Execute 300 from Order 1 (best bid)
        wait(book_update_count == 4);
        @(posedge clk);
        #10;
        validate_book_state(32'd1000000, 32'd700, 32'd1000500, 32'd500,
                            "After Msg 4: Best bid reduced to 700");

        // Message 5: Cancel 200 from Order 2 (best ask)
        wait(book_update_count == 5);
        @(posedge clk);
        #10;
        validate_book_state(32'd1000000, 32'd700, 32'd1000500, 32'd300,
                            "After Msg 5: Best ask reduced to 300");

        // Message 6: Delete Order 3 (should remove L2 bid)
        wait(book_update_count == 6);
        @(posedge clk);
        #10;
        if (bid_depth == 1) begin
            $display("✓ After Msg 6: Order 3 deleted, depth = 1");
        end else begin
            $display("✗ After Msg 6 FAILED: Expected depth = 1");
            test_failures = test_failures + 1;
        end

        // Wait for replay to complete
        wait(replay_done);
        #500;

        $display("\n========================================");
        $display("Test Results");
        $display("========================================");
        $display("Messages replayed:    %0d", replay_msg_count);
        $display("Book updates:         %0d", book_update_count);
        $display("  Add orders:         %0d", book_add_count);
        $display("  Executions:         %0d", book_execute_count);
        $display("  Cancels:            %0d", book_cancel_count);
        $display("  Deletes:            %0d", book_delete_count);
        $display("\nFinal Book State:");
        $display("  Best Bid: $%0d.%04d (%0d shares)",
                 best_bid_price / 10000, best_bid_price % 10000, best_bid_qty);
        $display("  Best Ask: $%0d.%04d (%0d shares)",
                 best_ask_price / 10000, best_ask_price % 10000, best_ask_qty);
        $display("  Spread:   $%0d.%04d",
                 (best_ask_price - best_bid_price) / 10000,
                 (best_ask_price - best_bid_price) % 10000);

        if (test_failures == 0 && book_update_count == 6) begin
            $display("\n✓ ALL TESTS PASSED\n");
        end else begin
            $display("\n✗ TESTS FAILED: %0d failures, expected 6 updates got %0d\n",
                     test_failures, book_update_count);
        end

        $display("========================================\n");

        #100;
        $finish;
    end

    //==========================================================================
    // Timeout Watchdog
    //==========================================================================

    initial begin
        #200000;  // 200 microseconds timeout
        $display("\n✗ ERROR: Testbench timeout!");
        $finish;
    end

    //==========================================================================
    // VCD Dump for Waveform Viewing
    //==========================================================================

    initial begin
        $dumpfile("tb_full_pipeline.vcd");
        $dumpvars(0, tb_full_pipeline);
    end

endmodule
