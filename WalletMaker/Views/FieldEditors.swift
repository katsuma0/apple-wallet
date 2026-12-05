import SwiftUI
import PassCore

struct FieldListEditor: View {
    let title: String
    let hint: String
    let allowsAlignment: Bool
    let multiline: Bool
    @Binding var fields: [PassField]

    var body: some View {
        List {
            Section {
                ForEach($fields) { $field in
                    NavigationLink {
                        FieldEditor(field: $field, allowsAlignment: allowsAlignment, multiline: multiline)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(field.label.isEmpty ? "No label" : field.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(field.displayValue.isEmpty ? "Empty" : field.displayValue)
                                .lineLimit(2)
                        }
                    }
                }
                .onDelete { fields.remove(atOffsets: $0) }
                .onMove { fields.move(fromOffsets: $0, toOffset: $1) }

                Button {
                    fields.append(PassField())
                } label: {
                    Label("Add Field", systemImage: "plus")
                }
            } footer: {
                Text(hint)
            }
        }
        .navigationTitle("\(title) Fields")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }
}

struct FieldEditor: View {
    @AppStorage("showAdvanced") private var showAdvanced = false
    @Binding var field: PassField
    let allowsAlignment: Bool
    let multiline: Bool

    var body: some View {
        Form {
            Section("Label") {
                TextField("Small text above the value", text: $field.label)
            }

            Section("Value") {
                if showAdvanced || field.kind != .text {
                    Picker("Type", selection: $field.kind) {
                        ForEach(FieldKind.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                switch field.kind {
                case .text:
                    if multiline {
                        TextField("Value", text: $field.value, axis: .vertical).lineLimit(2...12)
                    } else {
                        TextField("Value", text: $field.value)
                    }
                case .date:
                    DatePicker("Date", selection: $field.date, displayedComponents: field.showsTime ? [.date, .hourAndMinute] : [.date])
                    Toggle("Include time", isOn: $field.showsTime)
                case .number:
                    TextField("Number", text: $field.value).keyboardType(.numbersAndPunctuation)
                case .currency:
                    TextField("Amount", text: $field.value).keyboardType(.numbersAndPunctuation)
                    LabeledContent("Currency") {
                        TextField("USD", text: $field.currencyCode)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }
                }
            }

            if allowsAlignment && showAdvanced {
                Section("Alignment") {
                    Picker("Alignment", selection: $field.alignment) {
                        ForEach(FieldAlignment.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            if showAdvanced {
                Section {
                    TextField("Gate changed to %@", text: $field.changeMessage)
                } header: {
                    Text("Change Notification")
                } footer: {
                    Text("Only matters if you update the pass later. Wallet shows this on the lock screen, swapping %@ for the new value.")
                }
            }
        }
        .navigationTitle("Field")
        .navigationBarTitleDisplayMode(.inline)
    }
}
