import Foundation

/// Usage and battery requests this fork adds to the helper. The helper target also compiles this file;
/// BoringNotchXPCHelperProtocol inherits it, so upstream's protocol needs no other change.
@objc protocol ProbeXPCProtocol {
    func fetchDeviceBatteries(_ request: Data, with reply: @escaping @Sendable (Data?, String?) -> Void)
    func cancelDeviceBatteryRequest(_ id: String)
    func fetchClaudeUsage(_ request: Data, with reply: @escaping @Sendable (Data?, String?) -> Void)
    func fetchCodexUsage(_ request: Data, with reply: @escaping @Sendable (Data?, String?) -> Void)
}
