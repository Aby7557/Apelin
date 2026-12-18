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
            sections.append(FormSection("apiProtocol", rows: [protocolRow]))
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

    private var protocolRow: FormRow {
        .value(
            "protocol.toggle", title: AgentSignInField.apiProtocol.title, detail: abyssResponsesProtocolTitle,
            style: .value1, accessory: .disclosureIndicator,
            onSelect: { [weak self] in self?.showAPIProtocolPicker() },
        )
    }

    private func showAPIProtocolPicker() {
        guard !isSubmitting else { return }
        let picker = UIAlertController(title: AgentSignInField.apiProtocol.title, message: nil, preferredStyle: .actionSheet)
        picker.addAction(UIAlertAction(title: String(localized: "Chat Completions"), style: .default) { [weak self] _ in
            self?.selectAPIProtocol(.chatCompletions)
        })
        picker.addAction(UIAlertAction(title: String(localized: "Responses") + " API", style: .default) { [weak self] _ in
            self?.selectAPIProtocol(.responses)
        })
        picker.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel))
        if let popover = picker.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(picker, animated: true)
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
