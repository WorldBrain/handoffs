import Darwin
import Foundation

@main
enum HandoffsDaemon {
    static func main() {
        FileHandle.standardError.write(
            Data("handoffsd is pre-alpha; daemon implementation begins after the U0 host-contract gate.\n".utf8)
        )
        exit(EX_UNAVAILABLE)
    }
}
