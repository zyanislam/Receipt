#!/bin/zsh
# Runs the app's unit tests (models, mapper, services, formatter) on macOS, without the simulator.
# Builds a throwaway Swift package in a temp folder that links to the real source files.
# SwiftUI views aren't included: they need the simulator (`xcodebuild test`).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$(mktemp -d)/KittyMacCheck"
trap 'rm -rf "$(dirname "$PKG")"' EXIT
mkdir -p "$PKG/Sources/Kitty" "$PKG/Tests/KittyTests"

for f in "$ROOT"/Persistence/*.swift "$ROOT"/Persistence/*/*.swift "$ROOT"/Services/*.swift "$ROOT"/App/AppEnvironment.swift; do
  ln -s "$f" "$PKG/Sources/Kitty/$(basename "$f")"
done
# Screen logic that doesn't use SwiftUI (view models, form state) is tested too.
for f in "$ROOT"/Features/**/*.swift(N); do
  grep -q "^import SwiftUI" "$f" || ln -s "$f" "$PKG/Sources/Kitty/$(basename "$f")"
done
for f in "$ROOT"/KittyTests/*.swift; do
  ln -s "$f" "$PKG/Tests/KittyTests/$(basename "$f")"
done

cat > "$PKG/Package.swift" <<SWIFT
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "KittyMacCheck",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "$ROOT/Packages/SplitKit")],
    targets: [
        .target(name: "Kitty", dependencies: [.product(name: "SplitKit", package: "SplitKit")]),
        .testTarget(name: "KittyTests", dependencies: ["Kitty", .product(name: "SplitKit", package: "SplitKit")]),
    ]
)
SWIFT

cd "$PKG" && swift test "$@"
