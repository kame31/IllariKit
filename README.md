# IllariKit

IllariKit is the developer toolkit for **Illari by Lumos Ra**. Discover the lighting resources configured in Illari and send Open Sound Control messages to them. Illari manages Hue authentication, Bridge scheduling, Entertainment streaming and device state.

- **[Ollin and Swift](Ollin/README.md)** — Install the macOS package, run a sketch or explore the [API](Ollin/Documentation/API.md) and [four interactive examples](Ollin/Documentation/Examples.md).
- **[OSC Developer Reference](Documentation/OSC/DeveloperReference.md)** — Use any OSC sender. Start with the [configuration specification](Documentation/OSC/ConfigurationSpecification.md), [JSON Schema](Documentation/OSC/config.schema.json) and [synthetic snapshot](Documentation/OSC/config.example.json).

## Start with First Light

Open [Ollin/Examples/Package.swift](Ollin/Examples/Package.swift) in Xcode and choose **FirstLight**. Set the Config URL in [FirstLight.swift](Ollin/Examples/00-FirstLight/FirstLight.swift) and press Run. The sketch prints lights, rooms, scenes and the selected Entertainment area to the debug console. It automatically sends a random color to a randomly chosen color light every second, with a one-second transition.

## Try a sketch

Enable OSC in Illari and copy its Config URL. This sketch previews orange locally. Click to request low output on the first discovered light that supports color, gain and power.

```swift
import Ollin
import IllariKit

@main final class OrangeLight: Sketch {
    let illari = Illari("http://127.0.0.1:9001/config.json")
    let swatch = Color.orange

    override func setup() { extend(illari) }
    override func draw() { background(swatch) }

    override func mousePressed() {
        guard illari.state == .ready else { return }
        let lamp = illari.lights.first {
            $0.capabilities.color && $0.capabilities.brightness && $0.capabilities.power
        }
        lamp?.set(.init(hsl: HSL(swatch), brightness: 0.1, power: true), transition: 1)
    }
}
```

From this checkout, run `swift run --package-path Ollin/Examples ColorPicker`. A successful configuration load confirms discovery only. OSC lighting requests have no general acknowledgement. See the [coverage matrix and hardware checklist](Ollin/Documentation/ProtocolCoverage.md).
