struct ESPIDFProjectOptions {
    // ESP32-family chips have at most 64 GPIO numbers.
    static let buttonRange = 0...64

    var touchScreen = false
    var buttonCount = 0
}
