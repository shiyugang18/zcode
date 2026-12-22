import Foundation

/// 诊断日志里对地址的脱敏描述：只保留 scheme、主机、路径和**参数名**。
///
/// 参数值不进日志——`sid`、OAuth 的 `code` / `state` 这些都不该出现在一份会被复制出去的文本里。
enum Diagnostics {
    static func describe(_ url: URL?) -> String {
        guard let url else { return "∅" }
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return String(url.absoluteString.prefix(60))
        }
        // about:blank、data: 这类没有主机的地址原样给出，截断防止刷屏
        guard let host = parts.host else {
            return String(url.absoluteString.prefix(60))
        }
        var text = "\(parts.scheme ?? "?")://\(host)\(parts.path)"
        let names = (parts.queryItems ?? []).map(\.name).filter { !$0.isEmpty }
        if !names.isEmpty {
            text += "?" + names.joined(separator: ",")
        }
        return text
    }
}
