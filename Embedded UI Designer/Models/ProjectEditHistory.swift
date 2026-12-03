import Foundation

struct ProjectEditHistory {
    struct Snapshot {
        var project: DesignProject
        let screenID: UUID?
        let widgetID: UUID?
    }

    struct TextField: Equatable {
        let screenID: UUID?
        let widgetID: UUID
        let property: Property
    }

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var lastTextEdit: (field: TextField, time: ContinuousClock.Instant)?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    mutating func record(_ snapshot: Snapshot, textField: TextField?) {
        let now = ContinuousClock.now
        let continuesTyping = lastTextEdit.map {
            $0.field == textField && $0.time.duration(to: now) < .seconds(1)
        } ?? false

        if !continuesTyping {
            undoStack.append(snapshot)

            if undoStack.count > 100 {
                undoStack.removeFirst()
            }
        }

        redoStack.removeAll()
        lastTextEdit = textField.map { ($0, now) }
    }

    mutating func endTextEdit() {
        lastTextEdit = nil
    }

    mutating func undo(from current: Snapshot) -> Snapshot? {
        guard let previous = undoStack.popLast() else {
            return nil
        }

        redoStack.append(current)
        endTextEdit()

        return previous
    }

    mutating func redo(from current: Snapshot) -> Snapshot? {
        guard let next = redoStack.popLast() else {
            return nil
        }

        undoStack.append(current)
        endTextEdit()

        return next
    }
}
