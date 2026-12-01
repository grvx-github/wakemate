import Foundation

public enum MotivationalMessages {
    /// Warm, never guilt-based. Missing a day is not mentioned.
    public static func afterAlarm(streak: Int) -> String {
        switch streak {
        case 0, 1: return "Good start. Your brain is warmed up."
        case 2...4: return "\(streak) mornings in a row. Nice rhythm."
        case 5...13: return "\(streak) days running. This is becoming a habit."
        default: return "\(streak) days. That's real consistency."
        }
    }
}

public enum ThemeGlossary {
    public static func displayName(_ theme: String) -> String {
        var out = ""
        for ch in theme {
            if ch.isUppercase, !out.isEmpty { out.append(" ") }
            out.append(out.isEmpty ? Character(ch.uppercased()) : Character(ch.lowercased()))
        }
        return out
    }

    public static func explain(_ theme: String) -> String? {
        switch theme {
        case "fork": return "One piece attacks two or more enemy pieces at once, so the opponent can't save both."
        case "pin": return "A piece can't move without exposing a more valuable piece behind it."
        case "skewer": return "A valuable piece is forced to move and exposes a piece behind it."
        case "discoveredAttack": return "Moving one piece uncovers an attack from another."
        case "backRankMate": return "A rook or queen mates a king that is trapped behind its own pawns."
        case "mate", "mateIn1", "mateIn2", "mateIn3": return "Look for forcing checks that leave the king with no escape."
        case "hangingPiece": return "A piece is undefended and can simply be captured."
        case "trappedPiece": return "A piece has no safe squares, so it can be won."
        case "deflection": return "Force a defender away from the job it is doing."
        case "sacrifice": return "Give up material now for a bigger gain, often a mating attack."
        case "advantage": return "A strong move that leaves you clearly better."
        default: return nil
        }
    }
}
