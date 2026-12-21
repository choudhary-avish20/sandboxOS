# SandboxOS

SandboxOS is a native, offline macOS workbench for building a fictional 8-bit computer and exploring how hardware changes the way software runs.

## The vision

Start with a wired computer or build one from parts. Connect memory, a clock, a display and a controller to the motherboard. Insert a cartridge, power on and inspect the machine as it runs. Pause and step through instructions to follow a button press from the input register to a pixel on the screen.

Each cartridge gives you a reason to change one part and run the same program again.

| Cartridge | Experiment |
| --- | --- |
| Orbit | Pilot a spacecraft, swap the clock and compare steering response. |
| Pixel Painter | Expand RAM and see how much drawing data fits. |
| Overflow Garden | Swap processors and watch the same arithmetic wrap or stop on overflow. |

## Current progress

The [Swift CPU prototype](prototypes/s8-v0.1/S8.swift) executes eight instructions. Its checks cover calculations, branching, reset, arithmetic on both processors, memory boundaries and invalid instructions. The [architecture draft](prototypes/s8-v0.1/ARCHITECTURE.md) describes the proposed full machine.

The Swift package starts with the K8 controller's button layout. The [Orbit input trace](docs/Orbit-input.md) explores how to detect simultaneous presses. The next milestone is a running input-to-display loop. The macOS interface and playable cartridges are still ahead.

## Run locally

With Swift 6 installed, run these commands from the repository root.

```sh
swift test
swift prototypes/s8-v0.1/S8.swift
```

The first command tests the core library. The second prints each instruction's address, register values, flags and memory writes before reporting the prototype checks.

## Layout

- [Sources/SandboxCore](Sources/SandboxCore) contains the UI-independent machine model.
- [Tests/SandboxCoreTests](Tests/SandboxCoreTests) verifies the core library.
- [prototypes](prototypes) keeps standalone experiments separate from the library.
- [docs](docs) contains worked examples of machine behavior.
