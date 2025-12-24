# ITCH Parser Module

**File:** `rtl/itch_parser.v`

## Purpose
Decode binary NASDAQ ITCH 5.0 protocol messages into structured order data.

## Implementation
**State Machine:** 5 states
- IDLE → READ_LENGTH → READ_TYPE → READ_PAYLOAD → OUTPUT

**Supported Message Types:**
- Type A (0x41): Add Order - 38 bytes
- Type E (0x45): Order Executed - 31 bytes
- Type X (0x58): Order Cancel - 25 bytes
- Type D (0x44): Order Delete - 21 bytes

**Field Extraction:**
- Order ID: 64-bit
- Shares: 32-bit
- Price: 32-bit (1/10000 of dollar)
- Buy/Sell: 1-bit flag
- Stock Symbol: 64-bit ASCII
- Stock Locate: 16-bit

## Interface
```verilog
Inputs:
  - data_in[7:0], data_valid, data_ready  // Byte stream from replay
  - timestamp_in[63:0]                    // Latency tracking

Outputs:
  - msg_type[7:0]      // 'A', 'E', 'X', 'D'
  - order_id[63:0]
  - shares[31:0]
  - price[31:0]
  - buy_sell           // 1=Buy, 0=Sell
  - stock_locate[15:0]
  - stock_symbol[63:0]
  - msg_valid, msg_ready
  - timestamp_out[63:0]
```

## Operation
1. Parse 2-byte big-endian length field
2. Extract message type byte
3. Extract fields based on message type and byte position
4. Output complete parsed message when done

## Performance
- **Latency:** <200ns worst case (38 cycles for Type A @ 100MHz)
- **Throughput:** Processes 1 message every ~40 cycles average
