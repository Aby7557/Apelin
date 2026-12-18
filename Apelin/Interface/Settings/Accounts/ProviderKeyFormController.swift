import ApelinProtocol
import Then
import UIKit

final class ProviderKeyFormController: FormTableController {
    var onSubmit: (([AgentSignInField: String]) -> Void)?
    var onSwitchMethod: ((AgentSignInMethod) -> Void)?
    @objc dynamic var isSubmitting = false {
        didSet {
            if isViewLoaded {
                updateSubmit()
            }
        }
    }

    private let keys: [SignInProgress.KeyField]
    private let alternatives: [AgentSignInMethod]
    private let initialValues: [String: String]
    private var fields: [AgentSignInField: UITextField] = [:]
    private var formSections: [FormSection] = []
    private let abyssResponsesHasProtocol: Bool
    private var abyssResponsesProtocol = AbyssResponsesAPIProtocol.chatCompletions
    private let abyssResponsesProtocolButton = UIButton(configuration: .plain()).then {
        $0.configuration?.buttonSize = .medium
        $0.configuration?.image = UIImage(systemName: "chevron.up.chevron.down")
        $0.configuration?.imagePlacement = .trailing
        $0.configuration?.imagePadding = 4
        $0.configuration?.contentInsets = .zero
        $0.showsMenuAsPrimaryAction = true
        $0.setContentHuggingPriority(.required, for: .horizontal)
        $0.setContentCompressionResistancePriority(.required, for: .horizontal)
        $0.accessibilityLabel = String(localized: "API Protocol")
    }

    @objc dynamic lazy var submitItem = UIBarButtonItem.text(String(localized: "Fetch Models")) { [weak self] in self?.submit() }.then {
        $0.tintColor = .tintColor
        $0.accessibilityLabel = String(localized: "Fetch Models")
    }

    init(keys: [SignInProgress.KeyField], alternatives: [AgentSignInMethod], initialValues: [String: String] = [:]) {
        self.keys = keys.filter { $0.field != .defaultModel && $0.field != .apiProtocol }
        self.abyssResponsesHasProtocol = keys.contains { $0.field == .apiProtocol }
        self.abyssResponsesProtocol = AbyssResponsesAPIProtocol(rawValue: initialValues[AgentSignInField.apiProtocol.rawValue] ?? "") ?? .chatCompletions
        self.alternatives = alternatives
        self.initialValues = initialValues
        super.init()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.keyboardDismissMode = .interactive
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 52
        var sections: [FormSection] = keys.enumerated().map { index, key in
            let keyboard: UIKeyboardType = if key.field == .baseURL {
                .URL
            } else if key.field == .customName {
                .default
            } else {
                .asciiCapable
            }
            let field = UITextField.formField(
                placeholder: key.placeholder ?? (key.field == .customName ? String(localized: "Custom Name (Optional)") : (key.required ? key.field.title : String(localized: "\(key.field.title) (Optional)"))),
                accessibilityLabel: key.field.title, text: initialValues[key.field.rawValue] ?? key.defaultValue,
                secure: key.secure, keyboard: keyboard,
                contentType: key.field == .baseURL ? .URL : nil, returnKey: index == keys.count - 1 ? .go : .next,
                onChange: { [weak self] in self?.updateSubmit() }, onReturn: { [weak self] in self?.advance(from: index) },
            )
            fields[key.field] = field
            return FormSection("field.\(key.field.rawValue)", header: key.field.title, rows: [
                .view("field.\(key.field.rawValue)", cell: .formField(field)) { [weak field] in field?.becomeFirstResponder() },
            ])
        }
        if abyssResponsesHasProtocol {
            updateAPIProtocolButton()
            sections.append(FormSection("apiProtocol", header: AgentSignInField.apiProtocol.title, rows: [protocolRow]))
        }
        if !alternatives.isEmpty {
            sections.append(FormSection("methods", rows: alternatives.map { method in
                .action("method.\(method.rawValue)", title: method.switchTitle) { [weak self] in
                    if let self, !isSubmitting {
                        onSwitchMethod?(method)
                    }
                }
            }))
        }
        formSections = sections
        apply(formSections, animatingDifferences: false)
        updateSubmit()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !isSubmitting, let first = keys.first {
            fields[first.field]?.becomeFirstResponder()
        }
    }

    private var abyssResponsesProtocolTitle: String {
        abyssResponsesProtocol == .responses ? String(localized: "Responses") + " API" : String(localized: "Chat Completions")
    }

    private func updateAPIProtocolButton() {
        abyssResponsesProtocolButton.configuration?.title = abyssResponsesProtocolTitle
        abyssResponsesProtocolButton.menu = UIMenu(options: .singleSelection, children: [
            UIAction(title: String(localized: "Chat Completions"), state: abyssResponsesProtocol == .chatCompletions ? .on : .off) { [weak self] _ in
                self?.selectAPIProtocol(.chatCompletions)
            },
            UIAction(title: String(localized: "Responses") + " API", state: abyssResponsesProtocol == .responses ? .on : .off) { [weak self] _ in
                self?.selectAPIProtocol(.responses)
            },
        ])
        abyssResponsesProtocolButton.accessibilityValue = abyssResponsesProtocolTitle
    }

    private var protocolRow: FormRow {
        updateAPIProtocolButton()
        return .value(
            "protocol.toggle", title: AgentSignInField.apiProtocol.title, style: .plain,
            accessoryView: { [weak self] in self?.abyssResponsesProtocolButton ?? UIButton(type: .system) },
        )
    }

    private func selectAPIProtocol(_ value: AbyssResponsesAPIProtocol) {
        guard !isSubmitting, value != abyssResponsesProtocol else { return }
        abyssResponsesProtocol = value
        guard let section = formSections.firstIndex(where: { $0.id == "apiProtocol" }) else { return }
        formSections[section].rows = [protocolRow]
        apply(formSections, changedIDs: ["protocol.toggle"])
    }

    private var values: [AgentSignInField: String] {
        // Preserve saved defaultModel while editing key/endpoint fields.
        var result: [AgentSignInField: String] = [:]
        if abyssResponsesHasProtocol {
            result[.apiProtocol] = abyssResponsesProtocol.rawValue
        }
        if let defaultModel = initialValues[AgentSignInField.defaultModel.rawValue] {
            result[.defaultModel] = defaultModel
        }
        return result.merging(fields.mapValues { $0.text ?? "" }) { _, edited in edited }
    }

    @objc private dynamic var isReady: Bool {
        keys.allSatisfy { !$0.required || !(fields[$0.field]?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    @objc private dynamic func updateSubmit() {
        submitItem.isEnabled = isReady && !isSubmitting
        fields.values.forEach { $0.isEnabled = !isSubmitting }
        abyssResponsesProtocolButton.isEnabled = !isSubmitting
        if abyssResponsesHasProtocol, let section = formSections.firstIndex(where: { $0.id == "apiProtocol" }) {
            formSections[section].rows = [protocolRow]
            apply(formSections, changedIDs: ["protocol.toggle"])
        }
    }

    @objc private dynamic func advance(from index: Int) {
        if index + 1 < keys.count {
            fields[keys[index + 1].field]?.becomeFirstResponder()
        } else {
            submit()
        }
    }

    @objc private dynamic func submit() {
        guard isReady, !isSubmitting else { return }
        view.endEditing(true)
        onSubmit?(values)
    }
}
