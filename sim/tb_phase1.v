//==============================================================================
// Testbench: tb_phase1
// Description: Verify Phase 1 infrastructure (message replay + timestamp)
//              Tests that ROM replays messages correctly and timestamp advances
//==============================================================================

`timescale 1ns / 1ps

module tb_phase1;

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

    // Timestamp
    wire [63:0] timestamp;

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

    //==========================================================================
    // Monitor and Capture
    //==========================================================================

    integer byte_count;
    integer msg_num;

    // Track message parsing
    reg [15:0] current_msg_length;
    reg [15:0] bytes_in_current_msg;
    reg [15:0] last_msg_count;

    initial begin
        current_msg_length = 0;
        bytes_in_current_msg = 0;
        last_msg_count = 0;
    end

    // Monitor data output and parse length field
    always @(posedge clk) begin
        if (replay_valid) begin
            // Parse length field from first 2 bytes
            if (bytes_in_current_msg == 0) begin
                current_msg_length[15:8] = replay_data;
            end else if (bytes_in_current_msg == 1) begin
                current_msg_length[7:0] = replay_data;
                $display("\n[Message %0d] Length = %0d bytes", last_msg_count + 1, current_msg_length);
            end

            $display("  [T=%0dns] Byte %0d: 0x%02h",
                     $time, bytes_in_current_msg, replay_data);

            byte_count = byte_count + 1;
            bytes_in_current_msg = bytes_in_current_msg + 1;
        end

        // Detect message completion (gap starts)
        if (replay_msg_count > last_msg_count) begin
            $display("  --> Message %0d complete (%0d bytes)\n",
                     replay_msg_count, current_msg_length);
            last_msg_count = replay_msg_count;
            bytes_in_current_msg = 0;
        end
    end

    //==========================================================================
    // Test Sequence
    //==========================================================================

    initial begin
        $display("\n========================================");
        $display("Phase 1 Infrastructure Testbench");
        $display("========================================\n");

        // Initialize
        rst_n = 0;
        replay_enable = 0;
        byte_count = 0;
        msg_num = 0;

        // Reset
        #20;
        rst_n = 1;
        #10;

        $display("Test 1: Verify timestamp counter");
        $display("Expected: Timestamp increments by 10ns per cycle\n");

        repeat(5) @(posedge clk);
        if (timestamp == 50) begin
            $display("✓ Timestamp counter working: %0d ns\n", timestamp);
        end else begin
            $display("✗ ERROR: Timestamp = %0d ns (expected 50 ns)\n", timestamp);
        end

        $display("\nTest 2: Start message replay");
        $display("Expected: 6 messages, 191 bytes total\n");

        replay_enable = 1;

        // Wait for replay to complete
        wait(replay_done);
        @(posedge clk);

        $display("\n========================================");
        $display("Replay Complete");
        $display("========================================");
        $display("Total bytes sent: %0d", byte_count);
        $display("Total messages:   %0d", replay_msg_count);
        $display("Final timestamp:  %0d ns", timestamp);
        $display("Expected bytes:   191");
        $display("Expected msgs:    6");

        if (byte_count == 191 && replay_msg_count == 6) begin
            $display("\n✓ ALL TESTS PASSED\n");
        end else begin
            $display("\n✗ TEST FAILED\n");
        end

        $display("========================================\n");

        #100;
        $finish;
    end

    //==========================================================================
    // Timeout Watchdog
    //==========================================================================

    initial begin
        #50000;  // 50 microseconds timeout
        $display("\n✗ ERROR: Testbench timeout!");
        $finish;
    end

    //==========================================================================
    // VCD Dump for Waveform Viewing
    //==========================================================================

    initial begin
        $dumpfile("tb_phase1.vcd");
        $dumpvars(0, tb_phase1);
    end

endmodule
