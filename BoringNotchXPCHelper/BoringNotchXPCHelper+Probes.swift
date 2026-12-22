import Foundation

// Fork-only probes. The class declares conformance through BoringNotchXPCHelperProtocol.
extension BoringNotchXPCHelper {
    @objc func fetchDeviceBatteries(_ request: Data, with reply: @escaping @Sendable (Data?, String?) -> Void) {
        Task {
            guard request.count <= 4096,
                  let query = try? JSONDecoder().decode(DeviceBatteryRequest.self, from: request) else {
                reply(nil, DeviceBatterySourceState.invalidResponse.rawValue)
                return
            }
            let result = await DeviceBatteryProbe.shared.fetch(query)
            reply(try? JSONEncoder().encode(result), nil)
        }
    }

    @objc func cancelDeviceBatteryRequest(_ id: String) {
        guard let id = UUID(uuidString: id) else { return }
        Task { await DeviceBatteryProbe.shared.cancel(id) }
    }

    @objc func fetchClaudeUsage(_ request: Data, with reply: @escaping @Sendable (Data?, String?) -> Void) {
        Task {
            guard let query = try? JSONDecoder().decode(ClaudeUsageRequest.self, from: request) else {
                reply(nil, ClaudeUsageFailure.invalidResponse.rawValue)
                return
            }
            let result = await ClaudeUsageProbe.shared.fetch(query)
            reply(try? JSONEncoder().encode(result), nil)
        }
    }

    @objc func fetchCodexUsage(_ request: Data, with reply: @escaping @Sendable (Data?, String?) -> Void) {
        Task {
            do {
                let query = try JSONDecoder().decode(CodexUsageRequest.self, from: request)
                let result = try await CodexUsageProbe.shared.fetch(query)
                reply(try JSONEncoder().encode(result), nil)
            } catch {
                reply(try? JSONEncoder().encode(CodexUsageResult(issue: .from(error))), nil)
            }
        }
    }
}
