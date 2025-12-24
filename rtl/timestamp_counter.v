//==============================================================================
// Module: timestamp_counter
// Description: Free-running 64-bit timestamp counter for latency measurement
//              Increments every clock cycle, providing nanosecond-precision
//              timestamps for the HFT pipeline.
//
// Clock: 100 MHz (10ns per cycle)
// Resolution: 10 nanoseconds
// Rollover: ~5,840 years
//==============================================================================

module timestamp_counter #(
    parameter CLOCK_FREQ_MHZ = 100  // Default: 100 MHz for Basys 3
)(
    input  wire         clk,
    input  wire         rst_n,      // Active-low reset
    output reg  [63:0]  timestamp   // Nanoseconds since reset
);

    // Calculate nanoseconds per clock cycle
    // For 100 MHz: 1 cycle = 10 ns
    localparam NS_PER_CYCLE = 1000 / CLOCK_FREQ_MHZ;

    // Free-running counter
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timestamp <= 64'd0;
        end else begin
            timestamp <= timestamp + NS_PER_CYCLE;
        end
    end

endmodule