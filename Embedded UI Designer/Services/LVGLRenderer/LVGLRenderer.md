The source archive contains the LVGL 9.4.0 library headers, source, and upstream licenses. The Xcode build extracts it into DerivedData and signs an offscreen renderer that inherits the application's sandbox. The renderer reads one JSON screen from standard input and returns one tightly packed BGRX frame on standard output.

The preview creates widgets through LVGL's public C APIs. Keep its layout and style mapping in step with the C exporter and the bundled Python generator.
