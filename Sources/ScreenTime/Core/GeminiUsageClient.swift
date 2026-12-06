import Foundation

protocol GeminiUsageFetching: Sendable {
    func fetchUsage() async throws -> GeminiUsageSnapshot
}

/// Queries Antigravity's built-in `agy usage --json` CLI using the signed-in local account.
struct AgyCLIUsageFetcher: GeminiUsageFetching {
    let executableOverride: String?
    let timeoutSeconds: TimeInterval

    init(executableOverride: String? = nil, timeoutSeconds: TimeInterval = 14) {
        self.executableOverride = executableOverride
        self.timeoutSeconds = timeoutSeconds
    }

    static func resolveExecutable(
        override: String? = nil,
        homeDirectory: String = NSHomeDirectory(),
        environmentPath: String? = ProcessInfo.processInfo.environment["PATH"],
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) -> String? {
        if let override, !override.isEmpty {
            return isExecutable(override) ? override : nil
        }

        var candidates = [
            "\(homeDirectory)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
        ]

        if let environmentPath {
            for dir in environmentPath.split(separator: ":") where !dir.isEmpty {
                let candidate = "\(dir)/agy"
                if !candidates.contains(candidate) {
                    candidates.append(candidate)
                }
            }
        }

        return candidates.first(where: isExecutable)
    }

    func fetchUsage() async throws -> GeminiUsageSnapshot {
        guard let executablePath = Self.resolveExecutable(override: executableOverride) else {
            throw GeminiUsageError.cliNotFound
        }

        let (stdout, stderr, exitCode) = try await runProcess(
            executablePath: executablePath,
            arguments: ["usage", "--json"],
            timeout: timeoutSeconds
        )

        if exitCode != 0 {
            let errText = String(data: stderr, encoding: .utf8)?.lowercased() ?? ""
            if errText.contains("auth") || errText.contains("login") || errText.contains("sign in") || errText.contains("unauthenticated") {
                throw GeminiUsageError.notSignedIn
            }
            throw GeminiUsageError.processFailed(errText.isEmpty ? "exit \(exitCode)" : errText)
        }

        return try GeminiUsageParser.parse(data: stdout, fetchedAt: Date())
    }

    /// Builds a clean environment for `agy` so stale local proxies, temporary CA certs,
    /// or parent Antigravity session variables never break quota fetches.
    static func sanitizedEnvironment(
        from base: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: String = NSHomeDirectory()
    ) -> [String: String] {
        var env: [String: String] = [
            "HOME": homeDirectory,
        ]
        for key in ["USER", "LOGNAME", "TMPDIR", "LANG", "LC_ALL", "SHELL"] {
            if let value = base[key], !value.isEmpty {
                env[key] = value
            }
        }
        let standardPaths = [
            "\(homeDirectory)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin",
        ]
        env["PATH"] = standardPaths.joined(separator: ":")
        return env
    }

    private func runProcess(
        executablePath: String,
        arguments: [String],
        timeout: TimeInterval
    ) async throws -> (stdout: Data, stderr: Data, exitCode: Int32) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let home = NSHomeDirectory()
        process.currentDirectoryURL = URL(fileURLWithPath: home)
        process.environment = Self.sanitizedEnvironment(homeDirectory: home)

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice
        // A quota check is never urgent: let the scheduler favour whatever the user is doing.
        process.qualityOfService = .utility

        final class ProcessBox: @unchecked Sendable {
            let process: Process
            private let lock = NSLock()
            private var finished = false
            var timedOut = false
            var stdoutData = Data()
            var stderrData = Data()

            init(_ process: Process) { self.process = process }

            func claimFinish() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if finished { return false }
                finished = true
                return true
            }

            func terminateIfRunning() {
                if process.isRunning {
                    process.terminate()
                }
            }
        }

        let box = ProcessBox(process)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    do {
                        try process.run()
                    } catch {
                        if box.claimFinish() {
                            continuation.resume(throwing: GeminiUsageError.processFailed(error.localizedDescription))
                        }
                        return
                    }

                    let timeoutWork = DispatchWorkItem {
                        box.timedOut = true
                        box.terminateIfRunning()
                        if box.claimFinish() {
                            continuation.resume(throwing: GeminiUsageError.timedOut)
                        }
                    }
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

                    let readGroup = DispatchGroup()
                    readGroup.enter()
                    DispatchQueue.global(qos: .utility).async {
                        box.stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                        readGroup.leave()
                    }
                    readGroup.enter()
                    DispatchQueue.global(qos: .utility).async {
                        box.stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                        readGroup.leave()
                    }

                    process.waitUntilExit()
                    readGroup.wait()
                    timeoutWork.cancel()

                    guard box.claimFinish() else { return }

                    if box.timedOut {
                        continuation.resume(throwing: GeminiUsageError.timedOut)
                    } else {
                        continuation.resume(returning: (box.stdoutData, box.stderrData, process.terminationStatus))
                    }
                }
            }
        } onCancel: {
            box.terminateIfRunning()
        }
    }
}
