//==============================================================================
// Testbench: tb_parser
// Description: Test ITCH parser with message replay
//              Verifies parser correctly decodes all message types
//==============================================================================

`timescale 1ns / 1ps

module tb_parser;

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
    wire        msg_valid;
    reg         msg_ready;
    wire [31:0] parser_msg_count;
    wire [31:0] parser_error_count;

    // Timestamp
    wire [63:0] timestamp;
    wire [63:0] parser_timestamp_out;

    //==========================================================================
    // Instantiate DUTs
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
        .msg_valid(msg_valid),
        .msg_ready(msg_ready),
        .timestamp_in(timestamp),
        .timestamp_out(parser_timestamp_out),
        .msg_count(parser_msg_count),
        .error_count(parser_error_count)
    );

    //==========================================================================
    // Helper Function: Convert stock symbol to string
    //==========================================================================

    function [63:0] symbol_to_string;
        input [63:0] symbol;
        begin
            symbol_to_string = symbol;
        end
    endfunction

    //==========================================================================
    // Monitor Parsed Messages
    //==========================================================================

    integer passed_tests;
    integer failed_tests;

    always @(posedge clk) begin
        if (msg_valid && msg_ready) begin
            $display("\n========================================");
            $display("Parsed Message #%0d", parser_msg_count + 1);
            $display("========================================");
            $display("Type:         0x%02h ('%c')", msg_type, msg_type);
            $display("Stock Locate: %0d", stock_locate);
            $display("Order ID:     %0d", order_id);

            case (msg_type)
                8'h41: begin  // Type A: Add Order
                    $display("Shares:       %0d", shares);
                    $display("Price:        $%0d.%04d", price / 10000, price % 10000);
                    $display("Side:         %s", buy_sell ? "BUY" : "SELL");
                    $display("Symbol:       %s", stock_symbol);

                    // Validate Message 1: BUY 1000 AAPL @ $100.00
                    if (parser_msg_count == 0) begin
                        if (order_id == 64'd1 && shares == 32'd1000 &&
                            price == 32'd1000000 && buy_sell == 1'b1) begin
                            $display("✓ Message 1 validated");
                            passed_tests = passed_tests + 1;
                        end else begin
                            $display("✗ Message 1 FAILED");
                            failed_tests = failed_tests + 1;
                        end
                    end
                    // Validate Message 2: SELL 500 AAPL @ $100.05
                    else if (parser_msg_count == 1) begin
                        if (order_id == 64'd2 && shares == 32'd500 &&
                            price == 32'd1000500 && buy_sell == 1'b0) begin
                            $display("✓ Message 2 validated");
                            passed_tests = passed_tests + 1;
                        end else begin
                            $display("✗ Message 2 FAILED");
                            failed_tests = failed_tests + 1;
                        end
                    end
                    // Validate Message 3: BUY 2000 AAPL @ $99.98
                    else if (parser_msg_count == 2) begin
                        if (order_id == 64'd3 && shares == 32'd2000 &&
                            price == 32'd999800 && buy_sell == 1'b1) begin
                            $display("✓ Message 3 validated");
                            passed_tests = passed_tests + 1;
                        end else begin
                            $display("✗ Message 3 FAILED");
                            failed_tests = failed_tests + 1;
                        end
                    end
                end

                8'h45: begin  // Type E: Order Executed
                    $display("Executed Shares: %0d", shares);
                    // Validate Message 4: Execute 300 shares of Order 1
                    if (order_id == 64'd1 && shares == 32'd300) begin
                        $display("✓ Message 4 validated");
                        passed_tests = passed_tests + 1;
                    end else begin
                        $display("✗ Message 4 FAILED");
                        failed_tests = failed_tests + 1;
                    end
                end

                8'h58: begin  // Type X: Order Cancel
                    $display("Canceled Shares: %0d", shares);
                    // Validate Message 5: Cancel 200 shares of Order 2
                    if (order_id == 64'd2 && shares == 32'd200) begin
                        $display("✓ Message 5 validated");
                        passed_tests = passed_tests + 1;
                    end else begin
                        $display("✗ Message 5 FAILED");
                        failed_tests = failed_tests + 1;
                    end
                end

                8'h44: begin  // Type D: Order Delete
                    $display("(Full deletion)");
                    // Validate Message 6: Delete Order 3
                    if (order_id == 64'd3) begin
                        $display("✓ Message 6 validated");
                        passed_tests = passed_tests + 1;
                    end else begin
                        $display("✗ Message 6 FAILED");
                        failed_tests = failed_tests + 1;
                    end
                end

                default: begin
                    $display("✗ Unknown message type!");
                    failed_tests = failed_tests + 1;
                end
            endcase

            $display("Latency:      %0d ns", parser_timestamp_out - timestamp);
            $display("========================================\n");
        end
    end

    //==========================================================================
    // Test Sequence
    //==========================================================================

    initial begin
        $display("\n========================================");
        $display("ITCH Parser Testbench");
        $display("========================================\n");

        // Initialize
        rst_n = 0;
        replay_enable = 0;
        msg_ready = 1;  // Always ready to accept
        passed_tests = 0;
        failed_tests = 0;

        // Reset
        #20;
        rst_n = 1;
        #10;

        $display("Starting message replay and parsing...\n");

        replay_enable = 1;

        // Wait for all messages to be parsed
        wait(replay_done);
        #200;  // Extra time for last message to propagate

        $display("\n========================================");
        $display("Test Results");
        $display("========================================");
        $display("Messages parsed:  %0d", parser_msg_count);
        $display("Parse errors:     %0d", parser_error_count);
        $display("Tests passed:     %0d", passed_tests);
        $display("Tests failed:     %0d", failed_tests);
        $display("Expected msgs:    6");

        if (parser_msg_count == 6 && parser_error_count == 0 && failed_tests == 0) begin
            $display("\n✓ ALL TESTS PASSED\n");
        end else begin
            $display("\n✗ SOME TESTS FAILED\n");
        end

        $display("========================================\n");

        #100;
        $finish;
    end

    //==========================================================================
    // Timeout Watchdog
    //==========================================================================

    initial begin
        #100000;  // 100 microseconds timeout
        $display("\n✗ ERROR: Testbench timeout!");
        $finish;
    end

    //==========================================================================
    // VCD Dump for Waveform Viewing
    //==========================================================================

    initial begin
        $dumpfile("tb_parser.vcd");
        $dumpvars(0, tb_parser);
    end

endmodule
