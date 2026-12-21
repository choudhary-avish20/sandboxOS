# MB-1 motherboard and devices · v0.1

This specification defines the physical connections and the byte interface shared by S8 and S8-T. The [ISA](../prototypes/s8-v0.1/ARCHITECTURE.md#s8-v01-instruction-set) defines instruction execution. Addresses are hexadecimal and inclusive. Capacities use 1 KiB = 1024 bytes.

## Connections and startup

One MB-1 provides the power control and seven cable ports. Each port accepts at most one compatible component. A component can occupy only one port. Reject mismatched, duplicate or occupied connections without replacing an existing connection. Report the affected port and compatible part. Unwired parts on the canvas have no effect.

| Port | Accepts | Startup requirement | Starter |
| --- | --- | --- | --- |
| CPU | S8 or S8-T | One | S8 |
| RAM A | M1K, M4K or M8K | A or B or both | M4K |
| RAM B | M1K, M4K or M8K | A or B or both | Empty |
| Clock | C1, C2 or C4 | One | C2 |
| Video | D64 | One | D64 |
| Input | K8 | One | K8 |
| Reader | CR1 | One reader holding one cartridge | CR1, empty |

The starter is off. Power-on validates the board, connections and image before allocating a running machine. On failure stay off and list each missing or invalid item with a fix. With the starter, inserting a valid cartridge is sufficient. Recommended RAM is advisory. No configuration changes CPU arithmetic or memory speed.

CR1 accepts a raw S8 image of 1–32,768 bytes, shared by both CPU models. Load byte zero at 8000 without a header, padding, relocation or address wrap. A one-byte image ends at 8000 and a full image ends at FFFF. Metadata stays outside ROM. Decode only on execution. Invalid instructions fault at runtime. Cartridge changes require power-off.

Successful boot sets PC to 8000 and enters Running. Clear R0–R3, Z, C, RAM, framebuffer, K8 latch, fault record and instruction count. The next sample reflects currently held buttons. Power-off discards volatile state and retains the physical build. Restart repeats power-off and checked startup.

## Address decoding

| Range | Data read | Data write | Fetch or taken branch |
| --- | --- | --- | --- |
| 0000–3FFF | Installed RAM only | Installed RAM only | Denied |
| 4000–41FF | MB-1 framebuffer | MB-1 framebuffer | Denied |
| 4200 | K8 sample | Denied | Denied |
| 4201–7FFF | Denied | Denied | Denied |
| 8000–FFFF | Loaded ROM only | Denied | Loaded ROM only |

An absent RAM byte or an address beyond the image is unmapped. Never mirror, zero-fill or truncate an invalid address. Denied data access raises DataAccess, an invalid fetch raises Fetch and an invalid taken branch raises BadTarget. An incomplete instruction within ROM raises Truncated. Preserve the faulting PC, registers, flags and available memory. Indexed address sums above FFFF fault before narrowing.

## RAM placement

Map populated modules once at boot in A then B order, skipping empty slots. A starts at 0000 when present. B starts at the byte count of A, zero if A is empty. Module offset equals address minus module start. The table gives the **last installed address**. All bytes through that address are contiguous.

| A ＼ B | Empty | M1K | M4K | M8K |
| --- | --- | --- | --- | --- |
| Empty | Boot blocked | 03FF | 0FFF | 1FFF |
| M1K | 03FF | 07FF | 13FF | 23FF |
| M4K | 0FFF | 13FF | 1FFF | 2FFF |
| M8K | 1FFF | 23FF | 2FFF | 3FFF |

For M1K + M4K, B spans 0400–13FF. Reversing the modules moves the split to 1000 without changing total capacity. With two M8K modules, 4000 is the first display byte. No configuration borrows display storage for RAM.

## Device contract

**D64.** Display 64 × 64 monochrome pixels at integer scale. The origin is top left, with x increasing right and y down. Each row has eight bytes. For coordinates 0–63 use address `0x4000 + 8*y + floor(x/8)` and mask `0x80 >> (x % 8)`. A set bit lights the pixel. Byte 4000 controls (0,0) through (7,0). Bit 0 of 41FF controls (63,63). The board owns all 512 bytes independently of RAM and display connection.

**K8.** Sample the current active-high button lines immediately before each instruction fetch, including a manual step. Reads of 4200 return that sample. Combine all held buttons by bitwise OR, including opposites. No automatic directional priority, read-to-clear behavior or event queue. The live indicator can show physical changes while paused. The sampled byte changes only on the next attempt or reset.

| Button | Up | Down | Left | Right | A | B | Start | Select |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Mask | 01 | 02 | 04 | 08 | 10 | 20 | 40 | 80 |

**Clock.** Either CPU accepts all three clock models. The clock controls instruction throughput per virtual second. Playground speed scales virtual time separately. No guest timer register or interrupt is exposed in v0.1. Prototype rates are 500 (C1), 1,000 (C2, default) and 2,000 (C4) instructions per virtual second. Revisit them after measuring Orbit. See the [scheduler and measured prototype latencies](Scheduling.md).

## Powered changes

These rules also apply while paused. Disconnecting D64 hides output without clearing pixels or changing execution. Reconnection displays the current frame immediately. Removing installed RAM raises RamRemoved before the next instruction, even if another module remains. Preserve surviving bytes at their original addresses for inspection. Power off before installing RAM or remapping the build. Require power-off for every other connection change and for cartridge insertion or ejection. Explain blocked actions without changing the wiring.

## Verification scope

Run `sh prototypes/cartridge-traces/run.sh` at the repository root. The [board fixture](../prototypes/cartridge-traces/Motherboard.swift) checks both processors, including empty slots, all ordered pairs, ROM limits and the K8-to-D64 loop. On each valid layout it attempts an indexed write and read at every address with full ROM, and checks ROM membership. The sweep uses contiguous simulated RAM. It does not exercise a physical wiring UI, hot removal, scheduler or production boot controller. The [scheduler checks](Scheduling.md) exercise removal and recovery separately in a reference controller. Production integration remains open.
