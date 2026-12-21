# Playground document v1

A playground saves the construction and the view. Open always creates a powered-off machine with empty history. The file can describe an empty canvas, an incomplete build or a ready computer. Power-on applies the separate [MB-1 startup checks](MB-1.md).

## File contract

Use one UTF-8 JSON file with extension `.sandboxos`. See the [starter document](../prototypes/playground/starter.sandboxos). The smallest useful example is an empty playground.

```json
{
  "formatVersion": 1,
  "build": {"parts": [], "connections": {}},
  "viewport": {"centerX": 0, "centerY": 0, "zoom": 1}
}
```

All fields shown above are required. Each part has a unique, nonempty string `id`, a case-sensitive `model` and finite numeric `x` and `y` coordinates at its center. Allocate a fresh ID on placement. Preserve it through movement, undo, redo and reopening. Parts appear back to front in array order. Use world points with positive x right and positive y down. The viewport center is a world point. Zoom is a finite positive scale, with 1 meaning one screen point per world point. Pan equals a change of center.

Only CR1 can carry a `cartridge` field. Omitted or null means empty. Otherwise use a bundled ID, `orbit`, `pixel-painter` or `overflow-garden`. The cartridge stays with its reader even when disconnected. Store neither ROM bytes nor a filesystem path.

At most one MB-1 is allowed. Each connection maps a port on that implicit board to one part ID. Omit unused ports. Without a board the map must be empty. Each part may appear as a target only once. Cable paths are derived from positions. Moving a component preserves its connections.

| Port key | Accepted models |
| --- | --- |
| `cpu` | S8, S8-T |
| `ramA`, `ramB` | M1K, M4K, M8K |
| `clock` | C1, C2, C4 |
| `video` | D64 |
| `input` | K8 |
| `reader` | CR1 |

Decode into a temporary value. Reject malformed data, unsupported versions, invalid geometry, unknown models or cartridge IDs, duplicate IDs, dangling references and incompatible or reused endpoints. Report the offending field and leave the current document intact. Ignore unrecognized extra fields in v1 and emit only known fields. Save a coherent snapshot with atomic file replacement. A failed save leaves the document dirty.

## Construction and history

| Action | Power off | Powered, including paused, halted or faulted |
| --- | --- | --- |
| Add, move, remove, connect, disconnect or change cartridge | One undoable transaction per completed gesture | Block ordinary edits |
| Unplug RAM | Undoable disconnect | Controller immediately faults. The module remains loose on the canvas. |
| Unplug or reconnect D64 | Undoable cable edit | Controller hides or restores output. Keep the current framebuffer. |
| Undo or redo | Enabled when history exists | Disabled |
| Inspect, pan, zoom or save | Available | Available |

Removing a part removes its incident cables in the same transaction. Removing MB-1 leaves every other part loose. Removing a reader removes its cartridge selection with it. Undo restores the same IDs, ordering, wiring and selection. Group drag previews into one move on release. Canceled, rejected and unchanged edits create no history. A new accepted construction edit clears redo. Pan and zoom persist independently of construction undo.

Power cycling alone preserves in-memory construction history. When the controller accepts a live topology change, update the saved build model and clear both stacks. This prevents an older edit from reversing a live hardware event after shutdown. Rejected actions leave history intact. Reconnecting RAM requires power-off. The [scheduler](Scheduling.md) owns all execution and recovery effects.

Changes to the build or viewport affect save state. Save while running captures current wiring, including live disconnections. Exclude machine power, registers, flags, memory, drawings, latched keys, execution progress, speed, pause, faults, history, selection and guide state. New and Open start with fresh history and require handling unsaved edits before replacing the current document. First launch uses Starter Computer. New offers both Starter Computer and Empty Playground.

## Verification

Run `swift prototypes/playground/Check.swift` from the repository root. The standalone Swift probe checks the JSON model and construction boundaries. Native file dialogs, atomic writes, canvas gestures and controller integration belong to the app implementation.
