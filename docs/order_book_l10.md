# Order Book L10 Module

**File:** `rtl/order_book_l10.v`

## Purpose
Maintain sorted, multi-level order book with 10 price levels per side.

## Implementation
**Data Structures:**
- **Price Levels:** 10 levels per side (bid/ask), sorted arrays
- **Order Table:** 64-entry lookup table storing (ID, price, qty, side, valid)
- **Aggregation:** Quantities summed at each price level

**Algorithms:**
- **Add Order:** Insertion sort into price levels (O(n), n≤10)
- **Execute:** Reduce quantity at price level (O(1))
- **Cancel:** Partial quantity reduction (O(1)) or full removal with shift (O(n))
- **Delete:** Remove order and shift levels if needed (O(n))

**State Machine:** 4 states
- IDLE → LOOKUP → PROCESS → OUTPUT_STATE

## Interface
```verilog
Inputs:
  - msg_type[7:0], msg_valid, msg_ready
  - order_id[63:0]
  - shares[31:0]
  - price[31:0]
  - buy_sell
  - timestamp_in[63:0]

Outputs:
  - best_bid_price[31:0], best_bid_qty[31:0]
  - best_ask_price[31:0], best_ask_qty[31:0]
  - bid_prices[9:0][31:0], bid_qtys[9:0][31:0]  // L10 depth
  - ask_prices[9:0][31:0], ask_qtys[9:0][31:0]  // L10 depth
  - num_bid_levels, num_ask_levels
  - book_valid, book_updated
  - timestamp_out[63:0]
```

## Operation
1. **LOOKUP:** Search 64-entry order table for matching order ID
2. **PROCESS:** Execute operation based on message type
3. **OUTPUT_STATE:** Signal book updated and return to IDLE

**Tasks:**
- `add_order_to_book()`: Insert order into table and price level
- `add_qty_to_level()`: Insertion sort new price or aggregate existing
- `remove_qty_from_level()`: Reduce or remove price level

## Performance
- **Add Latency:** ~30 cycles (10 comparisons for insertion sort)
- **Execute Latency:** ~10 cycles (direct quantity reduction)
- **Capacity:** 64 concurrent orders, 10 price levels per side
