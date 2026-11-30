import Foundation

/// A header field name.
public typealias CustomHeaderFieldName = String

/// Supplies extra headers for each HTTP request the SDK makes.
///
/// Called synchronously, possibly concurrently: should return quickly and shouldn't block. Headers
/// the SDK sets itself win over conflicting entries, except `User-Agent`.
///
/// - Parameters:
///   - url: The request URL as a string.
///   - method: The HTTP method (e.g. `"GET"`, `"POST"`).
///   - requestBody: The request body, or `nil` if the request has no body.
public typealias CustomRequestHeaderProvider = @Sendable (
    _ url: String,
    _ method: String,
    _ requestBody: Data?
) -> [CustomHeaderFieldName: String]

public struct NetworkConfiguration: Sendable {
    public var customRequestHeaderProvider: CustomRequestHeaderProvider?

    public init(customRequestHeaderProvider: CustomRequestHeaderProvider? = nil) {
        self.customRequestHeaderProvider = customRequestHeaderProvider
    }
}
