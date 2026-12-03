import SwiftUI

struct WidgetArtwork: View {
    let widget: Widget
    let display: DisplaySettings
    let style: ProjectStyle
    let scale: CGFloat
    var imagePreview: NSImage?

    private var blue: Color { color(style.primaryColor ?? 0x1473d2) }
    private var ink: Color { color(style.textColor(for: widget) ?? (widget.kind == .button ? 0xffffff : 0x161616)) }
    private var track: Color { color(widget.background ?? 0xc5cbd2) }

    private var progress: CGFloat {
        let span = Double(widget.maximum) - Double(widget.minimum)
        let offset = Double(widget.value) - Double(widget.minimum)

        guard span != 0 else {
            return 0
        }

        return min(max(offset / span, 0), 1)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: CGFloat(widget.radius ?? defaultRadius) * scale)
                .fill(background)
            artwork
                .padding(CGFloat(widget.contentPadding) * scale)
        }
        .clipped()
        .allowsHitTesting(false)
    }

    private var defaultRadius: Int {
        switch widget.kind {
        case .container, .button, .textArea: 5
        case .led: min(widget.width, widget.height) / 2
        default: 0
        }
    }

    private var background: Color {
        if let background = widget.background {
            return color(background)
        }

        switch widget.kind {
        case .container:
            return color(0xe8edf2)
        case .button:
            return blue
        case .textArea:
            return color(0xf1f3f5)
        case .led:
            let brightness = Double(min(max(widget.brightness, 0), 255)) / 255
            let red = Int(Double((widget.color >> 16) & 255) * brightness)
            let green = Int(Double((widget.color >> 8) & 255) * brightness)
            let blue = Int(Double(widget.color & 255) * brightness)

            return color((red << 16) | (green << 8) | blue)
        default:
            return .clear
        }
    }

    @ViewBuilder
    private var artwork: some View {
        switch widget.kind {
        case .container, .led:
            EmptyView()
        case .label:
            caption(widget.text)
                .lineLimit(widget.longMode == .wrap ? nil : 1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .arcLabel:
            arcLabel
        case .image where imagePreview != nil:
            if let imagePreview {
                Image(nsImage: imagePreview)
                    .resizable()
                    .scaledToFit()
            }
        case .button:
            buttonArtwork
        case .checkbox:
            HStack(spacing: 4 * scale) {
                Image(systemName: widget.checked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(widget.checked ? blue : ink)
                caption(widget.text)
            }
            .font(.system(size: CGFloat(style.font(for: widget)?.rawValue ?? 14) * scale))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .toggle:
            if widget.hasSwitchLabel {
                HStack(spacing: CGFloat(Widget.switchLabelGap) * scale) {
                    if widget.switchLabelOnLeft {
                        switchCaption
                    }
                    switchTrack.frame(width: CGFloat(widget.switchTrackWidth) * scale)
                    if !widget.switchLabelOnLeft {
                        switchCaption
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            } else {
                switchTrack
            }
        case .slider, .bar:
            rangeArtwork
        case .textArea:
            caption(widget.text.isEmpty ? widget.placeholder : widget.text)
                .opacity(widget.text.isEmpty ? 0.65 : 1)
                .lineLimit(widget.oneLine ? 1 : nil)
                .padding(4 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default:
            AdditionalWidgetArtwork(widget: widget, scale: scale, fontSize: style.font(for: widget)?.rawValue, ink: ink, accent: blue)
        }
    }

    private var buttonArtwork: some View {
        let alignment: TextAlignment = switch widget.property("text_alignment") {
        case "left": .leading
        case "right": .trailing
        default: .center
        }
        let frameAlignment: Alignment = alignment == .leading ? .leading : alignment == .trailing ? .trailing : .center

        return HStack(spacing: 0) {
            buttonIcon(widget.buttonLeadingIcon, alignment: .leading)
            caption(widget.text)
                .multilineTextAlignment(alignment)
                .frame(maxWidth: .infinity, alignment: frameAlignment)
            buttonIcon(widget.buttonTrailingIcon, alignment: .trailing)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private func buttonIcon(_ icon: ButtonIcon, alignment: Alignment) -> some View {
        if icon != .none {
            Image(systemName: icon.systemImage)
                .font(.system(size: 14 * scale))
                .foregroundStyle(ink)
                .frame(width: CGFloat(widget.buttonIconSlot) * scale, alignment: alignment)
        }
    }

    private var switchCaption: some View {
        caption(widget.switchLabel)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var switchTrack: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let diameter = min(size.width, size.height) * 0.72
            let vertical = size.height > size.width

            Capsule().fill(widget.checked ? blue : track)
            Circle().fill(.white).frame(width: diameter, height: diameter)
                .position(x: vertical ? size.width / 2 : (widget.checked ? size.width - diameter * 0.7 : diameter * 0.7),
                          y: vertical ? (widget.checked ? diameter * 0.7 : size.height - diameter * 0.7) : size.height / 2)
        }
    }

    private var rangeArtwork: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let vertical = size.height > size.width
            let diameter = min(size.width, size.height)

            ZStack(alignment: vertical ? .bottom : .leading) {
                Capsule().fill(track)
                Capsule().fill(blue)
                    .frame(width: vertical ? size.width : size.width * progress,
                           height: vertical ? size.height * progress : size.height)
                if widget.kind == .slider {
                    Circle().fill(blue).overlay { Circle().strokeBorder(.white, lineWidth: scale) }
                        .frame(width: diameter, height: diameter)
                        .position(x: vertical ? size.width / 2 : diameter / 2 + progress * (size.width - diameter),
                                  y: vertical ? diameter / 2 + (1 - progress) * (size.height - diameter) : size.height / 2)
                }
            }
        }
    }

    private var arcLabel: some View {
        Canvas { context, size in
            let fontSize = CGFloat(style.font(for: widget)?.rawValue ?? 14) * scale
            let radius = max(scale, min(size.width, size.height) * 0.45 - fontSize / 2)
            let characters = widget.text.prefix(while: { !$0.isNewline }).prefix(256)
            let glyphs = characters.map { context.resolve(caption(String($0))) }
            let widths = glyphs.map { $0.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity)).width }
            var offset = -min(widths.reduce(0, +), .pi * radius) / 2

            for (glyph, width) in zip(glyphs, widths) {
                let angle = (offset + width / 2) / radius

                if angle > .pi / 2 {
                    break
                }

                var rotated = context
                rotated.translateBy(x: size.width / 2 + sin(angle) * radius,
                                    y: size.height / 2 - cos(angle) * radius)
                rotated.rotate(by: .radians(Double(angle)))
                rotated.draw(glyph, at: .zero)
                offset += width
            }
        }
    }

    private func caption(_ value: String) -> Text {
        Text(verbatim: value)
            .font(.system(size: CGFloat(style.font(for: widget)?.rawValue ?? 14) * scale))
            .foregroundStyle(ink)
    }

    private func color(_ rgb: Int) -> Color {
        Color(rgb: display.depth.previewRGB(rgb))
    }
}
