import ApelinProtocol
import Foundation

struct ModelGroupMember: Codable, Hashable, Identifiable {
    var provider: AgentProvider
    var model: String
    var id: String { "\(provider.rawValue)\u{1F}\(model)" }
}

struct AgentModelGroup: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var members: [ModelGroupMember]
    var imageInput = false
    var filesInput = false

    init(id: String = UUID().uuidString, name: String, members: [ModelGroupMember] = [], imageInput: Bool = false, filesInput: Bool = false) {
        self.id = id; self.name = name; self.members = members; self.imageInput = imageInput; self.filesInput = filesInput
    }
}

struct ModelGroupDefaults: Codable, Equatable {
    var primary, secondary, voiceInput, voiceOutput, imageInput: String?
    static let empty = ModelGroupDefaults()
}

struct ModelGroupsConfiguration: Codable, Equatable {
    var groups: [AgentModelGroup] = []
    var defaults = ModelGroupDefaults.empty
}

enum ModelGroupsStore {
    private static let key = "composer.modelGroups.v1"
    private static let changed = Notification.Name("wiki.qaq.apelin.modelGroupsChanged")
    static var didChangeNotification: Notification.Name { changed }

    static func load(from defaults: UserDefaults = .standard) -> ModelGroupsConfiguration {
        guard let data = defaults.data(forKey: key) else { return ModelGroupsConfiguration() }
        do {
            return normalized(try JSONDecoder().decode(ModelGroupsConfiguration.self, from: data))
        } catch {
            // persisted-read: preserve undecodable settings before allowing any later save to replace them
            defaults.set(data, forKey: "\(key).unreadable")
            return ModelGroupsConfiguration()
        }
    }

    static func save(_ value: ModelGroupsConfiguration, to defaults: UserDefaults = .standard) {
        let value = normalized(value)
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func group(for member: ModelGroupMember, in value: ModelGroupsConfiguration) -> AgentModelGroup? {
        value.groups.first { $0.members.contains(member) }
    }

    static func normalized(_ source: ModelGroupsConfiguration) -> ModelGroupsConfiguration {
        var result = source
        var seenIDs = Set<String>()
        var seenMembers = Set<ModelGroupMember>()
        result.groups = source.groups.compactMap { original in
            var group = original
            if group.id.isEmpty || !seenIDs.insert(group.id).inserted { group.id = UUID().uuidString; seenIDs.insert(group.id) }
            group.name = String(group.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            if group.name.isEmpty { return nil }
            group.members = group.members.filter { seenMembers.insert($0).inserted }
            return group
        }
        let valid = Set(result.groups.map(\.id))
        if let id = result.defaults.primary, !valid.contains(id) { result.defaults.primary = nil }
        if let id = result.defaults.secondary, !valid.contains(id) { result.defaults.secondary = nil }
        if let id = result.defaults.voiceInput, !valid.contains(id) { result.defaults.voiceInput = nil }
        if let id = result.defaults.voiceOutput, !valid.contains(id) { result.defaults.voiceOutput = nil }
        if let id = result.defaults.imageInput, !valid.contains(id) { result.defaults.imageInput = nil }
        return result
    }
}
