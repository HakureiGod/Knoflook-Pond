// Buying and wearing clothes, mirroring client/core/rules/cosmetic_rules.gd (same messages; checked
// by the shared rule vectors).

import { COSMETIC_SLOTS, type Appearance, type CosmeticItem } from "../content/definitions.js";

/** Why this item can't be bought, or "" if it can. */
export function buyRefusal(item: CosmeticItem | undefined, money: number, owned: readonly string[]): string {
  if (!item) return "That item isn't sold here.";
  if (owned.includes(item.id)) return "You already own that.";
  if (item.starter || item.reward) return "That item isn't sold here.";
  if (money < item.price) return `You need ${item.price - money} more coins.`;
  return "";
}

/** True if everything this appearance wears is owned ("" = nothing, always fine). */
export function wearsOnlyOwned(appearance: Appearance, owned: readonly string[]): boolean {
  return COSMETIC_SLOTS.every((slot) => appearance[slot] === "" || owned.includes(appearance[slot]));
}
