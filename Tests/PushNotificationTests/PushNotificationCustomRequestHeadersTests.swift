import Foundation
@testable import PushNotification
import Testing

/// Exercises the custom request header provider through `PushNotificationInterface`. One test per
/// independently-verifiable outcome.
struct PushNotificationCustomRequestHeadersTests {
    let issuer = testIssuer
    let accountId = testAccountId

    // --- delivery ---

    @Test func theCustomHeaderIsSent() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["x-test": "v"]), requests)

        try await sdk.updateToken()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "x-test") == "v")
    }

    @Test func theProviderReceivesTheRequestUrlAndMethod() async throws {
        let calls = Recorder<ProviderCall>()
        let sdk = try await makeSdk(provider(calls: calls))

        try await sdk.updateToken()

        let call = try #require(calls.all.first)
        #expect(call.url == "\(issuer)/pushNotification/api/v1/updateToken")
        #expect(call.method == "POST")
    }

    @Test func theProviderReceivesAChallengeIdAsOnePercentEncodedPathSegment() async throws {
        let calls = Recorder<ProviderCall>()
        let sdk = try await makeSdk(provider(calls: calls))

        _ = try? await sdk.fetchChallenge("a/b?c")

        #expect(calls.all.first?.url == "\(issuer)/pushNotification/api/v1/actions/a%2Fb%3Fc")
    }

    @Test func theProviderReceivesNoBodyForTheChallengeRequest() async throws {
        let calls = Recorder<ProviderCall>()
        let sdk = try await makeSdk(provider(calls: calls))

        _ = try await sdk.fetchChallenge()

        #expect(try #require(calls.all.first).body == nil)
    }

    @Test func theProviderReceivesTheBodyThatIsSent() async throws {
        let calls = Recorder<ProviderCall>()
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(calls: calls), requests)

        try await sdk.updateToken()

        let sent = try #require(requests.all.first).bodyData()
        #expect(try #require(calls.all.first).body == sent)
    }

    @Test func theProviderIsCalledOncePerSdkCall() async throws {
        let calls = Recorder<ProviderCall>()
        let sdk = try await makeSdk(provider(calls: calls))

        try await sdk.updateToken()

        #expect(calls.all.count == 1)
    }

    @Test func multipleCustomHeadersAreAllSent() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["x-a": "1", "x-b": "2", "x-c": "3"]), requests)

        try await sdk.updateToken()

        let request = try #require(requests.all.first)
        #expect(["x-a", "x-b", "x-c"].map { request.value(forHTTPHeaderField: $0) } == ["1", "2", "3"])
    }

    @Test func anEmptyHeaderMapLeavesTheRequestUnchanged() async throws {
        let withoutProvider = Recorder<URLRequest>()
        let withEmptyProvider = Recorder<URLRequest>()

        try await makeSdk(nil, withoutProvider).updateToken()
        try await makeSdk(provider(), withEmptyProvider).updateToken()

        #expect(
            try #require(withoutProvider.all.first).comparableHeaders ==
                #require(withEmptyProvider.all.first).comparableHeaders
        )
    }

    @Test func noProviderSendsNoCustomHeader() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(nil, requests)

        try await sdk.updateToken()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "x-test") == nil)
    }

    @Test func theProviderIsAskedAgainForEveryCall() async throws {
        let counter = Recorder<Int>()
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(
            { _, _, _ in
                counter.append(counter.all.count + 1)
                return ["x-count": String(counter.all.count)]
            },
            requests
        )

        try await sdk.updateToken()
        try await sdk.updateToken()

        #expect(requests.all.map { $0.value(forHTTPHeaderField: "x-count") } == ["1", "2"])
    }

    @Test func styPrefixedAndOtherHeadersAreBothSent() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["x-sty-a": "1", "x-other": "2"]), requests)

        try await sdk.updateToken()

        let request = try #require(requests.all.first)
        #expect(request.value(forHTTPHeaderField: "x-sty-a") == "1")
        #expect(request.value(forHTTPHeaderField: "x-other") == "2")
    }

    @Test func anEmptyHeaderValueIsSentAsAnEmptyValue() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["x-empty": ""]), requests)

        try await sdk.updateToken()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "x-empty") == "")
    }

    // --- precedence ---

    @Test func aCustomAuthorizationHeaderDoesNotReplaceTheSdks() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["Authorization": "Bearer custom-token"]), requests, enrolled: false)

        try await sdk.enroll()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "Authorization") == "Bearer ott-1")
    }

    @Test func aCustomContentTypeHeaderDoesNotReplaceTheSdks() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["Content-Type": "text/plain"]), requests)

        try await sdk.updateToken()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "Content-Type") == "application/jwt")
    }

    @Test func conflictingHeaderNamesAreMatchedCaseInsensitively() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["authorization": "Bearer custom-token"]), requests, enrolled: false)

        try await sdk.enroll()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "Authorization") == "Bearer ott-1")
    }

    @Test func aNonConflictingHeaderIsStillSentNextToADroppedOne() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(
            provider(["Authorization": "Bearer custom-token", "x-test": "v"]),
            requests,
            enrolled: false
        )

        try await sdk.enroll()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "x-test") == "v")
    }

    @Test func aDroppedCustomHeaderIsLoggedByName() async throws {
        let logging = RecordingLogging()
        let sdk = try await makeSdk(
            provider(["Authorization": "Bearer custom-token"]),
            enrolled: false,
            logging: logging
        )

        try await sdk.enroll()

        #expect(logging.lines.contains("WARN Dropped header: Authorization"))
    }

    @Test func theValueOfADroppedCustomHeaderIsNotLogged() async throws {
        let logging = RecordingLogging()
        let sdk = try await makeSdk(
            provider(["Authorization": "Bearer custom-token"]),
            enrolled: false,
            logging: logging
        )

        try await sdk.enroll()

        #expect(logging.lines.allSatisfy { !$0.contains("custom-token") })
    }

    @Test func aCustomHeaderThatIsSentIsNotLogged() async throws {
        let logging = RecordingLogging()
        let sdk = try await makeSdk(provider(["x-test": "secret-value"]), logging: logging)

        try await sdk.updateToken()

        #expect(logging.lines.allSatisfy { !$0.contains("x-test") && !$0.contains("secret-value") })
    }

    @Test func aCustomUserAgentReplacesTheDefault() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk(provider(["User-Agent": "my-app/1.0"]), requests)

        try await sdk.updateToken()

        #expect(try #require(requests.all.first).value(forHTTPHeaderField: "User-Agent") == "my-app/1.0")
    }

    // --- concurrency ---

    @Test func concurrentCallsEachGetTheHeadersComputedForTheirOwnRequest() async throws {
        let requests = Recorder<URLRequest>()
        let sdk = try await makeSdk({ url, _, _ in ["x-url": url] }, requests)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 1 ... 20 {
                group.addTask { _ = try await sdk.fetchChallenge("challenge-\(index)") }
            }
            try await group.waitForAll()
        }

        #expect(requests.all.count == 20)
        for request in requests.all {
            #expect(request.value(forHTTPHeaderField: "x-url") == request.url?.absoluteString)
        }
    }

    // --- API shape ---

    @Test func pushNotificationCanBeBuiltWithOrWithoutANetworkConfiguration() {
        let storage = FakePushNotificationStorage()

        _ = PushNotification(storage: storage)
        _ = PushNotification(storage: storage, networkConfiguration: NetworkConfiguration())
        _ = PushNotification(
            storage: storage,
            networkConfiguration: NetworkConfiguration(customRequestHeaderProvider: { _, _, _ in [:] })
        )
    }

    // --- helpers ---

    private struct ProviderCall: Sendable {
        let url: String
        let method: String
        let body: Data?
    }

    private func provider(
        _ headers: [String: String] = [:],
        calls: Recorder<ProviderCall>? = nil
    ) -> CustomRequestHeaderProvider {
        { url, method, body in
            calls?.append(ProviderCall(url: url, method: method, body: body))
            return headers
        }
    }

    private func makeSdk(
        _ provider: CustomRequestHeaderProvider?,
        _ requests: Recorder<URLRequest> = Recorder<URLRequest>(),
        enrolled: Bool = true,
        logging: Logging? = nil
    ) async throws -> PushNotification {
        let storage = FakePushNotificationStorage()
        if enrolled {
            _ = try await storage.createEnrollment(issuer: issuer, accountId: accountId, userName: nil, deviceName: nil)
        }
        return createTestPushNotificationSdk(
            storage: storage,
            logging: logging,
            networkConfiguration: NetworkConfiguration(customRequestHeaderProvider: provider)
        ) { request in
            requests.append(request)
            if request.httpMethod == "GET" {
                return respondJson(for: request, body: approveDenyResponseBody())
            }
            return respondSuccess(for: request)
        }
    }
}

private let testIssuer = "https://issuer.example.com"
private let testAccountId = "account-1"

private extension PushNotification {
    func enroll() async throws {
        let grant = EnrollmentGrant(
            issuer: testIssuer,
            oneTimeToken: "ott-1",
            accountId: testAccountId,
            displayUserName: "Jane"
        )
        _ = try await enrollDevice(
            grant: grant,
            deviceToken: "token-abc",
            deviceTokenType: .fcmToken,
            deviceName: "device"
        )
    }

    func fetchChallenge(_ challengeId: String = "challenge-1") async throws -> Challenge {
        try await handleMessage(
            envelopeMessageData(issuer: testIssuer, accountId: testAccountId, challengeId: challengeId)
        )
    }

    func updateToken() async throws {
        try await updateDeviceToken(
            issuer: testIssuer,
            accountId: testAccountId,
            deviceToken: "token-abc",
            deviceTokenType: .fcmToken
        )
    }
}

private extension URLRequest {
    /// The headers a test can compare between two requests: the mock session's own routing
    /// header differs per session and isn't something the SDK sets.
    var comparableHeaders: [String: String] {
        var headers = allHTTPHeaderFields ?? [:]
        headers.removeValue(forKey: MockURLProtocol.sessionIdHeader)
        return headers
    }
}

/// A thread-safe list a `@Sendable` mock handler or provider can append to.
private final class Recorder<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [T] = []

    var all: [T] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }

    func append(_ item: T) {
        lock.lock()
        defer { lock.unlock() }
        items.append(item)
    }
}
