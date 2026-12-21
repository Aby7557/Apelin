import ApelinProtocol
import Foundation

extension Notification.Name {
    static let enabledModelsChanged = Notification.Name("wiki.qaq.apelin.enabledModelsChanged")
}

enum EnabledModels {
    static func ids(for provider: AgentProvider) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "enabledModels.\(provider.rawValue)") ?? [])
    }

    static func save(_ models: Set<String>, custom: Set<String>, hidden: Set<String>, for provider: AgentProvider) {
        UserDefaults.standard.set(models.sorted(), forKey: "enabledModels.\(provider.rawValue)")
        UserDefaults.standard.set(custom.sorted(), forKey: "customModels.\(provider.rawValue)")
        UserDefaults.standard.set(hidden.sorted(), forKey: "hiddenModels.\(provider.rawValue)")
        NotificationCenter.default.post(name: .enabledModelsChanged, object: nil)
    }

    static func remove(for provider: AgentProvider) {
        forget(provider.rawValue)
        forgetGroups(for: provider)
        NotificationCenter.default.post(name: .enabledModelsChanged, object: nil)
    }

    private static func forget(_ name: String, in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: "enabledModels.\(name)")
        defaults.removeObject(forKey: "customModels.\(name)")
        defaults.removeObject(forKey: "hiddenModels.\(name)")
        ModelLimitsStore.remove(forName: name, in: defaults)
    }

    private static func forgetGroups(for provider: AgentProvider) {
        var configuration = ModelGroupsStore.load()
        configuration.groups = configuration.groups.map { group in
            var group = group
            group.members.removeAll { $0.provider == provider }
            return group
        }
        ModelGroupsStore.save(configuration)
    }
    static func customIDs(for provider: AgentProvider) -> [String] {
        UserDefaults.standard.stringArray(forKey: "customModels.\(provider.rawValue)") ?? []
    }

    static func hiddenIDs(for provider: AgentProvider) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "hiddenModels.\(provider.rawValue)") ?? [])
    }

    static func forgetRetiredProviders(in defaults: UserDefaults = .standard) {
        let retired = Set(AgentProvider.retired.map(\.name))
        for name in retired {
            forget(name, in: defaults)
        }
        if defaults === UserDefaults.standard {
            var configuration = ModelGroupsStore.load()
            configuration.groups = configuration.groups.map { group in
                var group = group
                group.members.removeAll { retired.contains($0.provider.rawValue) }
                return group
            }
            ModelGroupsStore.save(configuration)
        }
        ComposerModelSelection.forgetRetiredProvider(in: defaults)
    }

    static func accounts(from accounts: [AgentAccount]) -> [AgentAccount] {
        accounts.compactMap { account in
            guard account.signedIn else { return nil }
            var enabled = account
            let ids = ids(for: account.provider).subtracting(hiddenIDs(for: account.provider))
            enabled.models = account.isAPIKeyAccount ? ids.sorted() : (account.models ?? []).filter { ids.contains($0) }
            return enabled.models?.isEmpty == false ? enabled : nil
        }
    }
}
