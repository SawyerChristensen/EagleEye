//
//  NetworkingSession.swift
//  EagleEye
//
//  Shared URLSession with real request timeouts for every networking service.
//

import Foundation

/// A process-wide `URLSession` configured with tighter timeouts than the system
/// default (60s `timeoutIntervalForRequest`), so a request on a flaky mobile
/// connection surfaces an error in seconds instead of leaving a loading spinner
/// (bill feed, member roster, district-detail sections, UK/Canada/Ireland
/// rosters) hung for a full minute.
///
/// Every service's injectable `session` property defaults to this instead of
/// `URLSession.shared`; the stored property is kept so tests can still swap in
/// a stub.
enum NetworkingSession {
    /// 15s per request, 30s per resource, and `waitsForConnectivity` so a brief
    /// offline blip is tolerated rather than failing instantly.
    static let shared: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.waitsForConnectivity = true
        return URLSession(configuration: configuration)
    }()
}
