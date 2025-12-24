# Message Replay Module

**File:** `rtl/message_replay.v`

## Purpose
ROM-based ITCH message source for simulation and testing. Streams pre-encoded ITCH messages at wire speed.

## Implementation
- **Storage:** 4KB block RAM holding hardcoded ITCH messages
- **Streaming:** 1 byte per clock cycle (wire-speed replay)
- **Length Parsing:** Automatically parses 2-byte big-endian length field to determine message boundaries
- **Inter-message Gap:** Configurable pause between messages (default: 10 cycles)

## Interface
```verilog
Inputs:
  - clk, rst_n
  - enable         // Start/continue replay

Outputs:
  - data_out[7:0]  // Byte stream to parser
  - data_valid     // Valid byte available
  - replay_done    // All messages sent
  - msg_count[15:0] // Number of messages replayed
```

## Operation
1. Reads first 2 bytes to determine message length
2. Streams entire message byte-by-byte
3. Inserts configurable gap between messages
4. Repeats until ROM exhausted

## Performance
- **Throughput:** 1 byte/cycle = 100 MB/s @ 100MHz
- **Capacity:** ~100 messages in 4KB ROM
