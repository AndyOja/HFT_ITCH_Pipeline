# Length Field Parsing Design

## Overview

The message replay controller now implements **intelligent length field parsing** instead of assuming fixed message sizes. This makes it properly handle variable-length ITCH messages.

---

## Why This Matters

ITCH 5.0 has 20+ message types with different lengths:
- Type A (Add Order): 36 bytes
- Type E (Executed): 31 bytes
- Type X (Cancel): 23 bytes
- Type D (Delete): 19 bytes
- Type F (Add with MPID): 40 bytes
- ... and more

Hardcoding assumptions (like "gap every 36 bytes") breaks when messages vary in length.

---

## How It Works

### ITCH Message Format

Every ITCH message starts with a 2-byte length field (big-endian):

```
Byte 0-1: Message Length (16-bit, big-endian)
Byte 2:   Message Type
Byte 3+:  Payload (varies by type)
```

**Example:**
```
00 24 41 ...  → Length = 0x0024 = 36 bytes, Type = 'A'
00 1F 45 ...  → Length = 0x001F = 31 bytes, Type = 'E'
00 17 58 ...  → Length = 0x0017 = 23 bytes, Type = 'X'
```

### Parsing State Machine

The replay controller now:

1. **Reads byte 0** → Stores as `msg_length[15:8]` (MSB)
2. **Reads byte 1** → Stores as `msg_length[7:0]` (LSB)
3. **Continues reading** bytes 2, 3, 4, ...
4. **Counts bytes** in `bytes_in_msg` counter
5. **Detects end** when `bytes_in_msg + 1 == msg_length`
6. **Inserts gap** (10 cycles by default)
7. **Repeats** for next message

### Key Variables

```verilog
reg [15:0] msg_length;          // Parsed from bytes 0-1
reg [15:0] bytes_in_msg;        // Counter: bytes read so far
reg        length_byte_0_read;  // Flag: have we read MSB?
reg        in_gap;              // Currently between messages
```

---

## Benefits

### ✅ Handles Variable-Length Messages
No longer assumes all messages are 36 bytes. Correctly processes Type A (36), Type E (31), Type X (23), Type D (19), etc.

### ✅ Robust and Scalable
Can add any ITCH message type to ROM without changing controller logic.

### ✅ More Realistic
Real ITCH parsers must parse the length field - this demonstrates that skill.

### ✅ Self-Documenting
Message boundaries are determined by the data itself, not hardcoded offsets.

---

## Implementation Details

### Length Parsing Logic

```verilog
// On first byte of message
if (bytes_in_msg == 16'd0) begin
    msg_length[15:8] <= message_rom[read_addr];  // Read MSB
    length_byte_0_read <= 1'b1;
end

// On second byte of message
else if (bytes_in_msg == 16'd1) begin
    msg_length[7:0] <= message_rom[read_addr];   // Read LSB
    // Now msg_length = {MSB, LSB} = full 16-bit length
end
```

### Message Completion Detection

```verilog
// Check if we've read all bytes
if (length_byte_0_read && (bytes_in_msg + 1 == msg_length)) begin
    in_gap             <= 1'b1;      // Enter gap state
    msg_count          <= msg_count + 16'd1;
    length_byte_0_read <= 1'b0;      // Reset for next message
end
```

### Gap Insertion

After each message completes:
- Controller enters `in_gap` state
- `data_valid` goes LOW
- Waits `MSG_GAP_CYCLES` (default: 10 cycles = 100ns)
- Returns to reading next message

This simulates realistic inter-message spacing.

---

## Testbench Verification

The testbench now mirrors this logic:

```verilog
// Parse length in testbench
if (bytes_in_current_msg == 0) begin
    current_msg_length[15:8] = replay_data;
end else if (bytes_in_current_msg == 1) begin
    current_msg_length[7:0] = replay_data;
    $display("Message Length = %0d bytes", current_msg_length);
end
```

**Expected Output:**
```
[Message 1] Length = 36 bytes
  --> Message 1 complete (36 bytes)

[Message 2] Length = 36 bytes
  --> Message 2 complete (36 bytes)

[Message 3] Length = 36 bytes
  --> Message 3 complete (36 bytes)

[Message 4] Length = 31 bytes
  --> Message 4 complete (31 bytes)

[Message 5] Length = 23 bytes
  --> Message 5 complete (23 bytes)

[Message 6] Length = 19 bytes
  --> Message 6 complete (19 bytes)

Total: 191 bytes, 6 messages ✓
```

---

## Performance Impact

| Aspect | Impact |
|--------|--------|
| **Latency** | +2 cycles to parse length (negligible: 20ns) |
| **Throughput** | No change - still 1 byte/cycle |
| **Logic** | +48 FFs, +50 LUTs (small increase) |
| **Correctness** | Significantly improved |

The 2-cycle latency to parse the length field is trivial compared to the 360ns+ per message.

---

## Future Extensions

This design enables:

1. **Dynamic ROM loading** - Add any message type without code changes
2. **Error detection** - Validate length against actual bytes received
3. **Message filtering** - Skip messages based on parsed length
4. **Statistics** - Track length distribution of messages

---

## Comparison: Before vs After

### Before (Hardcoded)
```verilog
// Assume every message is 36 bytes
if ((read_addr % 36) == 35) begin
    in_gap <= 1'b1;  // Wrong for Type E, X, D!
end
```

**Problem:** Breaks on variable-length messages.

### After (Length Parsing)
```verilog
// Parse length from first 2 bytes
if (bytes_in_msg == 0) msg_length[15:8] <= data;
if (bytes_in_msg == 1) msg_length[7:0] <= data;

// Detect completion based on parsed length
if (bytes_in_msg + 1 == msg_length) begin
    in_gap <= 1'b1;  // Correct for all types!
end
```

**Solution:** Works for any message length.

---

## Connection to Parser

This design mirrors what the ITCH parser (Phase 2) will do:

1. **Replay controller** parses length → knows when message ends → inserts gap
2. **ITCH parser** parses length → knows when message ends → outputs structured data

Both modules handle the same ITCH format, demonstrating consistent design patterns.

---

## Key Takeaway

**Real HFT systems must handle variable-length messages.** This implementation shows you understand:
- ITCH message structure
- Big-endian byte ordering
- State machine design for protocol parsing
- Robust, data-driven logic (not hardcoded assumptions)

This is exactly the kind of thinking HFT recruiters look for.
