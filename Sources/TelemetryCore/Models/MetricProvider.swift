import Foundation

/// すべてのメトリクス取得プロバイダの共通プロトコル
public protocol MetricProvider: Sendable {
    associatedtype Output: Sendable
    var identifier: String { get }
    func sample() async -> Output
}

/// 将来のプラグイン拡張（任意シェルコマンドや外部API）を差し込むためのプロトコル
public protocol CustomMetricProvider: Sendable {
    var identifier: String { get }
    func sampleCustomMetrics() async -> [CustomMetric]
}
