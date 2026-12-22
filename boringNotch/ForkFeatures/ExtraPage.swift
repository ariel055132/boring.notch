import SwiftUI

/// Pages this fork adds to the open notch. To add one, only change this file.
public enum ExtraPage: CaseIterable, Sendable {
    case weather
    case aiUsage

    var label: String {
        switch self {
        case .weather: "Weather"
        case .aiUsage: "AI Usage"
        }
    }

    var icon: String {
        switch self {
        case .weather: "cloud.sun.fill"
        case .aiUsage: "chart.bar.xaxis"
        }
    }

    var tab: TabModel { TabModel(label: label, icon: icon, view: .extra(self)) }
}

extension NotchViews {
    var isExtra: Bool {
        if case .extra = self { true } else { false }
    }
}

struct ExtraPageView: View {
    let page: ExtraPage

    var body: some View {
        switch page {
        case .weather: WeatherView()
        case .aiUsage: AIUsageView()
        }
    }
}
