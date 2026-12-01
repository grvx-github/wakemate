import SwiftUI
import SwiftData

struct HistoryView: View {
    @Query(sort: \AttemptRecord.date, order: .reverse) private var attempts: [AttemptRecord]

    private var grouped: [(day: Date, items: [AttemptRecord])] {
        let g = Dictionary(grouping: attempts) { Calendar.current.startOfDay(for: $0.date) }
        return g.keys.sorted(by: >).map { ($0, g[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if attempts.isEmpty {
                    ContentUnavailableView("No puzzles yet", systemImage: "puzzlepiece", description: Text("Solved puzzles show up here so you can review them later."))
                } else {
                    List {
                        ForEach(grouped, id: \.day) { section in
                            Section(section.day.formatted(date: .abbreviated, time: .omitted)) {
                                ForEach(section.items) { a in
                                    NavigationLink { PuzzleReviewView(puzzleID: a.puzzleID, themes: a.themes) } label: { row(a) }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("History")
        }
    }

    private func row(_ a: AttemptRecord) -> some View {
        HStack {
            Image(systemName: a.solved ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(a.solved ? .green : WM.coral)
            VStack(alignment: .leading) {
                Text(a.themes.first.map(ThemeGlossary.displayName) ?? "Puzzle").font(.headline)
                Text("Rated \(Int(a.puzzleRating)) · \(Int(a.seconds)) s · \(a.wrongMoves) mistake\(a.wrongMoves == 1 ? "" : "s")\(a.hintsUsed > 0 ? " · hint" : "")")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            let d = a.ratingAfter - a.ratingBefore
            Text("\(d >= 0 ? "+" : "")\(Int(d))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Step through a puzzle's solution after the fact. Kept out of the alarm flow on purpose.
struct PuzzleReviewView: View {
    let puzzleID: String
    let themes: [String]
    @Environment(AppEnvironment.self) private var env
    @AppStorage("boardTheme") private var themeName = "sunrise"
    @State private var puzzle: Puzzle?
    @State private var frames: [String] = []
    @State private var step = 1
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let puzzle, frames.count > 1 {
                    BoardView(fen: frames[step], theme: .named(themeName), interactive: false,
                              whiteAtBottom: frames[1].split(separator: " ").dropFirst().first == "w") { _ in }
                        .padding(.horizontal, 12)
                    Text(stepLabel(puzzle)).font(.system(.headline, design: .rounded))
                    HStack {
                        Button("Back") { step = max(1, step - 1) }.buttonStyle(WMSecondaryButton()).disabled(step <= 1)
                        Button("Next") { step = min(frames.count - 1, step + 1) }.buttonStyle(WMSecondaryButton()).disabled(step >= frames.count - 1)
                    }
                    ForEach(themes + puzzle.themes.filter { !themes.contains($0) }, id: \.self) { t in
                        if let text = ThemeGlossary.explain(t) {
                            WMCard { VStack(alignment: .leading, spacing: 4) {
                                Text(ThemeGlossary.displayName(t)).font(.headline); Text(text).font(.subheadline).opacity(0.75)
                            }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(WM.ink) }
                        }
                    }
                    Text("Source: \(puzzle.source) (\(puzzle.license))").font(.caption2).foregroundStyle(.secondary)
                } else if loaded {
                    Text("This puzzle isn't in your installed puzzle pack, so it can't be replayed.")
                        .multilineTextAlignment(.center).padding()
                } else { ProgressView() }
            }.padding(.vertical)
        }
        .background(WM.background)
        .navigationTitle("Review").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func stepLabel(_ p: Puzzle) -> String {
        step == 1 ? "Puzzle start" : "Move \(step - 1) of \(p.moves.count - 1): \(p.moves[step - 1])"
    }

    private func load() async {
        defer { loaded = true }
        guard let p = await env.puzzles.puzzle(id: puzzleID), var pos = ChessKitPosition(fen: p.fen) else { return }
        var out = [pos.fen]
        for m in p.moves { pos = pos.playing(m); out.append(pos.fen) }
        puzzle = p; frames = out
    }
}
