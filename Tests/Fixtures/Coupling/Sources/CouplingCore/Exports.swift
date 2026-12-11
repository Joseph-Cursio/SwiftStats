@_exported import coupling_base
import Foundation

// A system module under a condition that holds on macOS. With Foundation,
// the only imports that move this module's `ceAll`.
#if canImport(Darwin)
import Darwin
#endif
