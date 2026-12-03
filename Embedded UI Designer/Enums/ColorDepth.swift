import Foundation

enum ColorDepth: String, Codable, CaseIterable, Identifiable {
    case monochrome = "I1"
    case grayscale = "L8"
    case rgb565 = "RGB565"
    case rgb888 = "RGB888"
    case xrgb8888 = "XRGB8888"

    var id: Self { self }

    func previewRGB(_ rgb: Int) -> Int {
        let red = (rgb >> 16) & 255
        let green = (rgb >> 8) & 255
        let blue = rgb & 255

        switch self {
        case .monochrome:
            return Self.luminance(rgb) >= 128 ? 0xffffff : 0
        case .grayscale:
            return Self.luminance(rgb) * 0x010101
        case .rgb565:
            return (((red >> 3) * 255 / 31) << 16)
                | (((green >> 2) * 255 / 63) << 8)
                | ((blue >> 3) * 255 / 31)
        case .rgb888, .xrgb8888:
            return rgb
        }
    }

    static func luminance(_ rgb: Int) -> Int {
        let red = (rgb >> 16) & 255
        let green = (rgb >> 8) & 255
        let blue = rgb & 255

        return (299 * red + 587 * green + 114 * blue) / 1000
    }

    var title: String {
        switch self {
        case .monochrome: "1-bit Monochrome (I1)"
        case .grayscale: "8-bit Grayscale (L8)"
        case .rgb565: "16-bit Color (RGB565)"
        case .rgb888: "24-bit Color (RGB888)"
        case .xrgb8888: "32-bit Color (XRGB8888)"
        }
    }
}
