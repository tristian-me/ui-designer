# Embedded UI Designer

This repository contains a native macOS SwiftUI editor for designing LVGL layouts for embedded displays. Editable projects use the app’s YAML format. Firmware integration uses LVGL C export or the Python generator copied beside new projects.

## Code organisation

- Put page-level views and sheets in `Embedded UI Designer/Pages/`.
- Put reusable controls, canvas views, toolbars, and inspectors in `Embedded UI Designer/Views/`.
- Put shared Swift enums in `Embedded UI Designer/Enums/`. Keep private implementation enums and service namespaces with their owning code.
- Put project models, editor state, and editing operations in `Embedded UI Designer/Models/`. Route project edits through `Workspace` so they participate in autosave and undo/redo.
- Put persistence, security-scoped project locations, and code generation in `Embedded UI Designer/Services/`.
- Keep the bundled Python generator in `Embedded UI Designer/Resources/generate_lvgl.py`.

## Swift and SwiftUI conventions

- Follow Apple’s Swift API Design Guidelines and use standard macOS controls and interaction patterns.
- Declare local variables at the top of their function or owning scope where dependencies allow. Keep declarations that depend on a guard or earlier work immediately after that prerequisite.
- Put explicit return statements, loop bodies, and conditional bodies on their own lines. Use blank lines to separate control-flow blocks and final returns from nearby work. Keep `else` and `catch` attached to their blocks.
- Keep SwiftUI views focused on presentation and bindings. Reuse existing models, controls, and services before introducing another abstraction.
- Keep business logic simple. Respect the project’s MainActor default isolation and preserve existing error handling.
- Give icon-only controls accessible labels and help text. Check changed layouts in the running app when practical.

## Projects and firmware output

- Keep existing YAML projects readable when adding model fields. Use optional fields or explicit decoding defaults where older files omit a value.
- Keep project names independent of filenames. New projects use `main.yaml` by default and place `generate_lvgl.py` beside the YAML. Preserve existing files and user-provided generators.
- Keep project-wide styles inheritable. Explicit screen and widget overrides take precedence. Use the existing bulk reset and undo mechanisms for changes that affect the entire project.
- Maintain parity between direct LVGL C export and the bundled Python generator when changing supported widgets, styles, IDs, geometry, or layer ordering. Python generation from YAML uses PyYAML and Pillow.
- Keep the editor’s own YAML schema independent of the LVGL XML specification. The public app’s firmware export is LVGL C.
- Guard generated code that refers to optional LVGL widgets or fonts. Preserve the layout position and clearly mark widgets that require firmware implementation.

## Verification

- Build the macOS target after Swift changes. With full Xcode selected, run this from the repository root.

  ```sh
  xcodebuild -project "Embedded UI Designer.xcodeproj" \
    -scheme "Embedded UI Designer" -destination 'platform=macOS' build
  ```

- For persistence changes, check save and reopen with representative YAML and an older project when applicable.
- For exporter changes, generate code from representative projects and compile-check it against the target LVGL headers when available. For Python generator changes, also run the script from a copied project folder with a fresh output directory.
- Keep firmware builds separate from hardware verification. Report whether generated code compiled, firmware linked, or the result was actually tested on a device.
