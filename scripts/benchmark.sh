#!/bin/sh
# Builds the scanner alone, optimised, and times a scan of the given folder:
#
#     ./scripts/benchmark.sh ~/Developer
#
# Run it twice and read the second result: the first also pays for a cold cache.
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
binary="$root/.build/scanner-benchmark"
mkdir -p "$root/.build"

swiftc -O -parse-as-library \
    "$root"/Sources/LumenDisk/Scanning/DiskScanner.swift \
    "$root"/Sources/LumenDisk/Scanning/DirectoryEntry.swift \
    "$root"/Sources/LumenDisk/Scanning/DirectoryReader.swift \
    "$root"/Sources/LumenDisk/Scanning/DependencyBuilder.swift \
    "$root"/Sources/LumenDisk/Scanning/FileIdentity.swift \
    "$root"/Sources/LumenDisk/Scanning/HardLinkRegistry.swift \
    "$root"/Sources/LumenDisk/Scanning/NodeBuilder.swift \
    "$root"/Sources/LumenDisk/Scanning/ScanExclusionPolicy.swift \
    "$root"/Sources/LumenDisk/Scanning/ScanWork.swift \
    "$root"/Sources/LumenDisk/Scanning/ScanWorkQueue.swift \
    "$root"/Sources/LumenDisk/Scanning/StartupDiskScanPolicy.swift \
    "$root"/Sources/LumenDisk/Models/DependencyKind.swift \
    "$root"/Sources/LumenDisk/Models/DirectoryContents.swift \
    "$root"/Sources/LumenDisk/Models/FileNode.swift \
    "$root"/Sources/LumenDisk/Models/ScanFailure.swift \
    "$root"/Sources/LumenDisk/Models/ScanProgress.swift \
    "$root"/Benchmarks/ScannerBenchmark.swift \
    -o "$binary"

exec "$binary" "$@"
