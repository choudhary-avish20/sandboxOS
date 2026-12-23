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

The [v0.1 specification](docs/v0.1.md) is frozen. Standalone Swift probes verify the twelve instructions, memory map, scheduling and playground format. The native macOS app currently exposes the K8 controller bits. SandboxCore now loads cartridges, validates the connected hardware, resets the machine and enforces memory permissions. Both processors execute all 12 opcodes headlessly. The [execution controller](Sources/SandboxCore/Execution.swift) supports single steps and bounded instruction traces. Guest programs can read K8 at `0x4200` and draw into the 64 × 64 display. The [D64 snapshot](Sources/SandboxCore/D64Frame.swift) exposes packed bytes and individual pixels for the upcoming native renderer.

## Run locally

Open [SandboxOS.xcodeproj](SandboxOS.xcodeproj) in Xcode, select the SandboxOS scheme and My Mac, then press Command-R. Toggle Select and Up together to see 0x81. The app targets macOS 14 or later and links the local SandboxCore library.

The project is included in the repository. If you change [project.yml](project.yml), regenerate it with `xcodegen generate`. See the [verification commands](docs/v0.1.md#reproduce-the-baseline) to run the standalone checks.

## Layout

- [App](App) contains the native SwiftUI entry point.
- [Sources/SandboxCore](Sources/SandboxCore) contains the UI-independent machine model.
- [Tests/SandboxCoreTests](Tests/SandboxCoreTests) verifies the core library.
- [prototypes](prototypes) keeps standalone experiments separate from the library.
- [docs](docs) contains worked examples of machine behavior.
