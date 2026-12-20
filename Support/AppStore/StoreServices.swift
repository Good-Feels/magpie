import Combine

// The store target has no independent updater or analytics SDK.
@MainActor
final class SoftwareUpdater: ObservableObject {
    func start() {}
}

@MainActor
struct AnalyticsService {
    static let shared = AnalyticsService()
    func configure() {}
    func trackAppOpened(hasCompletedOnboarding: Bool) {}
    func trackPopoverOpened(itemCount: Int) {}
    func trackSearchPerformed(queryLength: Int, resultCount: Int) {}
    func trackStatusItemHidden() {}
    func trackClipRestored(contentType: String) {}
    func flush() {}
}
