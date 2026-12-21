# S8 v0.1 execution and scheduling

This contract applies to both processors on [MB-1](MB-1.md). Run the [reference controller](../prototypes/cartridge-traces/Scheduler.swift) and [checks](../prototypes/cartridge-traces/ScheduleChecks.swift) with `sh prototypes/cartridge-traces/run.sh` from the repository root.

## Time and ordering

A single owner serializes all events and whole instruction attempts. Use monotonic elapsed nanoseconds. Split elapsed time at each input or control event. Complete all slots due through the event timestamp, then apply events at that timestamp in recorded order. A press at an exact slot boundary therefore affects the next slot. A manual step observes preceding events at the same timestamp. Rendering only observes completed state.

Use a 64-bit integer accumulator. For playback ½×, 1× and 2× use speed numerators 1, 2 and 4 respectively. For each active interval compute

```text
credit = phase + elapsedNanoseconds * instructionsPerVirtualSecond * speedNumerator
slots  = credit / 2_000_000_000   (integer division)
phase  = credit % 2_000_000_000
```

Start with phase zero. The first attempt occurs after one full period. Carry fractional credit across updates, speed changes and pause. Limit each scheduler invocation to 64 ms of elapsed input. At 2× and 2,000 instructions/s this bounds work to 256 attempts. Retain the remaining duration ahead of subsequent events. Yield between batches in an interactive host. Never drop active elapsed time or replay paused time. Offline tests may drain all batches synchronously.

Immediately before fetch, latch the physical K8 lines. Each attempted instruction costs one slot, including HALT, invalid fetch and all other instruction faults. Count attempts separately from successful execution. Stop the batch at a terminal state. Discard unused automatic credit on a terminal instruction. External hardware events cost zero slots. No guest timer or interrupt runs independently.

## State transitions

Pause and speed belong to the playground and survive power changes. Machine states are Off, Running, Halted and Faulted.

| Event | Result |
| --- | --- |
| Power on from Off | Validate the current build. Failure stays Off. Success starts fresh at 8000 with zero attempts and phase. Repeated power-on while powered does nothing. |
| Pause or resume | Toggle automatic scheduling only. Resume cannot clear a stop. |
| Step | Only paused Running accepts a step. Attempt exactly one instruction and remain paused. Preserve fractional automatic credit. |
| HALT | Enter Halted at the HALT address. No further slots. |
| Instruction fault | Enter Faulted at the original PC. Retain registers, flags and available memory. Report reason, PC, available instruction bytes and offending operand or address where applicable. |
| Power off | Discard runtime state, including phase, faults and input latch. Retain hardware, cartridge and physical button state. |
| Restart | Power off, then validate the current build again. A disconnected required device prevents startup. |
| Remove installed RAM while powered | Immediately enter Faulted with RamRemoved, including while paused. No extra attempt. Hide removed bytes and retain surviving addresses without compaction. Power off before installing RAM. Rebuild the map only at the next successful boot. |
| Disconnect or reconnect D64 | Hide or reveal the current framebuffer without affecting scheduling, including during pause. |
| Other powered edits | Reject component and cartridge changes. Explain that power-off is required. |

## Prototype clock choice

The prototype uses C1 at 500, C2 at 1,000 and C4 at 2,000 instructions per virtual second. Start on C2 at 1×. Retain C1 for slower observation and C4 for the responsiveness comparison. The following values measure virtual delay from a held Up press to the first changed framebuffer byte. The S8 probe uses M4K in A, samples K8, writes the sample to D64, copies 30 RAM bytes to D64, saves the sample and jumps back. Each loop costs 64 instructions. Each of the 64 slot boundaries was tested as a press time with equal weight.

| Clock | Instructions per virtual second | Poll interval | Minimum | Mean | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| C1 | 500 | 128 ms | 4 ms | 67 ms | 130 ms |
| C2 | 1,000 | 64 ms | 2 ms | 33.5 ms | 65 ms |
| C4 | 2,000 | 32 ms | 1 ms | 16.75 ms | 32.5 ms |

C2 gives a 1 ms slot and room to demonstrate a twofold change in either direction. A tap shorter than a polling interval can be missed. These values exclude host input and screen presentation. The loop is a synthetic workload. For Orbit, replay the same timestamped press and release sequence from fresh boots at C2 and C4, with all other hardware and speed fixed. Compare attempts, first steering write and first visible movement over equal virtual durations before locking rates.

## Validation boundaries

Both CPUs passed replay across three clocks and three speeds with different batch sizes, including fractional event times. Tests cover paused input, manual steps, changing speed, halted and faulted stops, removal of either RAM slot running and paused, last-module loss, power-cycle recovery, hidden writes and display reconnection. The fixture models clock replacement and RAM installation as blocked edits. Full port validation, UI diagnostics and presentation timing remain integration work.
