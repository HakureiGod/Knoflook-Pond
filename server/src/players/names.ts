// Player name rules: 3 to 16 characters of letters, numbers and spaces, and no slurs.
// The blocked list lives in blockedWords.ts; extend it there.

import { BLOCKED_ANYWHERE, BLOCKED_WORDS } from "./blockedWords.js";

export type NameCheck = { ok: true; name: string } | { ok: false; reason: string };

const LEET: Record<string, string> = { "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "9": "g" };

export function checkName(raw: unknown): NameCheck {
  const name = String(raw ?? "").trim().replace(/\s+/g, " ");
  if (name.length < 3 || name.length > 16) return { ok: false, reason: "Names are 3 to 16 characters long." };
  if (!/^[A-Za-z0-9 ]+$/.test(name)) return { ok: false, reason: "Names may only use letters, numbers and spaces." };
  if (containsBlocked(name)) return { ok: false, reason: "Please pick a different name." };
  return { ok: true, name };
}

/** For chat: checks word by word, so a blocked word can't be "found" across two innocent words
 *  ("which ink"). Letters typed with spaces between them ("r e t a r d") are joined first. */
export function containsBlockedText(text: string): boolean {
  const plain = text.toLowerCase().replace(/[0-9]/g, (d) => LEET[d] ?? d);
  const words = plain.split(/[^a-z]+/).filter((w) => w.length > 0);
  const joined: string[] = [];
  let run = "";
  for (const word of words) {
    if (word.length === 1) {
      run += word;
      continue;
    }
    if (run) joined.push(run);
    run = "";
    joined.push(word);
  }
  if (run) joined.push(run);
  return joined.some((word) => BLOCKED_ANYWHERE.some((b) => word.includes(b)) || BLOCKED_WORDS.includes(word));
}

/** Looks through look-alike digits and spaces ("N 1 c e" reads as "nice"). */
export function containsBlocked(name: string): boolean {
  const plain = name.toLowerCase().replace(/[0-9]/g, (d) => LEET[d] ?? d);
  const squashed = plain.replace(/ /g, "");
  if (BLOCKED_ANYWHERE.some((word) => squashed.includes(word))) return true;
  // Short words only count as whole words, so "Spicy Carp" is fine.
  const words = plain.split(" ");
  return BLOCKED_WORDS.some((word) => words.includes(word) || squashed === word);
}
