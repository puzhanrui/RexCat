import Foundation
import Security

// 统一网络会话：信任所有证书。
// 猫源服务器常用自签名或新签发的证书链，iOS 15.3 等老系统的根证书库较旧，
// 系统默认 URLSession.shared 会直接报 "SSL 错误"（NSURLErrorSecureConnectionFailed）。
// 这里在 TLS 挑战阶段放行 serverTrust，使 App 能连上任意 HTTPS 猫源。
final class TrustAllDelegate: NSObject, URLSessionDelegate {
    static let shared = TrustAllDelegate()

    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            // 放行证书信任，让老系统也能连新证书链的源站。
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

enum Net {
    // 注意：不能复用 URLSession.shared（它用的是系统默认 delegate，会拒绝证书）。
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        // 订阅配置约 6.6MB，慢网下总耗时可能超过 60s；放宽整体资源超时，
        // 避免大文件下载被过早中断。单次请求空闲超时仍保持 30s。
        cfg.timeoutIntervalForResource = 300
        cfg.urlCache = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg, delegate: TrustAllDelegate.shared, delegateQueue: nil)
    }()

    /// 搜索专用会话（v64）：请求 30s / 整体资源 60s。
    /// v51 的 20s 请求超时与站点脚本自身的 axios 超时撞车（如 wexaitiantang 正是 20s），
    /// 真机日志出现同一秒约 60 次「请求超时」，慢的 4K / 网盘源在站点脚本返回前就被
    /// Swift 侧切断 → 冷却 → 不入桶，这是「RexCat 比 MiraPlay 搜得少」的直接可控原因。
    /// 放宽到 30s 给站点脚本留出完整超时窗口（15s / 20s 两类都能先返回），
    /// 与 NodeCatClient.searchTimeout 保持一致。
    /// ephemeral + 无缓存，避免命中过期快照；证书放行必须复用 TrustAllDelegate.shared，
    /// 否则自签名 / 新证书链猫源在 iOS 15.3 上连不上。
    /// 订阅下载 / 详情 / 播放仍用 Net.session 的 30s / 300s 长超时，互不干扰。
    static let searchSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        cfg.urlCache = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg, delegate: TrustAllDelegate.shared, delegateQueue: nil)
    }()

    /// 本地回环探针专用会话：isControlAlive(1s) / isConfigReady(3s) 通过
    /// URLRequest.timeoutInterval 单独收窄；这里只把整体资源超时压到 5s，
    /// 保证控制端点心跳永不因大文件会话的 300s 资源超时而挂死。
    /// 探针只走 127.0.0.1 明文 HTTP，无需 TLS 信任放行。
    static let probeSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3
        cfg.timeoutIntervalForResource = 5
        cfg.urlCache = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()
}
