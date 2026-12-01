import SwiftUI
import SwiftData

struct AlarmEditorView: View {
    let alarm: AlarmModel?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var env

    @State private var time = Date()
    @State private var label = ""
    @State private var days: Set<Int> = [2, 3, 4, 5, 6]
    @State private var puzzles = 3
    @State private var difficulty: MorningDifficulty = .balanced
    @State private var snoozeMinutes = 5
    @State private var maxSnoozes = 3
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden()
                    TextField("Label (optional)", text: $label)
                }
                Section("Repeat") { DayChips(selection: $days) }
                Section("Puzzles") {
                    Stepper("Puzzles to solve: \(puzzles)", value: $puzzles, in: 1...10)
                    Picker("Morning difficulty", selection: $difficulty) {
                        Text("Gentle").tag(MorningDifficulty.gentle)
                        Text("Balanced").tag(MorningDifficulty.balanced)
                        Text("Sharp").tag(MorningDifficulty.sharp)
                    }
                    Text("Gentle starts easier, so it stays manageable when you're tired.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Snooze") {
                    Stepper("Snooze: \(snoozeMinutes) min", value: $snoozeMinutes, in: 1...15)
                    Stepper("Max snoozes: \(maxSnoozes)", value: $maxSnoozes, in: 0...5)
                }
                if let alarm {
                    Section {
                        Button("Delete alarm", role: .destructive) {
                            Task { try? await env.scheduler.cancel(alarm.id) }
                            context.delete(alarm); try? context.save(); dismiss()
                        }
                    }
                }
            }
            .navigationTitle(alarm == nil ? "New alarm" : "Edit alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let a = alarm else { time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now; return }
        time = Calendar.current.date(bySettingHour: a.hour, minute: a.minute, second: 0, of: .now) ?? .now
        label = a.label; days = Set(a.weekdayNumbers); puzzles = a.puzzleCount; difficulty = a.morningDifficulty
        snoozeMinutes = Int(a.snoozeSeconds / 60); maxSnoozes = a.maxSnoozes
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let a = alarm ?? AlarmModel()
        a.hour = c.hour ?? 7; a.minute = c.minute ?? 0; a.label = label
        a.weekdayNumbers = days.sorted(); a.puzzleCount = puzzles; a.morningDifficulty = difficulty
        a.snoozeSeconds = Double(snoozeMinutes * 60); a.maxSnoozes = maxSnoozes; a.isEnabled = true
        if alarm == nil { context.insert(a) }
        try? context.save()
        Task {
            _ = try? await env.scheduler.requestAuthorization()
            await env.sync(a)
        }
        dismiss()
    }
}

struct DayChips: View {
    @Binding var selection: Set<Int>
    var body: some View {
        let letters = Calendar.current.veryShortWeekdaySymbols
        let names = Calendar.current.weekdaySymbols
        HStack(spacing: 6) {
            ForEach(1...7, id: \.self) { d in
                let on = selection.contains(d)
                Button { if on { selection.remove(d) } else { selection.insert(d) } } label: {
                    Text(letters[d - 1]).font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(on ? WM.sunrise : Color.secondary.opacity(0.15), in: Circle())
                        .foregroundStyle(on ? .white : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(names[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
