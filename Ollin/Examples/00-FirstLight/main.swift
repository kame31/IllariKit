import Foundation
import IllariKit
import Ollin

let illari = Illari("http://127.0.0.1:9001/config.json")

do {
    try await illari.waitUntilReady()
    printResources(illari)

    // Only change a light when you pass its slug on the command line.
    if let slug = CommandLine.arguments.dropFirst().first {
        let light = illari.light(slug)
        light.set(.init(hsl: HSL(.orange), brightness: 0.1, power: true), transition: 1)
        illari.flush()
        if let message = illari.diagnostic { print(message) }
    }
} catch {
    print("Could not load Illari configuration: \(error)")
    exit(1)
}
