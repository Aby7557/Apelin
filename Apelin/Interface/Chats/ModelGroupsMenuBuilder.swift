import ApelinProtocol

struct ModelMenuSection: Equatable {
    var id: String
    var title: String
    var account: AgentAccount
    var models: [String]
}

enum ModelGroupsMenuBuilder {
    static func sections(accounts: [AgentAccount], configuration: ModelGroupsConfiguration) -> [ModelMenuSection] {
        let available = EnabledModels.accounts(from: accounts)
        guard !available.isEmpty else { return [] }
        guard !configuration.groups.isEmpty else { return providerSections(available) }
        var result: [ModelMenuSection] = []
        var assigned = Set<ModelGroupMember>()
        let groups = configuration.groups.sorted {
            if $0.id == configuration.defaults.primary { return true }
            if $1.id == configuration.defaults.primary { return false }
            return false
        }
        for group in groups {
            for account in available {
                let models = (account.models ?? []).filter { model in
                    let member = ModelGroupMember(provider: account.provider, model: model)
                    guard group.members.contains(member) else { return false }
                    assigned.insert(member)
                    return true
                }
                guard !models.isEmpty else { continue }
                result.append(ModelMenuSection(id: "group.\(group.id).\(account.provider.rawValue)", title: "\(group.name) · \(account.customName ?? account.account ?? account.provider.displayName)", account: account, models: models))
            }
        }
        let ungrouped = available.compactMap { account -> ModelMenuSection? in
            let models = (account.models ?? []).filter { !assigned.contains(ModelGroupMember(provider: account.provider, model: $0)) }
            guard !models.isEmpty else { return nil }
            return ModelMenuSection(id: "ungrouped.\(account.provider.rawValue)", title: "未分组 · \(account.customName ?? account.account ?? account.provider.displayName)", account: account, models: models)
        }
        return result + ungrouped
    }

    private static func providerSections(_ accounts: [AgentAccount]) -> [ModelMenuSection] {
        accounts.compactMap { account in
            guard let models = account.models, !models.isEmpty else { return nil }
            return ModelMenuSection(id: account.provider.rawValue, title: account.customName ?? account.account ?? account.provider.displayName, account: account, models: models)
        }
    }
}
