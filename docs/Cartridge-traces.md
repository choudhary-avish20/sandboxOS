# Cartridge traces and S8 instruction review

Run `sh prototypes/cartridge-traces/run.sh` from the repository root. The [probes](../prototypes/cartridge-traces/Probes.swift) reuse the original CPU. Garden runs directly on it. Painter adds a small experimental decoder for the four additional operations and separate display storage. All addresses and byte values below are hexadecimal.

## Pixel Painter

The test drawing has a one-byte header and two packed 512-byte frames. Frame 1 occupies 0001–0200 and frame 2 occupies 0201–0400. This fixture exposes a real capacity boundary. It does not prescribe a file format.

Draw at (55,63), then (56,63). These are adjacent pixels in different bytes. R1 indexes the second half of frame 2 at 0301 and the second half of the display at 4100. R2 holds the pixel mask. R0 holds the drawing byte. Seed 03FF with 80 to check that drawing preserves a previous mark.

| PC | Effect on both processors |
| --- | --- |
| 8000, 8003 | Load R1=FE and R2=01. |
| 8006, 800B | Read 0301 + FE = 03FF. OR turns 80 into 81. |
| 800E, 8013 | Write 81 to 03FF, then 41FE. |
| 8018, 801B | Increment R1 to FF and load R2=80. |
| 801E | Read 0301 + FF = 0400. The addition carries into the high address byte. |
| 8023, 8026, 802B | If the read succeeded, combine 00 with 80, then write 80 to 0400 and 41FF. |
| 8030 | Halt. |

With **1 KiB**, DataAccess stops at 801E with R0–R3 = 81 FF 80 00 and ZC=00. The previous stroke survives. 41FF stays zero because the RAM read failed before any display update. With **4 KiB**, both writes complete and the CPU halts. The display always has its own 512 bytes.

Absolute addresses can encode this fixed example by duplicating code. Indexed access lets a moving cursor reuse the same instructions across 256 byte positions. Two base addresses cover a full display. OR is safe for repeated drawing because setting a lit bit again leaves it lit.

## Overflow Garden

The counter starts at FE with increment 01. The program publishes each successful growth value at RAM 0000. STORE preserves Z, so JZ can detect wrap after the write. This tests the growth loop only.

| PC | S8 | S8-T |
| --- | --- | --- |
| 8000, 8003 | R0=FE, R1=01 | Same |
| 8006 | FF, ZC=00 | Same |
| 8009, 800D, 8010 | Store FF, skip the zero branch, jump to 8006 | Same |
| 8006 | FF + 01 gives 00, ZC=11, PC=8009 | Arithmetic fault at 8006, R0=FF, R1=01, ZC=00, RAM[0000]=FF |
| 8009, 800D, 8013 | Store 00, branch to HALT, retain ZC=11 | No further execution |

Identical bytes demonstrate both outcomes. No additional arithmetic or branch instruction is needed.

## Frozen v0.1 additions to the eight baseline instructions

| Encoding | Operation | Effect | Z | C |
| --- | --- | --- | --- | --- |
| 13 d i lo hi | LOADX | Rd ← memory[base + Ri] | result is zero | preserve |
| 14 s i lo hi | STOREX | memory[base + Ri] ← Rs | preserve | preserve |
| 22 r mask | TESTI | [Orbit](Orbit-input.md) tests Rr AND mask without writing Rr | masked value is zero | preserve |
| 23 d s | OR | Rd ← Rd OR Rs | result is zero | preserve |

Here i identifies an index register, not an immediate. Read original register values before writing. Form the little-endian base plus the unsigned index in a wider integer. Reject sums above FFFF as DataAccess before narrowing. Apply ordinary LOAD/STORE permissions and fault preservation. Neither processor should treat address carry as an arithmetic trap.

## Freeze validation

On 21 December 2026 the [guest programs and fault vectors](../prototypes/cartridge-traces/Validation.swift) passed on both models in the experimental harness. The [instruction table](../prototypes/s8-v0.1/ARCHITECTURE.md#s8-v01-instruction-set) defines the 12 frozen operations. The production engine remains to be built.

- **Steering.** Each CPU ran 64 positions × 256 K8 samples × two axes. Opposites cancel in this test. At zero, TESTI prevents subtraction. At 63, incrementing produces 64 safely. Testing bit 6 detects this and SUB restores 63. This assumes a valid starting coordinate.
- **Drawing.** All 4,096 positions matched the expected pixel. LOADX reads ROM tables for row offsets, byte columns and masks (192 bytes total). TESTI on y bit 5 selects the display half. At x=63, moving from y=31 to 32 changes the address from 40FF to 4107. Recomputing the index avoids incrementing FF. Shifts can be deferred.
- **Erasing.** OR the one-bit mask into the byte, then subtract the mask. The bit is guaranteed set, so no borrow occurs. All 256 initial bytes × eight masks passed per CPU.
- **Faults and flags.** Fourteen malformed or forbidden accesses per CPU preserved state. Additional vectors cover aliased operands, carry preservation, jumping into an operand, reading FFFF and fetching after PC rolls over to 0000.

These tests establish sufficiency for the traced routines. The ROM cost and clock response still need measurement in complete cartridges.
