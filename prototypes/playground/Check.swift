import Foundation

// Standalone format probe. Run from the repository root.
struct Part: Codable, Equatable {
    let id: String
    let model: String
    var x, y: Double
    var cartridge: String?
}

struct Build: Codable, Equatable {
    var parts: [Part] = []
    var connections: [String: String] = [:]
    static let ports = [
        "cpu": ["S8","S8-T"], "ramA": ["M1K","M4K","M8K"],
        "ramB": ["M1K","M4K","M8K"], "clock": ["C1","C2","C4"],
        "video": ["D64"], "input": ["K8"], "reader": ["CR1"]
    ]

    var valid: Bool {
        var models: [String:String] = [:]
        for part in parts {
            guard !part.id.isEmpty, models[part.id] == nil, part.x.isFinite, part.y.isFinite,
                  part.model == "MB-1" || Self.ports.values.contains(where: { $0.contains(part.model) })
            else { return false }
            if let title = part.cartridge {
                guard part.model == "CR1", ["orbit","pixel-painter","overflow-garden"].contains(title)
                else { return false }
            }
            models[part.id] = part.model
        }
        let boards = models.values.filter { $0 == "MB-1" }.count
        guard boards <= 1, boards == 1 || connections.isEmpty,
              Set(connections.values).count == connections.count else { return false }
        return connections.allSatisfy { port, id in
            Self.ports[port]?.contains(models[id] ?? "") == true
        }
    }

    mutating func remove(_ id: String) {
        if parts.contains(where: { $0.id == id && $0.model == "MB-1" }) {
            connections.removeAll()
        }
        parts.removeAll { $0.id == id }
        connections = connections.filter { $0.value != id }
    }
}

struct Viewport: Codable, Equatable {
    var centerX = 0.0, centerY = 0.0, zoom = 1.0
}

struct Playground: Codable, Equatable {
    var formatVersion = 1
    var build = Build()
    var viewport = Viewport()

    static func open(_ data: Data) throws -> Self {
        let doc = try JSONDecoder().decode(Self.self, from: data)
        let v = doc.viewport
        guard doc.formatVersion == 1, doc.build.valid, v.centerX.isFinite,
              v.centerY.isFinite, v.zoom.isFinite, v.zoom > 0 else { throw Invalid.document }
        return doc
    }
    enum Invalid: Error { case document }
}

struct Editor {
    var document: Playground
    var powered = false
    var paused = false
    var past: [Build] = []
    var future: [Build] = []

    mutating func edit(_ change: (inout Build) -> Void) {
        guard !powered else { return }
        var next = document.build
        change(&next)
        guard next.valid, next != document.build else { return }
        past.append(document.build)
        document.build = next
        future.removeAll()
    }

    mutating func undo() {
        guard !powered, let prior = past.popLast() else { return }
        future.append(document.build)
        document.build = prior
    }

    mutating func redo() {
        guard !powered, let next = future.popLast() else { return }
        past.append(document.build)
        document.build = next
    }

    // Only invoked after the controller accepts a live disconnection.
    mutating func unplug(_ port: String) {
        guard powered, ["ramA","ramB","video"].contains(port),
              document.build.connections.removeValue(forKey: port) != nil else { return }
        past.removeAll()
        future.removeAll()
    }
}

let encoder = JSONEncoder()
let starter = try Playground.open(Data(contentsOf: URL(fileURLWithPath: "prototypes/playground/starter.sandboxos")))
func roundTrip(_ doc: Playground) throws {
    let reopened = Editor(document: try Playground.open(encoder.encode(doc)))
    precondition(reopened.document == doc && !reopened.powered && reopened.past.isEmpty)
}
try roundTrip(Playground())
try roundTrip(starter)
var editor = Editor(document: starter)
editor.edit { $0.parts[$0.parts.count-1].cartridge = "orbit" }
editor.edit { $0.parts.append(Part(id:"spare",model:"M4K",x:-30,y:150)) }
editor.document.viewport = Viewport(centerX:-0.5,centerY:120,zoom:1.25)
let populated = editor.document
try roundTrip(populated)
editor.edit { $0.remove("board") }
precondition(editor.document.build.connections.isEmpty)
try roundTrip(editor.document)
editor.document.viewport.zoom = 2
editor.undo()
precondition(editor.document.build == populated.build && editor.document.viewport.zoom == 2)
editor.document.viewport = populated.viewport
editor.redo()
editor.undo()
editor.edit { $0.remove("reader") }
precondition(editor.future.isEmpty && editor.document.build.connections["reader"] == nil)
editor.undo()
precondition(editor.document == populated)
editor.powered = true
editor.paused = true
editor.undo()
editor.redo()
editor.edit { $0.remove("cpu") }
editor.unplug("clock")
precondition(editor.document == populated)
editor.unplug("video")
precondition(editor.past.isEmpty && editor.future.isEmpty && editor.document.build.connections["video"] == nil)
try roundTrip(editor.document)

func reject(_ change: (inout Playground) -> Void) throws {
    var doc = starter
    change(&doc)
    let data = try encoder.encode(doc)
    precondition((try? Playground.open(data)) == nil)
}
try reject { $0.formatVersion = 2 }
try reject { $0.viewport.zoom = 0 }
try reject { $0.build.parts.append(Part(id:"other",model:"MB-1",x:1,y:2)) }
try reject { $0.build.parts.append($0.build.parts[0]) }
try reject { $0.build.connections["ramB"] = "ram" }
try reject { $0.build.connections["input"] = "missing" }
try reject {
    $0.build.connections["video"] = "spare"
    $0.build.parts.append(Part(id:"spare",model:"C1",x:1,y:2))
}
try reject { $0.build.parts[0].cartridge = "orbit" }
try reject { $0.build.parts[6].cartridge = "unknown" }
print("PASS playground round trips, history, powered edit boundaries and 9 invalid documents")
