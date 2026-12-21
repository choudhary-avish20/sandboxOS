# S8 v0.1 — first functioning machine

**[v0.1 baseline](../../docs/v0.1.md) frozen 21 December 2026.** The instruction rules below define v0.1. The [MB-1 specification](../../docs/MB-1.md) defines memory, device interfaces and startup. The [scheduler contract](../../docs/Scheduling.md) defines timing and control. See [Phase 0 results](DEVLOG.md) for the tested subset.

The [playground format](../../docs/Playground.md) covers saved builds and construction history. The [cartridge encoding decision](../../docs/Cartridge-encoding.md) defines how bundled images will be authored.

## Validated in Phase 0

On 20 December 2026 the [Swift prototype](S8.swift) reproduced the [recorded run](DEVLOG.md#recorded-run) exactly. It used RAM at `0000–00FF`, a separate read-only image at `8000` and no devices or clock. These results informed the frozen rules.

| Evidence | Decision supported by the run |
|---|---|
| Calculation and reset | Keep the eight operations as the starting set. The calculation stored and reloaded 05. Reset cleared RAM and registers, returned to 8000 and reproduced all six steps. |
| Countdown | Advance by instruction length. JZ at 8009 fell through to 800C, then took little-endian target 800F after SUB set Z. JMP returned to 8006. HALT kept PC at 800F. |
| Same arithmetic bytes on both CPUs | Use C for unsigned carry and borrow. FF + 01 produced 00 with ZC=11 and 00 − 01 produced FF with ZC=01 on S8. S8-T stopped at 8006 in both cases with registers, flags and RAM unchanged. |
| RAM boundary | Check all 16 address bits before access. A5 survived a store and reload at 00FF. LOAD from 0100 faulted at 800B with R2 still A5. |

Eight additional checks rejected an unknown opcode, truncation, bad destination, bad source, invalid taken target, ROM write and out-of-range store. An untaken JZ ignored the invalid target and the next fetch faulted beyond the image. Each stop preserved PC, registers, flags and RAM relative to the start of that attempt.

## S8 v0.1 instruction set

S8 and S8-T share four unsigned byte registers R0–R3, a 16-bit byte PC and two bits Z (zero) and C (carry or borrow). Numbers in code and tables are hexadecimal unless marked otherwise. Each space-separated field is one byte. Register fields d and s accept exactly 00–03. Immediate i accepts any byte. Absolute address a = lo + 256 × hi (decimal). No padding or alignment.

| Bytes | Instruction | Effect on success | Z | C |
|---|---|---|---|---|
| 10 d i | LDI | Rd ← i | result = 0 | keep |
| 11 d lo hi | LOAD | Rd ← byte at a | result = 0 | keep |
| 12 s lo hi | STORE | byte at a ← Rs | keep | keep |
| 13 d s lo hi | LOADX | Rd ← byte at a + Rs | result = 0 | keep |
| 14 d s lo hi | STOREX | byte at a + Rs ← Rd | keep | keep |
| 20 d s | ADD | Rd ← low byte of Rd + Rs | result = 0 | sum > FF |
| 21 d s | SUB | Rd ← low byte of Rd − Rs | result = 0 | old Rd < old Rs |
| 22 d i | TESTI | test Rd AND i without writing Rd | masked value = 0 | keep |
| 23 d s | OR | Rd ← Rd OR Rs | result = 0 | keep |
| 30 lo hi | JMP | PC ← a | keep | keep |
| 31 lo hi | JZ | PC ← a if Z = 1 | keep | keep |
| FF | HALT | enter Halted, retain PC | keep | keep |

Instruction length equals the number of byte fields in the first column. All other opcodes are reserved. LOADX and STOREX use an unsigned byte offset from register s. Compute the full sum before applying the same access rules as LOAD and STORE. A sum above FFFF faults DataAccess with the full attempted address, never wraps and never triggers Arithmetic. Address calculation leaves flags alone.

Read both operands before writing, including when d = s. S8 wraps modulo 256. S8-T faults on ADD carry or SUB borrow **before** updating any register or flag. No signed overflow test. SUB can test equality destructively on S8, but Rd < Rs traps on S8-T. No dedicated comparison, shifts, stack or subroutine instructions.

1. Fetch the opcode from loaded ROM or fault Fetch. All unlisted opcodes fault IllegalOpcode. Require the entire known instruction in loaded ROM or fault Truncated. Validate register bytes left to right or fault BadRegister.
2. Check data access permissions or fault DataAccess. For a taken branch only, require a loaded ROM byte at a or fault BadTarget. Any loaded byte can be a target. Decode it on the next step. Check arithmetic as above or fault Arithmetic.
3. Commit once. Except for HALT and taken branches, advance PC by the encoded length, including an untaken JZ. Reduce PC modulo 65536. Falling off the image faults on the **next** fetch, leaving the last instruction committed.

## Motherboard and devices

The [MB-1 v0.1 specification](../../docs/MB-1.md) governs compatible ports, startup, memory ranges, K8 sampling, D64 pixels and powered hardware changes.

### Scheduling and recovery

Follow the [execution contract](../../docs/Scheduling.md) for slot accounting, event ordering, manual steps, hardware events and recovery. Use the [prototype clock rates](../../docs/Scheduling.md#prototype-clock-choice) with C2 as the default until Orbit testing.

## Hand-calculated vectors

These are expected results for v0.1. The [run log](DEVLOG.md) identifies the executed cases. Phase 0 used 00FF/0100 for the RAM boundary instead of 03FF/0400. The MB-1 fixture now executes the input-to-pixel example.

Each row starts independently at 8000, Running, with reset values unless stated. Bytes shown are the entire image unless a suffix is specified. ZC lists Z first. Faults retain the starting PC and state.

| Bytes | Setup | Expected after one attempt |
|---|---|---|
| 10 03 00 | C=1 | R3=00, ZC=11, PC=8003 |
| 20 00 01 | R0=FF, R1=01 | S8 R0=00, ZC=11, PC=8003. S8-T Arithmetic, R0=FF, ZC=00 |
| 21 00 01 | R1=01 | S8 R0=FF, ZC=01, PC=8003. S8-T Arithmetic |
| 21 02 02 | R2=80 | both R2=00, ZC=10, PC=8003 |
| 12 01 FF 03 | 1 KiB, R1=A5 | [03FF]=A5, PC=8004 |
| 11 00 00 04 | 1 KiB | DataAccess at 0400 |
| 12 00 00 80 | any | DataAccess, ROM unchanged |
| 31 00 40 | Z=0 / Z=1 | PC=8003 / BadTarget |
| 30 00 80 | any | PC=8000 |
| 10 04 00 | any | BadRegister |
| 11 00 00 | any | Truncated |
| FE | any | IllegalOpcode |
| FF | any | Halted, PC=8000 |

For the four added operations, start with R0=80, R1=01, ZC=01 and PC=8000. Execute these rows in sequence on either CPU.

| PC | Bytes | Result | ZC | Next PC |
|---|---|---|---|---|
| 8000 | 22 00 01 | TESTI leaves R0=80 | 11 | 8003 |
| 8003 | 23 00 01 | OR sets R0=81 | 01 | 8006 |
| 8006 | 14 00 01 FF 40 | STOREX writes 81 at 4100 | 01 | 800B |
| 800B | 13 01 01 FF 40 | LOADX uses old R1=01, then sets R1=81 | 01 | 8010 |

Run these images from reset on either CPU. Offsets below are absolute PCs.

- **Calculation** — `10 00 02  10 01 03  20 00 01  12 00 00 00  11 02 00 00  FF`. At 8006 add 02 + 03. At 8009 store 05 to 0000. At 800D reload into R2. Halt at 8011 with R0=R2=05 and ZC=00.
- **Loop** — `10 00 02  10 01 01  21 00 01  31 0F 80  30 06 80  FF`. PCs visited are 8000, 8003, 8006, 8009, 800C, 8006, 8009, 800F. SUB yields 01 then 00. ZC changes from 00 to 10 and JZ reaches HALT.
- **Input to pixel** — `11 00 00 42  12 00 00 40  30 00 80`. No buttons writes 00. Hold Select + Up for the next LOAD. STORE writes 81, lighting (0,0) and (7,0). Release and repeat to clear both.

## Input-to-pixel hand trace

From reset, repeat the three instructions above. K8 is sampled before each fetch. Release both buttons immediately after the second LOAD to check that STORE uses R0 even when the live sample changes. All values after each step are shown in hex.

| PC | Operation | K8 sample | Next PC | R0 | ZC | Framebuffer byte 4000 |
|---|---|---|---|---|---|---|
| 8000 | LOAD | 00 | 8004 | 00 | 10 | 00 |
| 8004 | STORE | 00 | 8008 | 00 | 10 | 00 |
| 8008 | JMP | 00 | 8000 | 00 | 10 | 00 |
| 8000 | LOAD | 81 | 8004 | 81 | 00 | 00 |
| 8004 | STORE | 00 | 8008 | 81 | 00 | 81 |
| 8008 | JMP | 00 | 8000 | 81 | 00 | 81 |
| 8000 | LOAD | 00 | 8004 | 00 | 10 | 81 |
| 8004 | STORE | 00 | 8008 | 00 | 10 | 00 |
| 8008 | JMP | 00 | 8000 | 00 | 10 | 00 |

The second STORE lights (0,0) and (7,0). The third STORE clears them. Both CPUs should agree because the loop performs no arithmetic.

See the [ISA validation results](../../docs/Cartridge-traces.md#freeze-validation) for executable boundary cases.
