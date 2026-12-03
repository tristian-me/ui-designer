import AppKit
import SwiftUI

struct ColorOverride: View {
    let title: String
    @Binding var value: Int?
    private let defaultColor: Int

    init(_ title: String, value: Binding<Int?>, defaultColor: Int = 0x378afa) {
        self.title = title
        _value = value
        self.defaultColor = defaultColor
    }

    var body: some View {
        Toggle(title, isOn: enabled)

        if value != nil {
            ColorPicker(title, selection: ColorBinding(rgb).color, supportsOpacity: false)
        }
    }

    private var enabled: Binding<Bool> {
        Binding { value != nil } set: { value = $0 ? defaultColor : nil }
    }

    private var rgb: Binding<Int> {
        Binding { value ?? 0 } set: { value = $0 }
    }
}

struct ColorBinding {
    let value: Binding<Int>

    init(_ value: Binding<Int>) {
        self.value = value
    }

    var color: Binding<Color> {
        Binding {
            Color(rgb: value.wrappedValue)
        } set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else {
                return
            }

            let red = Int((rgb.redComponent * 255).rounded())
            let green = Int((rgb.greenComponent * 255).rounded())
            let blue = Int((rgb.blueComponent * 255).rounded())
            value.wrappedValue = (red << 16) | (green << 8) | blue
        }
    }
}

extension Color {
    init(rgb: Int) {
        self.init(red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}
