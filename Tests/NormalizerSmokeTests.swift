import Foundation

@main
enum NormalizerSmokeTests {
    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else {
            fatalError(message)
        }
    }

    static func main() throws {
        let mihomoInput = """
        mixed-port: 7890
        tun:
          enable: false
          stack: gvisor
          mtu: 9000
          dns-hijack:
            - any:53
          strict-route: true
        """
        let mihomoOutput = try MihomoNormalizer.normalize(mihomoInput, useZashboard: false)
        require(mihomoOutput.contains("\n  stack: mixed\n"), "Mihomo must use the mixed TUN stack")
        require(!mihomoOutput.contains("stack: gvisor"), "Mihomo must not retain a pure gVisor stack")
        require(mihomoOutput.contains("  dns-hijack:\n    - any:53"), "Mihomo custom TUN fields must be preserved")
        require(mihomoOutput.contains("  strict-route: true"), "Mihomo strict-route must be preserved")

        let mihomoWithoutTun = try MihomoNormalizer.normalize("mixed-port: 7890", useZashboard: true)
        require(mihomoWithoutTun.contains("\n  stack: mixed\n"), "A generated Mihomo TUN must use mixed")
        require(mihomoWithoutTun.contains("external-controller: 127.0.0.1:9090"), "Zashboard controller must be preserved")

        let singBoxInput = """
        {
          "inbounds": [{"type": "tun", "stack": "system"}],
          "outbounds": [{"type": "direct", "tag": "direct"}]
        }
        """
        let singBoxOutput = try SingBoxNormalizer.normalize(singBoxInput, useZashboard: false)
        let singBoxData = Data(singBoxOutput.utf8)
        let singBoxRoot = try JSONSerialization.jsonObject(with: singBoxData) as? [String: Any]
        let singBoxInbounds = singBoxRoot?["inbounds"] as? [[String: Any]]
        require(singBoxInbounds?.first?["stack"] as? String == "gvisor", "sing-box must remain on gVisor")

        print("Normalizer smoke tests passed")
    }
}
