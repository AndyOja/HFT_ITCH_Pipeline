# HFT FPGA Project - Quick Reference

## Project Goal
Build an FPGA-based ITCH protocol parser + limit order book + latency measurement system to demonstrate HFT-relevant skills for recruiting.

## Target Performance
- **Parse Latency:** <200 ns
- **Book Update:** <300 ns
- **Total End-to-End:** <500 ns

---

## Pipeline Architecture

```
[ROM Replay] → [ITCH Parser] → [Order Book] → [Display/Stats]
     ↓             ↓              ↓               ↓
   [T0]          [T1]           [T2]           [T3]
     └────────── Latency Measurement ──────────┘
```

**Wire-speed operation:** 1 byte per clock cycle (10ns @ 100MHz)

---

## Component 1: ITCH Parser
**File:** `rtl/itch_parser.v`

**Purpose:** Decode binary NASDAQ ITCH 5.0 messages into structured data

**Key Functions:**
- Read 2-byte message length
- Identify message type (A/F/E/X/D)
- Extract fields: order_id, shares, price, buy_sell
- Output structured data to order book

**State Machine:**
```
IDLE → READ_LENGTH → READ_TYPE → READ_PAYLOAD → OUTPUT
```

**Critical Messages to Support:**
- **Type A:** Add Order (no MPID)
- **Type F:** Add Order (with MPID)
- **Type E:** Order Executed
- **Type X:** Order Cancel
- **Type D:** Order Delete

**ITCH Message Format Example (Type A - Add Order):**
```
Bytes 0-1:   Message Length (36)
Byte 2:      Type ('A' = 0x41)
Bytes 3-4:   Stock Locate
Bytes 7-12:  Timestamp
Bytes 13-20: Order Reference Number (ID)
Byte 21:     Buy/Sell Indicator ('B'/'S')
Bytes 22-25: Shares (quantity)
Bytes 26-33: Stock Symbol (8 chars, padded)
Bytes 34-37: Price (in 1/10000 of dollar)
```

**Inputs:**
- `data_in[7:0]` - byte stream from UART
- `data_valid` - byte ready signal

**Outputs:**
- `msg_type[7:0]` - 'A', 'E', 'X', 'D', 'F'
- `order_id[63:0]` - unique order identifier
- `shares[31:0]` - quantity
- `price[31:0]` - price in 1/10000 dollar (e.g., 1000000 = $100.00)
- `buy_sell` - 1=buy, 0=sell
- `msg_valid` - parsed message ready

---

## Component 2: Order Book Engine
**File:** `rtl/order_book_l10.v`

**Purpose:** Maintain market state - track buy/sell orders across 10 price levels per side

### Multi-Level Book (L10)

**Production-grade order book with 10 levels of depth**

Tracks 10 price levels per side:
- 10 bid levels (sorted descending by price)
- 10 ask levels (sorted ascending by price)
- Order ID lookup table (64 entries for E/X/D matching)
- Automatic price-sorted insertion and removal

**Key Features:**
- **Price-sorted levels:** Bids high→low, Asks low→high
- **Order tracking:** 64-entry hash table maps order_id → price/qty/side
- **Incremental updates:** Updates only affected levels, no full rebuild
- **Depth reporting:** Reports number of valid levels (0-10)

**Logic:**
- **Add Order (A/F):** Insert at correct price level, maintain sort order, shift levels if needed
- **Execute (E):** Lookup order by ID, reduce qty at that price level
- **Cancel (X):** Same as execute
- **Delete (D):** Remove order from table and price level

**Outputs:**
- `best_bid_price[31:0]`, `best_bid_qty[31:0]` (Best bid - Level 0)
- `best_ask_price[31:0]`, `best_ask_qty[31:0]` (Best ask - Level 0)
- `bid_prices_0..9[31:0]` (All 10 bid levels)
- `bid_qtys_0..9[31:0]` (Quantities at each level)
- `ask_prices_0..9[31:0]` (All 10 ask levels)
- `ask_qtys_0..9[31:0]` (Quantities at each level)
- `bid_depth[3:0]`, `ask_depth[3:0]` (Number of active levels)

---

## Component 3: Latency Measurement
**File:** `rtl/latency_tracker.v`

**Purpose:** Prove performance with nanosecond-precision measurements

**Implementation:**
- Free-running 64-bit timestamp counter (increments every 10ns @ 100MHz)
- Capture timestamps at each pipeline stage
- Calculate deltas: `latency = timestamp_out - timestamp_in`

**Statistics to Track:**
- Average latency (parse, book, total)
- Min latency
- Max latency
- Message count

**Outputs:**
- Display on 7-segment display
- Export via UART for analysis

---

## Component 4: Input Interface
**File:** `rtl/message_replay.v`

**Implementation: ROM-based Message Replay (PRIMARY)**
- Hardcode ITCH messages directly in Verilog using `initial` blocks
- Replay at wire speed (1 byte per clock cycle @ 100MHz = 10ns/byte)
- Deterministic and fast - shows true FPGA performance
- No external files needed

**Message Replay Controller:**
- Simple counter that steps through ROM addresses
- Outputs 1 byte per cycle with valid signal
- Can be configured to pause between messages or run continuously     
---