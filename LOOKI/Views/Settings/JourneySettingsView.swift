import SwiftUI

struct JourneySettingsView: View {
    @EnvironmentObject private var store: JourneyStore
    let journeyID: UUID
    @State private var name = ""
    @State private var template = JourneyTemplate.custom
    @State private var reminder = ReminderSettings.standard
    @State private var overlay = OverlaySettings.standard
    @State private var showDeleteConfirmation = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let journey = store.journey(with: journeyID) {
                Form {
                    Section("Journey") {
                        TextField("Name", text: $name)
                        LabeledContent("Type", value: journey.kind.rawValue)
                        Picker("Template", selection: $template) {
                            ForEach(JourneyTemplate.allCases) { template in
                                Text(template.rawValue).tag(template)
                            }
                        }
                        LabeledContent("Aspect Ratio", value: journey.aspectRatio.rawValue)
                        LabeledContent("Created", value: journey.createdAt.formatted(date: .abbreviated, time: .omitted))
                    }

                    Section("Guide") {
                        Picker("Guide", selection: $overlay.type) {
                            ForEach(OverlayGuideType.allCases) { type in
                                Text(type.rawValue).tag(type)
                            }
                        }
                        Slider(value: $overlay.opacity, in: 0.15...1) {
                            Text("Brightness")
                        }
                        Slider(value: $overlay.size.width, in: 0.2...0.95) {
                            Text("Width")
                        }
                        Slider(value: $overlay.size.height, in: 0.2...0.95) {
                            Text("Height")
                        }
                        Slider(value: $overlay.rotation, in: -45...45) {
                            Text("Turn")
                        }
                    }

                    Section("Reminders") {
                        Toggle("Enabled", isOn: $reminder.isEnabled)
                        Picker("Repeat", selection: $reminder.cadence) {
                            ForEach(ReminderCadence.allCases) { cadence in
                                Text(cadence.rawValue).tag(cadence)
                            }
                        }
                        DatePicker(
                            "Time",
                            selection: Binding(
                                get: { dateFromReminder(reminder) },
                                set: { date in
                                    let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                                    reminder.hour = components.hour ?? 9
                                    reminder.minute = components.minute ?? 0
                                }
                            ),
                            displayedComponents: .hourAndMinute
                        )

                        if reminder.cadence == .customDays {
                            WeekdayPicker(selectedWeekdays: $reminder.customWeekdays)
                        }
                    }

                    Section {
                        Button("Save Settings") {
                            try? store.updateJourney(name: name, template: template, for: journeyID)
                            try? store.updateOverlay(overlay, for: journeyID)
                            try? store.updateReminder(reminder, for: journeyID)
                            dismiss()
                        }
                        Button("Delete Journey", role: .destructive) {
                            showDeleteConfirmation = true
                        }
                    }
                }
                .navigationTitle("Settings")
                .onAppear {
                    name = journey.name
                    template = journey.template
                    reminder = journey.reminderSettings
                    overlay = journey.overlaySettings
                }
                .confirmationDialog("Delete this Journey?", isPresented: $showDeleteConfirmation) {
                    Button("Delete Journey", role: .destructive) {
                        try? store.deleteJourney(journeyID)
                        dismiss()
                    }
                } message: {
                    Text("This removes the Journey and its local captures.")
                }
            } else {
                if #available(iOS 17.0, *) {
                    ContentUnavailableView("Journey not found", systemImage: "gearshape")
                } else {
                    // Fallback on earlier versions
                }
            }
        }
    }

    private func dateFromReminder(_ settings: ReminderSettings) -> Date {
        var components = DateComponents()
        components.hour = settings.hour
        components.minute = settings.minute
        return Calendar.current.date(from: components) ?? Date()
    }
}

private struct WeekdayPicker: View {
    @Binding var selectedWeekdays: Set<Int>
    private let days = [
        (1, "Sun"), (2, "Mon"), (3, "Tue"), (4, "Wed"),
        (5, "Thu"), (6, "Fri"), (7, "Sat")
    ]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(days, id: \.0) { day in
                Button {
                    if selectedWeekdays.contains(day.0) {
                        selectedWeekdays.remove(day.0)
                    } else {
                        selectedWeekdays.insert(day.0)
                    }
                } label: {
                    Text(day.1)
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(selectedWeekdays.contains(day.0) ? Color.black : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(selectedWeekdays.contains(day.0) ? .white : .primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
