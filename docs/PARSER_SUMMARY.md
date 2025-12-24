# ITCH Parser - Quick Reference

## What It Does

Converts binary ITCH bytes → Structured order data

**Input:** `0x00 0x24 0x41 0x00 0x01 ... (36 bytes)`
**Output:** `msg_type='A', order_id=1, shares=1000, price=$100.00, buy_sell=BUY`

---

## State Flow

```
IDLE → READ_LENGTH → READ_TYPE → READ_PAYLOAD → OUTPUT → IDLE
 ↓         ↓             ↓             ↓            ↓
T=0      T=20ns       T=30ns       T=360ns      T=370ns
```

---

## Message Types Supported

| Type | Bytes | What It Does | Fields Extracted |
|------|-------|--------------|------------------|
| A | 36 | Add new order | order_id, price, shares, buy/sell, symbol |
| E | 31 | Execute order | order_id, executed_shares |
| X | 23 | Cancel order | order_id, canceled_shares |
| D | 19 | Delete order | order_id |

---

## Key Features

✅ **Big-endian parsing** (network byte order)
✅ **Variable-length messages** (19-36 bytes)
✅ **Backpressure support** (won't overflow downstream)
✅ **Latency tracking** (nanosecond timestamps)
✅ **Error counting** (unknown message types)

---

## Interface Signals

### From message_replay:
- `data_in[7:0]` - One byte at a time
- `data_valid` - Byte ready

### To order_book:
- `msg_type[7:0]` - 'A', 'E', 'X', 'D'
- `order_id[63:0]` - Order reference
- `shares[31:0]` - Quantity
- `price[31:0]` - Price × 10,000
- `buy_sell` - 1=BUY, 0=SELL
- `stock_symbol[63:0]` - "AAPL    "
- `msg_valid` - Data ready

---

## Test It

```bash
vivado -mode batch -source scripts/run_parser_sim.tcl
```

**Expected:** 6 messages parsed, 0 errors, all validations pass

---

## Performance

- **Parse latency:** 200-380 ns (depends on message length)
- **Throughput:** 1 message every ~400-600 ns (including gaps)
- **Resource usage:** ~500 LUTs, ~400 FFs (estimate)

---

## What's Next

Phase 3: **Order Book** - Maintains market state using parsed data