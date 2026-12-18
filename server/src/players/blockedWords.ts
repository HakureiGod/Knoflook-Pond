// Words that may not appear in player names. Lower case, letters only.
// BLOCKED_ANYWHERE: blocked even inside other words (only for words that never occur innocently).
// BLOCKED_WORDS: short words, blocked only as a whole word (to avoid blocking e.g. "spicy").
// Add to these lists as needed; the filter is deliberately basic.

export const BLOCKED_ANYWHERE: string[] = ["nigg", "faggot", "retard", "tranny", "chink", "wetback", "kike"];

export const BLOCKED_WORDS: string[] = ["fag", "spic", "coon", "gook", "dyke", "nazi", "hitler"];
