# ITCH 5.0 Message Reference - Quick Guide

This document shows the exact byte layout of ITCH messages used in this project.

---

## Message Type A: Add Order (No MPID)

**Total Length:** 36 bytes

| Offset | Field | Bytes | Type | Description | Example |
|--------|-------|-------|------|-------------|---------|
| 0-1 | Message Length | 2 | uint16 | Always 0x0024 (36) | `00 24` |
| 2 | Message Type | 1 | char | Always 'A' (0x41) | `41` |
| 3-4 | Stock Locate | 2 | uint16 | Symbol identifier | `00 01` |
| 5-6 | Tracking Number | 2 | uint16 | Internal tracking | `00 00` |
| 7-12 | Timestamp | 6 | uint48 | Nanoseconds since midnight | `00 00 00 00 00 01` |
| 13-20 | Order Reference | 8 | uint64 | Unique order ID | `00 00 00 00 00 00 00 01` |
| 21 | Buy/Sell | 1 | char | 'B' (0x42) or 'S' (0x53) | `42` (Buy) |
| 22-25 | Shares | 4 | uint32 | Order quantity | `00 00 03 E8` (1000) |
| 26-33 | Stock | 8 | char[8] | Symbol (space-padded) | `41 41 50 4C 20 20 20 20` ("AAPL    ") |
| 34-37 | Price | 4 | uint32 | Price × 10,000 | `00 0F 42 40` (1,000,000 = $100.00) |

**Example Message 1: BUY 1000 AAPL @ $100.00**
```
00 24 41 00 01 00 00 00 00 00 00 00 01 00 00 00
00 00 00 00 01 42 00 00 03 E8 41 41 50 4C 20 20
20 20 00 0F 42 40
```

---

## Message Type E: Order Executed

**Total Length:** 31 bytes

| Offset | Field | Bytes | Type | Description | Example |
|--------|-------|-------|------|-------------|---------|
| 0-1 | Message Length | 2 | uint16 | Always 0x001F (31) | `00 1F` |
| 2 | Message Type | 1 | char | Always 'E' (0x45) | `45` |
| 3-4 | Stock Locate | 2 | uint16 | Symbol identifier | `00 01` |
| 5-6 | Tracking Number | 2 | uint16 | Internal tracking | `00 00` |
| 7-12 | Timestamp | 6 | uint48 | Nanoseconds since midnight | `00 00 00 00 00 04` |
| 13-20 | Order Reference | 8 | uint64 | Order ID being executed | `00 00 00 00 00 00 00 01` |
| 21-24 | Executed Shares | 4 | uint32 | Shares executed | `00 00 01 2C` (300) |
| 25-28 | Match Number | 4 | uint32 | Unique match ID | `00 00 00 64` (100) |

**Example Message: Execute 300 shares of Order #1**
```
00 1F 45 00 01 00 00 00 00 00 00 00 04 00 00 00
00 00 00 00 01 00 00 01 2C 00 00 00 64
```

---

## Message Type X: Order Cancel

**Total Length:** 23 bytes

| Offset | Field | Bytes | Type | Description | Example |
|--------|-------|-------|------|-------------|---------|
| 0-1 | Message Length | 2 | uint16 | Always 0x0017 (23) | `00 17` |
| 2 | Message Type | 1 | char | Always 'X' (0x58) | `58` |
| 3-4 | Stock Locate | 2 | uint16 | Symbol identifier | `00 01` |
| 5-6 | Tracking Number | 2 | uint16 | Internal tracking | `00 00` |
| 7-12 | Timestamp | 6 | uint48 | Nanoseconds since midnight | `00 00 00 00 00 05` |
| 13-20 | Order Reference | 8 | uint64 | Order ID being canceled | `00 00 00 00 00 00 00 02` |
| 21-24 | Canceled Shares | 4 | uint32 | Shares to cancel | `00 00 00 C8` (200) |

**Example Message: Cancel 200 shares from Order #2**
```
00 17 58 00 01 00 00 00 00 00 00 00 05 00 00 00
00 00 00 00 02 00 00 00 C8
```

---

## Message Type D: Order Delete

**Total Length:** 19 bytes

| Offset | Field | Bytes | Type | Description | Example |
|--------|-------|-------|------|-------------|---------|
| 0-1 | Message Length | 2 | uint16 | Always 0x0013 (19) | `00 13` |
| 2 | Message Type | 1 | char | Always 'D' (0x44) | `44` |
| 3-4 | Stock Locate | 2 | uint16 | Symbol identifier | `00 01` |
| 5-6 | Tracking Number | 2 | uint16 | Internal tracking | `00 00` |
| 7-12 | Timestamp | 6 | uint48 | Nanoseconds since midnight | `00 00 00 00 00 06` |
| 13-20 | Order Reference | 8 | uint64 | Order ID being deleted | `00 00 00 00 00 00 00 03` |

**Example Message: Delete Order #3**
```
00 13 44 00 01 00 00 00 00 00 00 00 06 00 00 00
00 00 00 00 03
```

---

## Message Type F: Add Order (With MPID)

**Total Length:** 40 bytes

Same as Type A, but with additional 4-byte MPID field at the end.

| Offset | Field | Bytes | Type | Description |
|--------|-------|-------|------|-------------|
| 0-35 | ... | 35 | ... | Same as Type A |
| 36-39 | MPID | 4 | char[4] | Market Participant ID |

*Not included in initial ROM for simplicity*

---

## Price Encoding

ITCH uses fixed-point price representation:
- **Storage:** 32-bit unsigned integer
- **Formula:** Actual Price = Stored Value ÷ 10,000
- **Example:**
  - `0x000F4240` = 1,000,000 → $100.00
  - `0x000F4274` = 1,000,500 → $100.05
  - `0x000F4178` = 999,800 → $99.98

**Converting to/from dollars:**
```verilog
// To ITCH format:
itch_price = dollar_price * 10000;

// From ITCH format:
dollar_price = itch_price / 10000;
```

---

## Stock Symbol Encoding

Symbols are 8-byte ASCII strings, right-padded with spaces (0x20):

| Symbol | Bytes (Hex) | Bytes (ASCII) |
|--------|-------------|---------------|
| AAPL | `41 41 50 4C 20 20 20 20` | "AAPL    " |
| MSFT | `4D 53 46 54 20 20 20 20` | "MSFT    " |
| TSLA | `54 53 4C 41 20 20 20 20` | "TSLA    " |

---

## Byte Order (Endianness)

All multi-byte fields use **big-endian** (network byte order):
- Most significant byte first
- Example: `0x03E8` (1000 decimal) → `03 E8` in memory

---

## Common Values in Our ROM

| Field | Value | Hex Representation |
|-------|-------|--------------------|
| Order ID 1 | 1 | `00 00 00 00 00 00 00 01` |
| Order ID 2 | 2 | `00 00 00 00 00 00 00 02` |
| Order ID 3 | 3 | `00 00 00 00 00 00 00 03` |
| Shares: 500 | 500 | `00 00 01 F4` |
| Shares: 1000 | 1000 | `00 00 03 E8` |
| Shares: 2000 | 2000 | `00 00 07 D0` |
| Price: $99.98 | 999,800 | `00 0F 41 78` |
| Price: $100.00 | 1,000,000 | `00 0F 42 40` |
| Price: $100.05 | 1,000,500 | `00 0F 42 74` |

---

## Parser Implementation Notes

When building the ITCH parser, you'll need to:

1. **Read length field first** (bytes 0-1) to know message size
2. **Read message type** (byte 2) to determine how to parse payload
3. **Extract fields based on type:**
   - Type A: Extract all order details (ID, price, shares, side)
   - Type E: Extract order ID + executed shares
   - Type X: Extract order ID + canceled shares
   - Type D: Extract order ID only
4. **Handle big-endian byte order** when assembling multi-byte fields
5. **Validate message type** - ignore unknown types

---

## Full Official Specification

For complete ITCH 5.0 specification (including all 20+ message types):
- **Official Spec:** https://www.nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/NQTVITCHspecification.pdf

This project implements the 5 most common message types (A, E, X, D, F) which cover >90% of market activity.
