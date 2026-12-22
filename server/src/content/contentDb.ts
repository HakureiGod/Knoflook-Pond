// Loads and validates the shared game data (client/data/*.json), like the game's ContentDB.
// By default it reads ../client/data next to this server folder; set KP_DATA_DIR to point elsewhere
// (for example when the server runs on the Raspberry Pi with a copy of the data).

import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import {
  type Achievement, type CharacterOptions, type ContestSettings, type CosmeticOptions, type FishDef, type GearOptions, type WeatherSettings, type FishingSettings, type LocationDef,
  isBuilt, parseAchievements, parseContests, parseProps, type PropItem, parseRequests, type RequestSettings, parseCharacterOptions, parseCosmeticOptions, parseGearOptions, parseWeatherSettings, parseFish, parseFishingSettings, parseLocation,
} from "./definitions.js";
import { type Layout, loadLayout } from "./layouts.js";

const DEFAULT_DATA_DIR = resolve(dirname(fileURLToPath(import.meta.url)), "../../../client/data");

export class ContentDb {
  readonly errors: string[] = [];
  readonly fish = new Map<string, FishDef>(); // in fish.json order
  readonly locations = new Map<string, LocationDef>();
  /** Layouts of the built locations (client/data/layouts/). */
  readonly layouts = new Map<string, Layout>();
  settings!: FishingSettings;
  characters!: CharacterOptions;
  cosmetics!: CosmeticOptions;
  gear!: GearOptions;
  props!: Map<string, PropItem>;
  weather!: WeatherSettings;
  requests!: RequestSettings;
  achievements: Achievement[] = [];
  contests!: ContestSettings;

  constructor(readonly dataDir: string = process.env.KP_DATA_DIR ?? DEFAULT_DATA_DIR) {
    this.load();
  }

  load(): void {
    this.errors.length = 0;
    this.fish.clear();
    this.locations.clear();
    this.layouts.clear();
    for (const entry of this.readList("locations.json", "locations")) {
      const location = parseLocation(entry, this.errors);
      if (location) this.addUnique(this.locations, location.id, location, "location");
    }
    for (const entry of this.readList("fish.json", "fish")) {
      const fish = parseFish(entry, this.errors);
      if (fish) this.addUnique(this.fish, fish.id, fish, "fish");
    }
    this.settings = parseFishingSettings(this.readJson("fishing.json"), this.errors);
    this.characters = parseCharacterOptions(this.readJson("characters.json"), this.errors);
    this.cosmetics = parseCosmeticOptions(this.readJson("cosmetics.json"), this.errors);
    this.gear = parseGearOptions(this.readJson("gear.json"), this.errors);
    this.props = parseProps(this.readJson("props.json"), this.errors);
    this.weather = parseWeatherSettings(this.readJson("weather.json"), this.errors);
    this.requests = parseRequests(this.readJson("requests.json"), this.errors);
    this.achievements = parseAchievements(this.readJson("achievements.json"), this.errors);
    this.contests = parseContests(this.readJson("contests.json"), this.errors);
    if (this.contests.trophy && !this.props.get(this.contests.trophy)?.reward) this.errors.push("contests.json: the trophy isn't a reward prop.");
    for (const a of this.achievements) {
      if (a.reward && !this.cosmetics.items.get(a.reward)?.reward) this.errors.push(`achievements.json: '${a.id}' gives '${a.reward}', which isn't a reward item.`);
    }
    for (const location of this.locations.values()) {
      if (!isBuilt(location)) continue;
      try {
        this.layouts.set(location.id, loadLayout(this.dataDir, location.id));
      } catch (error) {
        this.errors.push(`location '${location.id}' has no usable layout: ${(error as Error).message}`);
      }
    }
    for (const fish of this.fish.values()) {
      for (const id of fish.locations) {
        if (!this.locations.has(id)) this.errors.push(`fish '${fish.id}' is placed in unknown location '${id}'.`);
      }
    }
  }

  allFish(): FishDef[] {
    return [...this.fish.values()];
  }

  private readJson(file: string): Record<string, unknown> {
    try {
      const parsed: unknown = JSON.parse(readFileSync(join(this.dataDir, file), "utf8"));
      if (parsed !== null && typeof parsed === "object" && !Array.isArray(parsed)) return parsed as Record<string, unknown>;
      this.errors.push(`${file}: the top level must be an object.`);
    } catch (error) {
      this.errors.push(`${file}: ${(error as Error).message}`);
    }
    return {};
  }

  private readList(file: string, key: string): Record<string, unknown>[] {
    const list = this.readJson(file)[key];
    if (!Array.isArray(list)) {
      this.errors.push(`${file}: '${key}' must be a list.`);
      return [];
    }
    return list.filter((e): e is Record<string, unknown> => e !== null && typeof e === "object");
  }

  private addUnique<T>(target: Map<string, T>, id: string, value: T, kind: string): void {
    if (target.has(id)) this.errors.push(`Duplicate ${kind} id '${id}'.`);
    else target.set(id, value);
  }
}
