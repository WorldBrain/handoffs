import Darwin
import Foundation

@main
enum HandoffsCLI {
    static func main() {
        FileHandle.standardError.write(
            Data("Handoffs is pre-alpha; command implementation begins after the U0 host-contract gate.\n".utf8)
        )
        exit(EX_UNAVAILABLE)
    }
}
