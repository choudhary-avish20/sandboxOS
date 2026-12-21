# Phase 0 · 20 December 2026

All four prototype cases passed on Apple Swift 6.4.4, arm64 macOS. From this folder run `swift S8.swift`. The [standalone experiment](S8.swift) uses 256 bytes of RAM and a separate read-only image at 8000. Each test supplies a finite list of expected PCs, so a runaway loop fails the check.

## Decisions for Phase 1 review

- Keep the eight [draft opcodes](ARCHITECTURE.md) for CPU experiments. The calculation stored and reloaded 05. Reset cleared registers and RAM and reproduced all six steps exactly.
- Keep little-endian absolute targets and advance by decoded length. JZ fell through to 800C on the first pass and jumped to 800F on the second. HALT retained its own address for inspection.
- Use C for unsigned carry on addition and borrow on subtraction. Compute overflow before committing. The same bytes produced 00 with ZC=11 or FF with ZC=01 on S8. S8-T preserved the input state at 8006 in both cases. SUB is unsafe as a general comparison on S8-T.
- Validate the full address before indexing. Truncating 0100 to a byte would silently alias 0000. The failed LOAD preserved A5 in R2 and left RAM intact.
- Additional checks covered unknown opcode, truncation, invalid destination and source, invalid taken branch, ROM write, out-of-range store and fetch past the image after an untaken branch. The first run exposed an incomplete test expectation for BadTarget. Corrected it to include address 4000 and reran the suite.

These results support the CPU design in the [architecture draft](ARCHITECTURE.md). They leave device layout, cartridge addressing needs and clock rates open. The execution lesson carried over from CHIP-8 is to specify PC changes explicitly and separate device time from instruction count. This experiment has no devices or timing model. No app target was created.

Codex drafted and ran the Swift code and prepared this log using the linked project documents. The trace below is captured stdout. Values are hexadecimal except ZC, which shows the two flag bits after each attempt.

## Recorded run

```text
PC [bytes] -> next PC | R0 R1 R2 R3 | ZC | write | state

1 Calculation (reset replay identical)
8000 [10 00 02] -> 8003 | 02 00 00 00 | 00 | - | running
8003 [10 01 03] -> 8006 | 02 03 00 00 | 00 | - | running
8006 [20 00 01] -> 8009 | 05 03 00 00 | 00 | - | running
8009 [12 00 00 00] -> 800D | 05 03 00 00 | 00 | 0000=05 | running
800D [11 02 00 00] -> 8011 | 05 03 05 00 | 00 | - | running
8011 [FF] -> 8011 | 05 03 05 00 | 00 | - | HALT

2 Countdown
8000 [10 00 02] -> 8003 | 02 00 00 00 | 00 | - | running
8003 [10 01 01] -> 8006 | 02 01 00 00 | 00 | - | running
8006 [21 00 01] -> 8009 | 01 01 00 00 | 00 | - | running
8009 [31 0F 80] -> 800C | 01 01 00 00 | 00 | - | running
800C [30 06 80] -> 8006 | 01 01 00 00 | 00 | - | running
8006 [21 00 01] -> 8009 | 00 01 00 00 | 10 | - | running
8009 [31 0F 80] -> 800F | 00 01 00 00 | 10 | - | running
800F [FF] -> 800F | 00 01 00 00 | 10 | - | HALT

3 Overflow S8
8000 [10 00 FF] -> 8003 | FF 00 00 00 | 00 | - | running
8003 [10 01 01] -> 8006 | FF 01 00 00 | 00 | - | running
8006 [20 00 01] -> 8009 | 00 01 00 00 | 11 | - | running
8009 [FF] -> 8009 | 00 01 00 00 | 11 | - | HALT

3 Overflow S8-T
8000 [10 00 FF] -> 8003 | FF 00 00 00 | 00 | - | running
8003 [10 01 01] -> 8006 | FF 01 00 00 | 00 | - | running
8006 [20 00 01] -> 8006 | FF 01 00 00 | 00 | - | Arithmetic

3 Borrow S8
8000 [10 00 00] -> 8003 | 00 00 00 00 | 10 | - | running
8003 [10 01 01] -> 8006 | 00 01 00 00 | 00 | - | running
8006 [21 00 01] -> 8009 | FF 01 00 00 | 01 | - | running
8009 [FF] -> 8009 | FF 01 00 00 | 01 | - | HALT

3 Borrow S8-T
8000 [10 00 00] -> 8003 | 00 00 00 00 | 10 | - | running
8003 [10 01 01] -> 8006 | 00 01 00 00 | 00 | - | running
8006 [21 00 01] -> 8006 | 00 01 00 00 | 00 | - | Arithmetic

4 RAM boundary
8000 [10 01 A5] -> 8003 | 00 A5 00 00 | 00 | - | running
8003 [12 01 FF 00] -> 8007 | 00 A5 00 00 | 00 | 00FF=A5 | running
8007 [11 02 FF 00] -> 800B | 00 A5 A5 00 | 00 | - | running
800B [11 02 00 01] -> 800B | 00 A5 A5 00 | 00 | - | DataAccess 0100

PASS 4 roadmap cases, reset replay and 8 additional fault checks
```

## 21 December 2026 · Phase 0 complete

The student confirmed completing the independent skills check over the past two days. The recorded run above remains the AI-assisted prototype run. Codex updated the roadmap and drafted the Phase 1 input-to-pixel hand trace. Device behavior has not been tested in Swift.

## 21 December 2026 · Phase 1 complete

Codex consolidated the [v0.1 specification](../../docs/v0.1.md), extended the four new opcode vectors and generated the native SwiftUI target with XcodeGen. Both Swift package tests, the playground checks and both CPU trace suites passed. Xcode 27.3 built the Debug app locally. macOS reported its 608 × 253 window on screen. UI automation timed out, so button behavior was checked at the model level only. Xcode also reported a CoreDevice and simulator version mismatch. Native macOS execution succeeded.
