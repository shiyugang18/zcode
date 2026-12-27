import Foundation
import ZCodeRemoteCore

enum DefaultRemote {
    static let urlScheme = "zcode-remote"

    static var initialURL: URL {
        RemoteLink.baseURL
    }
}
