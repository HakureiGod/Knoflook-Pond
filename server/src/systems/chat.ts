// Room chat: checks each message (length, rate, blocked words) before everyone in the room sees it.

import { containsBlockedText } from "../players/names.js";

export const MAX_CHAT_LENGTH = 120;
/** At least this long between two messages from one player... */
export const MIN_CHAT_GAP_MS = 1000;
/** ...and at most this many within the window below. */
export const MAX_CHATS_PER_WINDOW = 5;
export const CHAT_WINDOW_MS = 10_000;

export type ChatCheck = { ok: true; text: string } | { ok: false; reason: string };

/** Recent message times per player, for the rate limit. */
export class ChatLimiter {
  private sent = new Map<string, number[]>();

  /** Checks a message and, if it may be sent, records it. */
  check(playerId: string, raw: unknown, now: number): ChatCheck {
    // Tidy: no control characters, single spaces, no spaces at the ends.
    // eslint-disable-next-line no-control-regex
    const text = String(raw ?? "").replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim();
    if (text.length === 0) return { ok: false, reason: "" };
    if (text.length > MAX_CHAT_LENGTH) return { ok: false, reason: `Messages are at most ${MAX_CHAT_LENGTH} characters.` };
    const recent = (this.sent.get(playerId) ?? []).filter((t) => now - t < CHAT_WINDOW_MS);
    if (recent.length > 0 && now - recent[recent.length - 1] < MIN_CHAT_GAP_MS) return { ok: false, reason: "Slow down a little." };
    if (recent.length >= MAX_CHATS_PER_WINDOW) return { ok: false, reason: "Slow down a little." };
    if (containsBlockedText(text)) return { ok: false, reason: "That message can't be sent." };
    recent.push(now);
    this.sent.set(playerId, recent);
    return { ok: true, text };
  }

  forget(playerId: string): void {
    this.sent.delete(playerId);
  }
}
