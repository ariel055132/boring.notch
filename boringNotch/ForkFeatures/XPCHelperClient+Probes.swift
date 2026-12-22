import AsyncXPCConnection
import Foundation

/// Battery requests waiting for the helper. Each one resumes exactly once: by reply,
/// connection error, deadline or cancellation, whichever comes first.
@MainActor
final class PendingDeviceBatteryRequests {
    private var replies: [UUID: CheckedContinuation<DeviceBatteryResult, Error>] = [:]
    private var deadlines: [UUID: Task<Void, Never>] = [:]

    func add(_ id: UUID, reply: CheckedContinuation<DeviceBatteryResult, Error>, deadline: Task<Void, Never>) {
        replies[id] = reply
        deadlines[id] = deadline
    }

    func finish(_ id: UUID, result: Result<DeviceBatteryResult, Error>) {
        deadlines.removeValue(forKey: id)?.cancel()
        replies.removeValue(forKey: id)?.resume(with: result)
    }
}

// MARK: - Device batteries

extension XPCHelperClient {
    func fetchDeviceBatteries(_ request: DeviceBatteryRequest) async throws -> DeviceBatteryResult {
        let encoded = try JSONEncoder().encode(request)
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                _ = ensureRemoteService()
                let deadline = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(18))
                    guard !Task.isCancelled, let self else { return }
                    self.pendingDeviceBatteries.finish(request.id, result: .failure(DeviceBatterySourceState.timedOut))
                    self.cancelDeviceBatteryRequest(request.id)
                }
                pendingDeviceBatteries.add(request.id, reply: continuation, deadline: deadline)
                let proxy = connection?.remoteObjectProxyWithErrorHandler { @Sendable [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.pendingDeviceBatteries.finish(request.id, result: .failure(DeviceBatterySourceState.unavailable))
                    }
                } as? BoringNotchXPCHelperProtocol
                guard let proxy else {
                    pendingDeviceBatteries.finish(request.id, result: .failure(DeviceBatterySourceState.unavailable))
                    return
                }
                proxy.fetchDeviceBatteries(encoded) { [weak self] data, failure in
                    Task { @MainActor [weak self] in
                        let result: Result<DeviceBatteryResult, Error>
                        if let failure { result = .failure(DeviceBatterySourceState(rawValue: failure) ?? .unavailable) }
                        else if let data, data.count <= 1_048_576,
                                let decoded = try? JSONDecoder().decode(DeviceBatteryResult.self, from: data) {
                            result = .success(decoded)
                        } else { result = .failure(DeviceBatterySourceState.invalidResponse) }
                        self?.pendingDeviceBatteries.finish(request.id, result: result)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancelDeviceBatteryRequest(request.id) }
        }
    }

    func cancelDeviceBatteryRequest(_ id: UUID) {
        pendingDeviceBatteries.finish(id, result: .failure(DeviceBatterySourceState.cancelled))
        // Never create a new connection merely to cancel an old request.
        guard let service = remoteService else { return }
        Task {
            try? await service.withService { service in service.cancelDeviceBatteryRequest(id.uuidString) }
        }
    }
}

// MARK: - AI usage

extension XPCHelperClient {
    func fetchClaudeUsage(_ request: ClaudeUsageRequest) async throws -> ClaudeUsageResult {
        let service = ensureRemoteService()
        let encoded = try JSONEncoder().encode(request)
        let data: Data = try await service.withContinuation { service, continuation in
            service.fetchClaudeUsage(encoded) { data, failure in
                if let failure {
                    continuation.resume(throwing: ClaudeUsageFailure(rawValue: failure) ?? .connection)
                } else if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: ClaudeUsageFailure.invalidResponse)
                }
            }
        }
        try Task.checkCancellation()
        guard let result = try? JSONDecoder().decode(ClaudeUsageResult.self, from: data) else {
            throw ClaudeUsageFailure.invalidResponse
        }
        return result
    }

    func fetchCodexUsage(_ request: CodexUsageRequest) async throws -> CodexUsageResult {
        let service = ensureRemoteService()
        let encodedRequest = try JSONEncoder().encode(request)
        let data: Data = try await service.withContinuation { service, continuation in
            service.fetchCodexUsage(encodedRequest) { data, failure in
                if let failure {
                    continuation.resume(throwing: CodexUsageFailure(rawValue: failure) ?? .connection)
                } else if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: CodexUsageFailure.invalidResponse)
                }
            }
        }
        try Task.checkCancellation()
        do {
            return try JSONDecoder().decode(CodexUsageResult.self, from: data)
        } catch {
            throw CodexUsageFailure.invalidResponse
        }
    }
}
