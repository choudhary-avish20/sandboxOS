# Cartridge authoring decision

Use an internal **typed Swift encoding helper with symbolic labels** for the three bundled S8 cartridges. Keep the runtime loader independent of the helper. Keep the handwritten CPU vectors as independent checks of emitted bytes.

## Why this fits

Orbit branches around steering actions. Overflow Garden has a forward exit and a backward loop. Pixel Painter indexes ROM lookup tables. In the [current traces](../prototypes/cartridge-traces/Validation.swift), inserting an instruction can move both jump destinations and table addresses. A helper that only appends bytes leaves that bookkeeping to the author.

Swift already supplies typed operands, constants, loops for generating tables and source diagnostics. Label resolution addresses the main remaining problem. A textual assembler would also need a grammar, tokenization and source diagnostics. Revisit that cost if external authors need to write standalone assembly files or an editor becomes part of the product.

## Phase 2 contract

- Define four register cases, UInt8 immediates and UInt16 literal addresses. Support the [12 operations](../prototypes/s8-v0.1/ARCHITECTURE.md#s8-v01-instruction-set), named labels and literal data blocks. Use address labels for branch targets and ROM data references, including indexed bases.
- Start at 8000. Emit bytes in source order with no implicit padding. Record label offsets and two-byte reference locations. Resolve references after layout using little-endian absolute addresses. Use wide offsets until size and address checks pass.
- Reject duplicate or unresolved labels, references outside emitted bytes, empty output and images over 32,768 bytes. Report the symbol and emission offset on failure. Never emit partial output.
- Produce deterministic raw bytes for CR1. Keep metadata and an optional address listing outside the image. Bundle generated images and keep their Swift sources and regeneration instructions together. Documents refer to stable cartridge IDs.
- Check forward and backward branches, ROM tables, exact-fit and oversized images, failure cases and byte-for-byte reproduction of the existing probes before replacing any hand-encoded program.

## Golden example

The [Garden probe](../prototypes/cartridge-traces/Probes.swift) gives a concrete acceptance test. The [Swift helper](../Sources/SandboxCore/CartridgeEncoder.swift) produces the reference bytes below.

```swift
var rom = CartridgeEncoder()
rom.ldi(.r0, 0xFE)
rom.ldi(.r1, 1)
try rom.label("grow")
rom.add(.r0, .r1)
rom.store(.r0, .literal(0x0000))
rom.jz(.label("done"))
rom.jmp(.label("grow"))
try rom.label("done")
rom.halt()
let bytes = try rom.image()
```

The 20-byte output must resolve grow to 8006 and done to 8013.

```text
10 00 FE  10 01 01  20 00 01  12 00 00 00  31 13 80  30 06 80  FF
```
