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
        // Start drawing here. The sketch leaves your lights unchanged.
        background(.black)
    }
}
