import OllinOSC

extension ColorPicker {
    var inputStatus: String {
        if let error = receiver?.lastError { return error }
        return listeningPort == 0
            ? "OSC input off   /   Set Input Port in Inspector" : "OSC input   /   UDP \(listeningPort)"
    }

    /// The optional controller edits inspector parameters. Only sendChanges talks to Illari.
    func updateOSCInput() {
        guard listeningPort != inputPort else { return }
        receiver?.stop()
        receiver = nil
        listeningPort = inputPort
        guard listeningPort > 0 else { return }

        let osc = OSCReceiver(port: listeningPort)
        osc.bind("/picker/hue", to: $hue)
        osc.bind("/picker/saturation", to: $saturation)
        osc.bind("/picker/lightness", to: $lightness)
        osc.bind("/picker/brightness", to: $brightness)
        osc.bind("/picker/temperature", to: $kelvin, from: 1...40000)
        osc.bind("/picker/transition", to: $seconds, from: 0...60)
        receiver = osc
        do { try osc.start() } catch { print(error) }
    }
}
