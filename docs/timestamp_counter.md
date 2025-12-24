# Timestamp Counter Module

**File:** `rtl/timestamp_counter.v`

## Purpose
Cycle-accurate latency measurement for performance profiling.

## Implementation
- **Counter:** 64-bit free-running counter
- **Increment:** +1 every clock cycle
- **Range:** 2^64 cycles = 584 years @ 100MHz
- **Behavior:** Wraps around on overflow

## Interface
```verilog
Inputs:
  - clk, rst_n

Outputs:
  - timestamp[63:0]  // Current cycle count
```

## Operation
Simple counter that increments every cycle. Used by other modules to timestamp events and measure end-to-end latency.

## Performance
- **Resolution:** 10ns @ 100MHz
- **Overhead:** Negligible (single 64-bit counter)
