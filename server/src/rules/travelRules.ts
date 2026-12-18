// Who may travel where, mirroring client/core/rules/travel_rules.gd (same messages).

import { isBuilt } from "../content/definitions.js";
import type { ContentDb } from "../content/contentDb.js";
import { levelFor } from "./progressionRules.js";

/** Why travel to `locationId` is not allowed, or "" if it is. */
export function refusalReason(content: ContentDb, locationId: string, totalXp: number, skipLevelCheck = false): string {
  const location = content.locations.get(locationId);
  if (!location) return "That place doesn't exist.";
  if (!isBuilt(location)) return `${location.displayName} isn't open yet.`;
  if (!skipLevelCheck && levelFor(totalXp, content.settings) < location.unlockLevel) {
    return `Reach level ${location.unlockLevel} to travel to ${location.displayName}.`;
  }
  return "";
}
