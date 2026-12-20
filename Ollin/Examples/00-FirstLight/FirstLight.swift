import Ollin
import IllariKit

@main final class FirstLight: Sketch {
    let illari = Illari("http://127.0.0.1:9001/config.json")

    override func setup() {
        extend(illari)

        // Discovery is asynchronous. Print the inventory once when it is ready.
        illari.onReady { kit in
            print("Lights")
            for light in kit.lights {
                print("  \(light.name) [\(light.slug)]")
            }

            // Each room has its own lights and scenes.
            print("\nRooms")
            for room in kit.rooms {
                print("  \(room.name) [\(room.slug)]")
                for light in room.lights {
                    print("    Light: \(light.name) [\(light.slug)]")
                }
                for scene in room.scenes {
                    print("    Scene: \(scene.name) [\(scene.slug)]")
                }
            }

            if kit.realtime.hasArea {
                let area = kit.realtime.area
                print("\nEntertainment area: \(area.name) [\(area.slug)]")
                for light in area.lights {
                    print("  \(light.name) [\(light.slug)]")
                }
            } else {
                print("\nNo Entertainment area selected")
            }
        }
    }

    override func draw() {
        background(.black)
        guard illari.state == .ready else { return }

        // Trigger once per second, regardless of the frame rate.
        guard time >= 1, every(1) else { return }

        let colorLights = illari.lights.filter { $0.capabilities.color }
        guard let light = colorLights.randomElement() else { return }

        // Change only the color. Keep the lamp's power and brightness.
        let hue = Double.random(in: 0..<1)
        let color = Color(hue: hue, saturation: 1, brightness: 1)
        light.color(color, transition: 1)
    }
}
