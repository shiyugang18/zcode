import Foundation
import ZCodeRemoteCore

enum DefaultRemote {
    static let urlScheme = "zcode-remote"

    /// 首次启动（且本地没有历史记录）时打开的链接。
    ///
    /// 这就是桌面端 ZCode「远程控制」二维码指向的地址，换成你自己的即可；
    /// 之后以扫码 / 历史记录为准 —— 桌面端重新生成二维码后，在 App 里扫一下就行。
    static let initialLink =
        "https://zcode.z.ai/remote/v4?sid=d_CWBEx5px8n1G2iJp4aixrq"
        + "&mid=f7625afd-7c2f-4e66-8b0c-b49bf8531a40"
        + "&name=DESKTOP-GA39INA&app_version=4.2.1"

    static var initialURL: URL {
        RemoteLink.normalize(initialLink) ?? RemoteLink.baseURL
    }
}
