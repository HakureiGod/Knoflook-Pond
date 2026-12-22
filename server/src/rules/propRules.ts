// Buying and placing props: the same as the game's PropRules (client/core/rules/prop_rules.gd),
// checked by the shared rule vectors. "" means yes, otherwise the reason for no.
import type { PropItem } from "../content/definitions.js";

export const MAX_PLACED = 3;
export const REACH = 3;
export const SPACING = 1.2;

export function propBuyRefusal(item: PropItem | undefined, money: number, owned: readonly string[]): string {
  if (!item || item.reward) return "That isn't for sale.";
  if (owned.includes(item.id)) return "You already have one.";
  if (money < item.price) return `You need ${item.price} coins.`;
  return "";
}

export function placeRefusal(propId: string, owned: readonly string[], mineOut: readonly string[], distance: number, nearest: number): string {
  if (!owned.includes(propId)) return "You don't have that.";
  if (mineOut.includes(propId)) return "That's already out.";
  if (mineOut.length >= MAX_PLACED) return `You can have ${MAX_PLACED} props out at once.`;
  if (distance > REACH) return "That's too far away.";
  if (nearest < SPACING) return "Too close to another prop.";
  return "";
}
