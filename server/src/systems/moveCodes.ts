// Codes for playing your online character on another device. The game asks for one while you're
// playing (`move_code`); the other device trades it for the guest key in a `move` room, and from
// then on plays as the same character. Codes live in memory only, work once and expire soon.
//
// 31^8 (over 800 billion) codes and ten minutes to guess one: trying them out is hopeless.

import { randomInt } from "node:crypto";

export const MOVE_CODE_MINUTES = 10;
/** No 0/O, 1/I/L: easy to read from one screen and type on another. */
const LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const LENGTH = 8;

export interface MovedCharacter {
  guestKey: string;
  name: string;
  /** Where they were, so the other device starts there. */
  location: string;
}

export class MoveCodes {
  private readonly codes = new Map<string, MovedCharacter & { until: number }>();

  /** A new code for this character, like "ABCD-2345"; an earlier one stops working. */
  create(character: MovedCharacter, now = Date.now()): string {
    for (const [code, c] of this.codes) if (c.until <= now || c.guestKey === character.guestKey) this.codes.delete(code);
    let code: string;
    do code = Array.from({ length: LENGTH }, () => LETTERS[randomInt(LETTERS.length)]).join("");
    while (this.codes.has(code));
    this.codes.set(code, { ...character, until: now + MOVE_CODE_MINUTES * 60_000 });
    return `${code.slice(0, 4)}-${code.slice(4)}`;
  }

  /** The character behind a code, once; null if it's wrong, used or too old. Case, spaces and the
   *  dash don't matter. */
  redeem(typed: unknown, now = Date.now()): MovedCharacter | null {
    if (typeof typed !== "string" || typed.length > 40) return null;
    const code = typed.toUpperCase().replace(/[^A-Z0-9]/g, "");
    const found = this.codes.get(code);
    if (!found) return null;
    this.codes.delete(code);
    return found.until > now ? { guestKey: found.guestKey, name: found.name, location: found.location } : null;
  }
}

/** The codes of this server (shared by all rooms). */
export const moveCodes = new MoveCodes();
