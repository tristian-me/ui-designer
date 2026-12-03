import CoreGraphics

struct CanvasGuide {
    let start: CGPoint
    let end: CGPoint
}

struct CanvasOptions {
    static let gridSpacing = 8

    var showsGrid = false
    var locksToGrid = false
    var snapsAlignment = false
    var showsAlignmentGuides = true

    func position(for widget: Widget, movedBy translation: CGSize, scale: CGFloat,
                  siblings: [Widget], parentSize: CGSize, parentOrigin: CGPoint = .zero, canvasSize: CGSize? = nil) -> CGPoint {
        let proposed = CGPoint(x: CGFloat(widget.x) + translation.width / scale,
                               y: CGFloat(widget.y) + translation.height / scale)
        let peers = snapsAlignment ? siblings.filter { $0.id != widget.id && !$0.hidden } : []
        let centerX = canvasSize.map { $0.width / 2 - parentOrigin.x - CGFloat(widget.width) / 2 }
        let centerY = canvasSize.map { $0.height / 2 - parentOrigin.y - CGFloat(widget.height) / 2 }
        let tolerance = min(6 / scale, 12)
        let horizontal = peers.flatMap { anchors(origin: CGFloat($0.x), length: CGFloat($0.width)) }
        let vertical = peers.flatMap { anchors(origin: CGFloat($0.y), length: CGFloat($0.height)) }

        return CGPoint(
            x: snapped(proposed.x, length: CGFloat(widget.width), targets: horizontal + anchors(origin: 0, length: parentSize.width),
                       center: centerX, tolerance: tolerance),
            y: snapped(proposed.y, length: CGFloat(widget.height), targets: vertical + anchors(origin: 0, length: parentSize.height),
                       center: centerY, tolerance: tolerance)
        )
    }

    func guides(for widget: Widget, at position: CGPoint, siblings: [Widget],
                parentOrigin: CGPoint, canvasSize: CGSize) -> [CanvasGuide] {
        let moving = CGRect(x: parentOrigin.x + position.x, y: parentOrigin.y + position.y,
                            width: CGFloat(widget.width), height: CGFloat(widget.height))
        let canvasCenter = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let movingX = anchors(origin: moving.minX, length: moving.width)
        let movingY = anchors(origin: moving.minY, length: moving.height)
        var guides: [CanvasGuide] = []

        for peer in siblings where peer.id != widget.id && !peer.hidden {
            let frame = CGRect(x: parentOrigin.x + CGFloat(peer.x), y: parentOrigin.y + CGFloat(peer.y),
                               width: CGFloat(peer.width), height: CGFloat(peer.height))
            let peerX = anchors(origin: frame.minX, length: frame.width)
            let peerY = anchors(origin: frame.minY, length: frame.height)

            for x in movingX where peerX.contains(x) {
                guides.append(CanvasGuide(start: CGPoint(x: x, y: min(moving.minY, frame.minY)),
                                          end: CGPoint(x: x, y: max(moving.maxY, frame.maxY))))
            }

            for y in movingY where peerY.contains(y) {
                guides.append(CanvasGuide(start: CGPoint(x: min(moving.minX, frame.minX), y: y),
                                          end: CGPoint(x: max(moving.maxX, frame.maxX), y: y)))
            }
        }

        if moving.midX == canvasCenter.x {
            guides.append(CanvasGuide(start: CGPoint(x: canvasCenter.x, y: 0),
                                      end: CGPoint(x: canvasCenter.x, y: canvasSize.height)))
        }

        if moving.midY == canvasCenter.y {
            guides.append(CanvasGuide(start: CGPoint(x: 0, y: canvasCenter.y),
                                      end: CGPoint(x: canvasSize.width, y: canvasCenter.y)))
        }

        return guides
    }

    private func anchors(origin: CGFloat, length: CGFloat) -> [CGFloat] {
        [origin, origin + length / 2, origin + length]
    }

    private func snapped(_ proposed: CGFloat, length: CGFloat, targets: [CGFloat], center: CGFloat?, tolerance: CGFloat) -> CGFloat {
        let step = CGFloat(locksToGrid ? Self.gridSpacing : 1)
        let allowed: ClosedRange<CGFloat> = -4096...4096
        let offsets = anchors(origin: 0, length: length)
        let candidates: [CGFloat]
        let fallback = min(max((proposed / step).rounded() * step, allowed.lowerBound), allowed.upperBound)
        var closest = fallback
        var distance = CGFloat.infinity

        guard snapsAlignment else {
            return fallback
        }

        candidates = [center].compactMap { $0 } + targets.flatMap { target in offsets.map { target - $0 } }

        for candidate in candidates {
            let difference = abs(candidate - proposed)

            if allowed.contains(candidate), candidate.truncatingRemainder(dividingBy: step) == 0,
               difference <= tolerance, difference < distance {
                closest = candidate
                distance = difference
            }
        }

        return closest
    }
}
