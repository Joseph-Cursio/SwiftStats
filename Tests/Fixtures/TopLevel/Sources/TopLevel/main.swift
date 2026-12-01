// Top-level code of each kind the collector's statement walk treats apart,
// with a declaration between its statements.

import Foundation

print("start", 1)

/// The weight a name carries.
func weight(of name: String) -> Int {
    name.count > 3 ? 2 : 1
}

guard CommandLine.arguments.count < 64 else {
    exit(2)
}

var total = 0
for name in CommandLine.arguments where name.isEmpty == false {
    total += weight(of: name)
}
_ = { (text: String) in print(text, total) }("total:")

#if DEBUG
print("debug", true)
if total > 10 {
    print("heavy", total - 10)
}
#else
print("release", 0.5)
while total < 3 {
    total += 1
}
#endif

#if os(macOS)
switch total {
case 0:
    print("none")

default:
    print("some", 14)
}
#elseif os(Linux)
print("Linux")
#endif
