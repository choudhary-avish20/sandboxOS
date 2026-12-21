# Orbit input polling

Read K8 at `4200` once per poll. Keep the sample in R0 while testing each direction. A release between instructions should affect the next poll only.

## Why add a bit test?

With the eight [prototype instructions](../prototypes/s8-v0.1/ARCHITECTURE.md), LOAD followed by JZ distinguishes idle from any press. Select alone (80) would steer Up. Subtracting 01 and checking equality misses Up + Select (81), destroys the sample and traps on S8-T for idle input (00).

**TESTI r, mask** (v0.1 bytes `22 r mask`) sets Z when `(Rr & mask) == 0`. Keep C, all registers and memory unchanged. Advance PC by three. Validate r as 00–03. The unsigned bitwise AND cannot overflow on either CPU. Unlike a destructive AND, this lets four tests share one sample without copying it. JZ already skips the action when a button is absent.

## Up probe

Hexadecimal addresses and bytes. R1 reports a request to move up. This probe halts for inspection before movement or drawing.

| PC | Bytes | Instruction | Purpose |
| --- | --- | --- | --- |
| 8000 | 11 00 00 42 | LOAD R0, [4200] | Snapshot K8 |
| 8004 | 22 00 01 | TESTI R0, 01 | Isolate Up |
| 8007 | 31 10 80 | JZ 8010 | Skip if clear |
| 800A | 10 01 01 | LDI R1, 01 | Request Up |
| 800D | 30 13 80 | JMP 8013 | Finish |
| 8010 | 10 01 00 | LDI R1, 00 | No request |
| 8013 | FF | HALT | Inspect R0 and R1 |

| Input | R0 | Z after LOAD | Z after TESTI | PC after JZ | R1 at HALT |
| --- | --- | --- | --- | --- | --- |
| Idle | 00 | 1 | 1 | 8010 | 00 |
| Up | 01 | 0 | 0 | 800A | 01 |
| Select | 80 | 0 | 1 | 8010 | 00 |
| Up + Select | 81 | 0 | 0 | 800A | 01 |
| Up + Right | 09 | 0 | 0 | 800A | 01 |

For all four directions repeat TESTI and JZ with masks 01, 02, 04 and 08 on the same R0. With 09 the Z sequence is 0, 1, 1, 0. Both Up and Right are available. The [steering tests](Cartridge-traces.md#freeze-validation) cover opposing directions and screen boundaries.

The [mask test](../Tests/SandboxCoreTests/OrbitInputTests.swift) checks this rule for all 256 samples and four directions. The PC trace is hand-calculated. The experimental harness executes TESTI with a fixed K8 sample. Live input remains future work.
