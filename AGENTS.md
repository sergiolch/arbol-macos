# Repository Guidelines

## Project Structure & Module Organization

Árbol is a native macOS process manager. Under `Sources/`, keep SwiftUI views in `App.swift` and `Panels.swift`, the AppKit table in `ProcessTable.swift`, and UI state in `Model.swift`. `Sampler.swift` collects metrics through the C bridge in `Monitor.c` and `Monitor.h`.

`Core.swift` contains the process tree and termination logic shared by the app and helper. `Authorization.swift` invokes `Helper.swift` for privileged operations. `Resources/` contains the icon generator and bundle metadata. Keep generated `.build/` and `Arbol.app/` out of commits.

## Build, Test, and Development Commands

Use Apple’s Command Line Tools on macOS. The deployment target is macOS 14. Quit Árbol before rebuilding. Run these commands from the project root.

- `./build.sh` compiles the app and helper, generates the helper digest, and verifies local signatures.
- `open Arbol.app` launches the compiled app for manual checks.
- `./test.sh` rebuilds the app, compiles the fixture and test executable, and runs the suite.

Both scripts list source files explicitly. Update the relevant compiler commands when adding files.

## Coding Style & Naming Conventions

Use four spaces in Swift and C. Use UpperCamelCase for Swift types, lowerCamelCase for Swift methods and properties, and snake_case for C functions. Add UI strings to both `Resources/en.lproj/Localizable.strings` and `Resources/es.lproj/Localizable.strings` with matching keys and placeholders. Keep test descriptions in Spanish. To format a changed Swift file, run

```sh
xcrun swift-format format --configuration '{"lineLength":115,"indentation":{"spaces":4}}' -i Sources/Core.swift
```

## Testing Guidelines

`Tests/Tests.swift` uses a standalone Swift runner with descriptive `check` assertions. Add regression cases to `simulate()` for PID reuse, branch changes, and authorization cancellation. Use `Tests/Fixture.c` for live tests. Send termination signals only to fixture processes. The suite exercises the helper without elevation. Document privileged checks separately.

## Commit & Pull Request Guidelines

Use short imperative subjects such as `Recheck process identity before termination`. Describe the behavior change, link relevant issues, and report test results. For UI changes, include screenshots with sensitive command arguments redacted.
