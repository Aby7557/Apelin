import ApelinProtocol
import UIKit

final class ModelGroupEditorController: FormTableController {
    var onSave: ((AgentModelGroup) -> Void)?
    private var group: AgentModelGroup
    private var accounts: [AgentAccount] = []
    private var loading = true
    private var loadTask: Task<Void, Never>?

    init(group: AgentModelGroup) {
        self.group = group
        super.init()
        title = group.name
    }

    deinit { loadTask?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = .text("保存") { [weak self] in self?.save() }
        navigationItem.leftBarButtonItem = .icon(systemName: "character.cursor.ibeam", label: "重命名分组") { [weak self] in self?.rename() }
        updateRows()
        loadTask = Task { [weak self] in
            do {
                let listed = try await AccountCatalogCache.shared.accounts()
                guard !Task.isCancelled, let self else { return }
                accounts = EnabledModels.accounts(from: listed)
                loading = false
                updateRows()
            } catch {
                guard let self else { return }
                loading = false
                apply([FormSection("status", rows: [.value("error", title: "模型列表加载失败", detail: error.localizedDescription, style: .stacked, detailColor: .secondaryLabel)])])
            }
        }
    }

    private func updateRows() {
        guard !loading else {
            apply([FormSection("status", rows: [.waiting(text: "正在读取已启用模型…")])])
            return
        }
        var sections: [FormSection] = [FormSection("capabilities", header: "能力", rows: [
            .toggle("imageInput", title: "支持图像输入", isOn: group.imageInput) { [weak self] in self?.group.imageInput = $0 },
            .toggle("filesInput", title: "支持文件输入", isOn: group.filesInput) { [weak self] in self?.group.filesInput = $0 },
        ])]
        let modelSections = accounts.compactMap { account -> FormSection? in
            let models = account.models ?? []
            guard !models.isEmpty else { return nil }
            return FormSection("provider.\(account.provider.rawValue)", header: account.customName ?? account.account ?? account.provider.displayName, rows: models.map { model in
                let member = ModelGroupMember(provider: account.provider, model: model)
                return .checkmark(member.id, title: model, selected: group.members.contains(member)) { [weak self] in
                    guard let self else { return }
                    if let index = group.members.firstIndex(of: member) {
                        group.members.remove(at: index)
                    } else {
                        group.members.append(member)
                    }
                    updateRows()
                }
            })
        }
        sections += modelSections
        if modelSections.isEmpty {
            sections.append(FormSection("empty", rows: [.value("noModels", title: "没有已启用的模型", detail: "请先在模型服务商中登录并启用模型。", style: .stacked, detailColor: .secondaryLabel)]))
        }
        apply(sections)
    }

    private func rename() {
        let alert = UIAlertController(title: "重命名分组", message: nil, preferredStyle: .alert)
        alert.addTextField { [group] in
            $0.placeholder = "分组名称"
            $0.text = group.name
            $0.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            let name = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            self.group.name = String(name.prefix(60))
            self.title = self.group.name
        })
        present(alert, animated: true)
    }

    private func save() {
        group.members = Array(Set(group.members))
        onSave?(group)
        navigationController?.popViewController(animated: true)
    }
}
