// The one ContentDb the running server uses (loaded once at start).

import { ContentDb } from "./contentDb.js";

export const content = new ContentDb();

if (content.errors.length > 0) {
  console.error(`Game data has ${content.errors.length} problem(s):\n  ${content.errors.join("\n  ")}`);
}
