import ApelinProtocol
import UIKit

final class ModelGroupsController: FormTableController {
    private var configuration = ModelGroupsStore.load()
    private var loader: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "模型分组"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = .icon(systemName: "plus", label: "添加模型分组") { [weak self] in self?.addGroup() }
        updateRows()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        configuration = ModelGroupsStore.load()
        updateRows()
    }

    private func updateRows() {
        let groupRows = configuration.groups.map { group in
            FormRow.value(
                "group.\(group.id)", title: group.name,
                detail: "\(group.members.count) 个模型" + (configuration.defaults.primary == group.id ? " · 主模型" : ""),
                style: .subtitle, accessory: .disclosureIndicator,
                menu: { [weak self] in
                    UIMenu(children: [
                        UIAction(title: "编辑", image: UIImage(systemName: "pencil")) { [weak self] _ in self?.edit(group) },
                        UIAction(title: "删除", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.delete(group) },
                    ])
                },
                onSelect: { [weak self] in self?.edit(group) },
            )
        }
        let defaults = [
            defaultRow("primary", "默认主模型", value: configuration.defaults.primary) { $0.defaults.primary = $1 },
            defaultRow("secondary", "默认副模型", value: configuration.defaults.secondary) { $0.defaults.secondary = $1 },
            defaultRow("voiceInput", "语音输入", value: configuration.defaults.voiceInput) { $0.defaults.voiceInput = $1 },
            defaultRow("voiceOutput", "语音输出", value: configuration.defaults.voiceOutput) { $0.defaults.voiceOutput = $1 },
            defaultRow("imageInput", "图像输入", value: configuration.defaults.imageInput) { $0.defaults.imageInput = $1 },
        ]
        apply([
            FormSection("groups", header: "分组", rows: groupRows.isEmpty ? [.value("empty", title: "暂无分组", style: .plain, textColor: .secondaryLabel)] : groupRows),
            FormSection("defaults", header: "默认设置", footer: "主模型和副模型用于聊天任务。语音与图像默认分组用于为相关输入、输出选择可用模型。", rows: defaults),
        ])
    }

    private func defaultRow(
        _ id: String, _ title: String, value: String?,
        set: @escaping (inout ModelGroupsConfiguration, String?) -> Void,
    ) -> FormRow {
        .value(
            "default.\(id)", title: title, detail: configuration.groups.first { $0.id == value }?.name ?? "无",
            style: .value1, accessory: .disclosureIndicator,
            onSelect: { [weak self] in self?.chooseDefault(id, title: title, set: set) },
        )
    }

    private func chooseDefault(_ key: String, title: String, set: @escaping (inout ModelGroupsConfiguration, String?) -> Void) {
        let sheet = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "无", style: .default) { [weak self] _ in self?.setDefault(nil, set: set) })
        for group in configuration.groups {
            sheet.addAction(UIAlertAction(title: group.name, style: .default) { [weak self] _ in self?.setDefault(group.id, set: set) })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }

    private func setDefault(_ id: String?, set: (inout ModelGroupsConfiguration, String?) -> Void) {
        set(&configuration, id)
        ModelGroupsStore.save(configuration)
        updateRows()
    }

    private func addGroup() {
        presentTextInput(title: "新建分组", message: "为这组模型设置名称。", placeholder: "分组名称", doneTitle: "继续") { [weak self] value in
            guard let self else { return }
            let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            let group = AgentModelGroup(name: name)
            configuration.groups.append(group)
            ModelGroupsStore.save(configuration)
            updateRows()
            edit(group)
        }
    }

    private func edit(_ group: AgentModelGroup) {
        let page = ModelGroupEditorController(group: group)
        page.onSave = { [weak self] edited in
            guard let self, let index = configuration.groups.firstIndex(where: { $0.id == edited.id }) else { return }
            configuration.groups[index] = edited
            ModelGroupsStore.save(configuration)
            updateRows()
        }
        navigationController?.pushViewController(page, animated: true)
    }

    private func delete(_ group: AgentModelGroup) {
        configuration.groups.removeAll { $0.id == group.id }
        if configuration.defaults.primary == group.id { configuration.defaults.primary = nil }
        if configuration.defaults.secondary == group.id { configuration.defaults.secondary = nil }
        if configuration.defaults.voiceInput == group.id { configuration.defaults.voiceInput = nil }
        if configuration.defaults.voiceOutput == group.id { configuration.defaults.voiceOutput = nil }
        if configuration.defaults.imageInput == group.id { configuration.defaults.imageInput = nil }
        ModelGroupsStore.save(configuration)
        updateRows()
    }
}
