import SwiftUI

struct AdditionalWidgetArtwork: View {
    let widget: Widget
    let scale: CGFloat
    let fontSize: Int?
    let ink: Color
    let accent: Color

    var body: some View {
        artwork
            .font(.system(size: CGFloat(fontSize ?? 12) * scale))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var artwork: some View {
        switch widget.kind {
        case .arc, .spinner:
            dial
        case .buttonMatrix:
            grid([Array(widget.lines(for: "map").prefix(6))])
        case .calendar:
            calendar
        case .chart:
            chart
        case .dropdown, .roller:
            options
        case .keyboard:
            grid(keyboardRows)
        case .line:
            Path { path in
                path.addLines(widget.linePoints.map { point in
                    CGPoint(x: point.x * scale,
                            y: (widget.property("y_invert") == "true" ? CGFloat(widget.height) - point.y : point.y) * scale)
                })
            }
            .stroke(accent, lineWidth: max(1, scale * 2))
        case .scale:
            ruler
        case .spanGroup:
            Text(verbatim: widget.lines(for: "text").joined())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .spinbox:
            Text(verbatim: String(min(max(widget.value, widget.range.lowerBound), widget.range.upperBound)))
                .monospacedDigit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ink.opacity(0.1))
        case .table:
            grid(widget.tableRows)
        case .tabView:
            VStack(spacing: 0) {
                grid([Array(widget.lines(for: "tabs").prefix(4))]).frame(height: 24 * scale)
                Rectangle().strokeBorder(ink.opacity(0.25), lineWidth: max(1, scale))
            }
        case .tileView:
            if widget.children.isEmpty {
                tileGrid
            } else {
                Rectangle().strokeBorder(ink.opacity(0.25), lineWidth: max(1, scale))
            }
        case .list where !widget.children.isEmpty:
            Rectangle().strokeBorder(ink.opacity(0.25), lineWidth: max(1, scale))
        default:
            placeholder
        }
    }

    private var tileGrid: some View {
        let rows = widget.tileRows
        let columns = widget.tileColumns

        return VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        Rectangle()
                            .fill(ink.opacity(row == 0 && column == 0 ? 0.12 : 0.04))
                            .overlay {
                                Rectangle().strokeBorder(ink.opacity(0.25), lineWidth: max(1, scale))
                            }
                    }
                }
            }
        }
    }

    private var placeholder: some View {
        let source = widget.property("src")

        return VStack(spacing: 4 * scale) {
            Image(systemName: widget.kind.icon)
            Text(verbatim: source.isEmpty ? widget.kind.title : source)
                .lineLimit(1)
        }
        .padding(4 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ink.opacity(0.06))
        .overlay {
            Rectangle().strokeBorder(ink.opacity(0.35),
                                      style: StrokeStyle(lineWidth: max(1, scale), dash: [4 * scale]))
        }
    }

    private var dial: some View {
        let span = Double(widget.maximum) - Double(widget.minimum)
        let value = Double(widget.value) - Double(widget.minimum)
        let fraction = span == 0 ? 0 : min(max(value / span, 0), 1)
        let sweep = Double(widget.property("arc_sweep")) ?? 270
        let rotation = Double(widget.property("rotation")) ?? 0
        let full = widget.kind == .spinner ? 1 : 0.75
        let filled = widget.kind == .spinner ? sweep / 360 : full * fraction

        return ZStack {
            Circle().trim(from: 0, to: full)
                .stroke(ink.opacity(0.2), style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round))
            Circle().trim(from: 0, to: filled)
                .stroke(accent, style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round))
        }
        .rotationEffect(.degrees(135 + rotation))
        .padding(4 * scale)
    }

    private var calendar: some View {
        let calendar = Calendar(identifier: .gregorian)
        let year = Int(widget.property("shown_year")) ?? 2026
        let month = Int(widget.property("shown_month")) ?? 1
        let start = calendar.date(from: DateComponents(year: year, month: month, day: 1))
        let days = start.flatMap { calendar.range(of: .day, in: .month, for: $0) }.map(Array.init) ?? []
        let offset = start.map { calendar.component(.weekday, from: $0) - 1 } ?? 0
        let cells = Array(repeating: "", count: offset) + days.map(String.init)
        let rows = stride(from: 0, to: cells.count, by: 7).map { index in
            let week = Array(cells[index..<min(index + 7, cells.count)])

            return week + Array(repeating: "", count: 7 - week.count)
        }

        return VStack(spacing: 2 * scale) {
            Text(verbatim: "\(calendar.shortMonthSymbols[month - 1]) \(year)")
            grid([calendar.veryShortWeekdaySymbols] + rows)
        }
    }

    private var options: some View {
        let options = widget.lines(for: "options")
        let label = options.isEmpty ? widget.kind.title : options[widget.selectedOption]

        return HStack {
            Text(verbatim: label).lineLimit(1)
            Spacer(minLength: 2 * scale)
            Image(systemName: widget.kind == .roller ? "chevron.up.chevron.down" : "chevron.down")
        }
        .padding(5 * scale)
        .frame(maxHeight: .infinity)
        .background(ink.opacity(0.1))
    }

    private var keyboardRows: [[String]] {
        switch widget.property("mode") {
        case "number": [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["−", "0", "."]]
        case "text_upper": ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"].map { $0.map(String.init) }
        case "text_arabic": ["ضصثقفغعهخح", "شسيبلاتنم", "ئءؤرلاىة"].map { $0.map(String.init) }
        case "special": ["1234567890", "!@#$%^&*", "()+-=[]"].map { $0.map(String.init) }
        default: ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map { $0.map(String.init) }
        }
    }

    private var chart: some View {
        let values = widget.chartValues
        let low = CGFloat(min(values.min() ?? 0, 0))
        let high = CGFloat(max(values.max() ?? 1, 1))
        let type = widget.property("type")

        return Canvas { context, size in
            let step = size.width / CGFloat(max(values.count, 1))
            let points = values.enumerated().map { index, value in
                CGPoint(x: (CGFloat(index) + 0.5) * step,
                        y: size.height * (high - CGFloat(value)) / (high - low))
            }
            if type == "line" {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(accent), lineWidth: max(1, 2 * scale))
            } else {
                let baseline = size.height * high / (high - low)

                for point in points {
                    if type == "scatter" {
                        context.fill(Path(ellipseIn: CGRect(x: point.x - scale, y: point.y - scale, width: 2 * scale, height: 2 * scale)),
                                     with: .color(accent))
                    } else {
                        context.fill(Path(CGRect(x: point.x - step / 3, y: min(point.y, baseline),
                                                 width: step * 2 / 3, height: abs(baseline - point.y))), with: .color(accent))
                    }
                }
            }
        }
        .padding(4 * scale)
        .background(ink.opacity(0.06))
    }

    private var ruler: some View {
        let count = Int(widget.property("total_tick_count")) ?? 11
        let interval = Int(widget.property("major_tick_every")) ?? 5

        return VStack(spacing: 2 * scale) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<count, id: \.self) { index in
                    Rectangle().fill(ink)
                        .frame(width: max(1, scale), height: (index % interval == 0 ? 9 : 5) * scale)
                        .frame(maxWidth: .infinity)
                }
            }
            if widget.property("label_show") == "true" {
                HStack {
                    Text(verbatim: String(widget.minimum))
                    Spacer()
                    Text(verbatim: String(widget.maximum))
                }
            }
        }
    }

    private func grid(_ rows: [[String]]) -> some View {
        let isTable = widget.kind == .table
        let columns = rows.map(\.count).max() ?? 0
        let fill = (isTable ? widget.cellBackground ?? widget.background : nil).map { Color(rgb: $0) }
        let contentInk = (isTable ? widget.cellTextColor : nil).map { Color(rgb: $0) } ?? ink

        return VStack(spacing: scale) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: scale) {
                    ForEach(0..<(isTable ? columns : rows[row].count), id: \.self) { column in
                        Text(verbatim: rows[row].indices.contains(column) ? rows[row][column] : "")
                            .lineLimit(isTable ? nil : 1)
                            .foregroundStyle(contentInk)
                            .padding(.horizontal, isTable ? 4 * scale : 0)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isTable ? .leading : .center)
                            .background(fill ?? ink.opacity(0.09))
                    }
                }
            }
        }
    }
}
