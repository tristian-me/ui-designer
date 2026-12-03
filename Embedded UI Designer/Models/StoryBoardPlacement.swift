import CoreGraphics
import Foundation

struct StoryBoardPlacement: Codable, Equatable, Identifiable {
    let id: UUID
    var x: Double
    var y: Double

    static let cardSize = CGSize(width: 300, height: 320)
    static let margin: CGFloat = 48
    static let spacing: CGFloat = 110

    var origin: CGPoint { CGPoint(x: x, y: y) }

    static func next(for id: UUID, after placements: [Self]) -> Self {
        let occupied = placements.map { CGRect(origin: $0.origin, size: cardSize) }
        var slot = 0

        while true {
            let x = margin + CGFloat(slot % 4) * (cardSize.width + spacing)
            let y = margin + CGFloat(slot / 4) * (cardSize.height + spacing)
            let candidate = CGRect(origin: CGPoint(x: x, y: y), size: cardSize)

            if !occupied.contains(where: { $0.intersects(candidate.insetBy(dx: -24, dy: -24)) }) {
                return Self(id: id, x: x, y: y)
            }

            slot += 1
        }
    }
}

extension DesignProject {
    mutating func removeStoryBoardPlacement(_ id: UUID) {
        let remaining = (storyBoard ?? []).filter { $0.id != id }
        storyBoard = remaining.isEmpty ? nil : remaining
    }
}
