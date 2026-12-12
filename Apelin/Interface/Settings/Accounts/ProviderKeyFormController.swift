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
    private let abyssResponsesHasProtocol: Bool
    private var abyssResponsesProtocol = AbyssResponsesAPIProtocol.chatCompletions
    private let abyssResponsesProtocolButton = UIButton(type: .system)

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
            let field = UITextField.formField(
                placeholder: key.placeholder ?? (key.required ? key.field.title : String(localized: "\(key.field.title) (Optional)")),
                accessibilityLabel: key.field.title, text: initialValues[key.field.rawValue] ?? key.defaultValue,
                secure: key.secure, keyboard: key.field == .baseURL ? .URL : .asciiCapable,
                contentType: key.field == .baseURL ? .URL : nil, returnKey: index == keys.count - 1 ? .go : .next,
                onChange: { [weak self] in self?.updateSubmit() }, onReturn: { [weak self] in self?.advance(from: index) },
            )
            fields[key.field] = field
            return FormSection("field.\(key.field.rawValue)", header: key.field.title, rows: [
                .view("field.\(key.field.rawValue)", cell: .formField(field)) { [weak field] in field?.becomeFirstResponder() },
            ])
        }
        if abyssResponsesHasProtocol {
            abyssResponsesUpdateProtocolMenu()
            sections.append(FormSection("apiProtocol", header: AgentSignInField.apiProtocol.title, rows: [
                .view("apiProtocol", cell: .formField(abyssResponsesProtocolButton)),
            ]))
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
        updateSubmit()
        apply(sections, animatingDifferences: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !isSubmitting, let first = keys.first {
            fields[first.field]?.becomeFirstResponder()
        }
    }

    private func abyssResponsesUpdateProtocolMenu() {
        let title: (AbyssResponsesAPIProtocol) -> String = { $0 == .responses ? "Responses" : "Chat Completions" }
        abyssResponsesProtocolButton.setTitle(title(abyssResponsesProtocol), for: .normal)
        abyssResponsesProtocolButton.accessibilityLabel = AgentSignInField.apiProtocol.title
        abyssResponsesProtocolButton.accessibilityValue = title(abyssResponsesProtocol)
        abyssResponsesProtocolButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
        abyssResponsesProtocolButton.titleLabel?.adjustsFontForContentSizeCategory = true
        abyssResponsesProtocolButton.titleLabel?.numberOfLines = 0
        abyssResponsesProtocolButton.showsMenuAsPrimaryAction = true
        abyssResponsesProtocolButton.menu = UIMenu(children: AbyssResponsesAPIProtocol.allCases.map { option in
            UIAction(title: title(option), state: option == abyssResponsesProtocol ? .on : .off) { [weak self] _ in
                guard let self, !isSubmitting else { return }
                abyssResponsesProtocol = option
                abyssResponsesUpdateProtocolMenu()
            }
        })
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
