// Typed game data, mirroring client/core/definitions/*.gd. Parsed from client/data/*.json,
// the single source of game data shared by the game and the server.

export const RARITIES = ["common", "uncommon", "rare", "legendary"] as const;
export type Rarity = 0 | 1 | 2 | 3; // index into RARITIES, like FishDef.Rarity
export const VALID_CONDITIONS = ["dawn", "dusk", "night", "rain"] as const;

export interface FishDef {
  id: string;
  displayName: string;
  rarity: Rarity;
  locations: string[];
  conditions: string[];
  weightKgMin: number;
  weightKgMax: number;
  basePrice: number;
}

export interface LocationDef {
  id: string;
  displayName: string;
  unlockLevel: number;
  /** The Godot scene path; empty while the location is planned but not built. */
  scenePath: string;
}

/** A reel difficulty (ReelChallenge without its seed). */
export interface ReelDifficulty {
  zoneSize: number;
  fishSpeed: number;
  retargetMinTicks: number;
  retargetMaxTicks: number;
  fillPerSecond: number;
  drainPerSecond: number;
}

export interface FishingSettings {
  rarityWeights: number[]; // by Rarity
  biteDelayMin: number;
  biteDelayMax: number;
  reactionWindowMs: number;
  bagCapacity: number;
  sellMinFactor: number;
  sellMaxFactor: number;
  xpPerRarity: number[]; // by Rarity
  xpSizeBonus: number;
  levelBaseXp: number;
  levelStepXp: number;
  maxLevel: number;
  /** Condition name -> [from hour, to hour]; a range may wrap past midnight. */
  conditionHours: Record<string, [number, number]>;
  reelDifficulty: ReelDifficulty[]; // by Rarity
}

/** The character types and palette sizes (data/characters.json). */
export interface CharacterOptions {
  species: { id: string; body: number; accent: number }[];
  bodyColorCount: number;
  accentColorCount: number;
  clothColorCount: number;
  /** Hairstyle ids; the first is for characters from before there were hairstyles. */
  hairStyles: string[];
}

export interface Appearance {
  species: string;
  body: number;
  accent: number;
  /** Cosmetic item ids per slot ("" = nothing worn there). */
  hat: string;
  face: string;
  neck: string;
  hair: string;
  /** Indexes into the cloth colours. */
  shirt: number;
  trousers: number;
}

/** The cosmetic slots, in the order the game shows them (data/cosmetics.json). */
export const COSMETIC_SLOTS = ["hat", "face", "neck"] as const;
export type CosmeticSlot = (typeof COSMETIC_SLOTS)[number];

export interface CosmeticItem {
  id: string;
  slot: string;
  price: number;
  starter: boolean;
  /** Comes with an achievement; can't be bought. */
  reward: boolean;
}

export const ACHIEVEMENT_GOALS = ["fish_total", "fish_in", "fish_all", "rarity", "heaviest", "stat", "level", "skips", "clothes"] as const;
/** Counters kept only for achievements (PlayerProgress.stats). */
export const ACHIEVEMENT_STATS = ["night_fish", "rain_fish", "requests", "sold_coins", "contests", "contest_wins"] as const;
export type AchievementStat = (typeof ACHIEVEMENT_STATS)[number];

/** One achievement (data/achievements.json); fields its goal doesn't use are empty. */
export interface Achievement {
  id: string;
  goal: (typeof ACHIEVEMENT_GOALS)[number];
  count: number;
  location: string;
  rarity: number;
  stat: string;
  /** Cosmetic item id, or "". */
  reward: string;
}

export const GEAR_KINDS = ["rod", "bobber", "bait", "bag"] as const;
export type GearKind = (typeof GEAR_KINDS)[number];

/** One piece of fishing gear (data/gear.json); fields that don't apply to its kind are neutral. */
export interface GearItem {
  id: string;
  name: string;
  kind: GearKind;
  price: number;
  starter: boolean;
  pack: number;
  zoneBonus: number;
  reelPower: number;
  hookBonusMs: number;
  biteSpeed: number;
  rarityBonus: number;
  capacity: number;
}

export interface GearOptions {
  items: Map<string, GearItem>; // in gear.json order
  maxBait: number;
}

/** A prop from the General Store (data/props.json). */
export interface PropItem {
  id: string;
  name: string;
  price: number;
  seat: boolean;
  instrument: boolean;
  /** Won, not sold. */
  reward: boolean;
}

/** Fishing contests (data/contests.json). */
export interface ContestSettings {
  everyMinutes: number;
  minutes: number;
  announceSeconds: number;
  kinds: ("biggest" | "most")[];
  prizes: number[];
  takingPart: number;
  alone: number;
  coinsFactor: Record<string, number>;
  /** The prop the winner gets, or "". */
  trophy: string;
}

/** What a player owns and uses (the game's GearState). */
export interface Gear {
  owned: string[];
  bait: Record<string, number>;
  rod: string;
  bobber: string;
  baitInUse: string;
}

/** How weather is picked (data/weather.json). */
export interface WeatherSettings {
  spellHours: number;
  states: { id: string; weight: number }[];
}

export function parseWeatherSettings(data: Json, errors: string[]): WeatherSettings {
  const spellHours = num(data.spell_hours, 0);
  if (spellHours <= 0) errors.push("weather.json: spell_hours must be above 0.");
  const known = ["clear", "cloudy", "rain", "fog"];
  const states = (Array.isArray(data.states) ? data.states : []).map((s) => obj(s)).map((s) => ({ id: String(s.id ?? ""), weight: num(s.weight, 0) }));
  for (const s of states) {
    if (!known.includes(s.id)) errors.push(`weather.json: unknown weather '${s.id}'.`);
    if (s.weight < 0) errors.push(`weather.json: weather '${s.id}' has a negative weight.`);
  }
  if (states.length === 0) errors.push("weather.json: there are no states.");
  return { spellHours, states };
}

/** The clothes players can own and wear (data/cosmetics.json). */
export interface CosmeticOptions {
  items: Map<string, CosmeticItem>;
  starterIds: string[];
}

type Json = Record<string, unknown>;
const num = (value: unknown, fallback: number): number => (typeof value === "number" ? value : fallback);
// GDScript's int() truncates towards zero.
const int = (value: unknown, fallback: number): number => Math.trunc(num(value, fallback));
const obj = (value: unknown): Json => (value !== null && typeof value === "object" && !Array.isArray(value) ? (value as Json) : {});

export function parseFish(data: Json, errors: string[]): FishDef | null {
  const id = String(data.id ?? "");
  const label = `fish '${id || "?"}'`;
  if (!id) {
    errors.push("A fish entry has no id.");
    return null;
  }
  const rarityIndex = RARITIES.indexOf(String(data.rarity ?? "").toLowerCase() as (typeof RARITIES)[number]);
  if (rarityIndex < 0) errors.push(`${label} has unknown rarity '${data.rarity}'.`);
  const locations = Array.isArray(data.locations) ? data.locations.map(String) : [];
  if (locations.length === 0) errors.push(`${label} is not placed in any location.`);
  const conditions = Array.isArray(data.conditions) ? data.conditions.map(String) : [];
  for (const c of conditions) {
    if (!(VALID_CONDITIONS as readonly string[]).includes(c)) errors.push(`${label} has unknown condition '${c}'.`);
  }
  const fish: FishDef = {
    id,
    displayName: String(data.name ?? ""),
    rarity: (rarityIndex < 0 ? 0 : rarityIndex) as Rarity,
    locations,
    conditions,
    weightKgMin: num(data.weight_kg_min, 0),
    weightKgMax: num(data.weight_kg_max, 0),
    basePrice: int(data.base_price, 0),
  };
  if (!fish.displayName) errors.push(`${label} has no name.`);
  if (fish.weightKgMin <= 0 || fish.weightKgMax < fish.weightKgMin) errors.push(`${label} has an invalid weight range.`);
  if (fish.basePrice <= 0) errors.push(`${label} needs a base_price above 0.`);
  return fish;
}

export function parseLocation(data: Json, errors: string[]): LocationDef | null {
  const id = String(data.id ?? "");
  if (!id) {
    errors.push("A location entry has no id.");
    return null;
  }
  const location: LocationDef = {
    id,
    displayName: String(data.name ?? ""),
    unlockLevel: int(data.unlock_level, 0),
    scenePath: String(data.scene ?? ""),
  };
  if (!location.displayName) errors.push(`location '${id}' has no name.`);
  if (location.unlockLevel < 1) errors.push(`location '${id}' needs an unlock_level of 1 or more.`);
  return location;
}

export function isBuilt(location: LocationDef): boolean {
  // The game also checks that the scene file exists; the server only sees the data.
  return location.scenePath.length > 0;
}

export function parseCharacterOptions(data: Json, errors: string[]): CharacterOptions {
  const bodyColorCount = Array.isArray(data.body_colors) ? data.body_colors.length : 0;
  const accentColorCount = Array.isArray(data.accent_colors) ? data.accent_colors.length : 0;
  if (bodyColorCount === 0 || accentColorCount === 0) errors.push("characters.json: body_colors and accent_colors may not be empty.");
  const species = (Array.isArray(data.species) ? data.species : []).map((s) => obj(s)).map((s) => ({
    id: String(s.id ?? ""), body: int(s.body, 0), accent: int(s.accent, 0),
  }));
  if (species.length === 0) errors.push("characters.json: there are no species.");
  const clothColorCount = Array.isArray(data.cloth_colors) ? data.cloth_colors.length : 0;
  const hairStyles = (Array.isArray(data.hair_styles) ? data.hair_styles : []).map((h) => String(obj(h).id ?? ""));
  if (clothColorCount < 2 || hairStyles.length === 0) {
    errors.push("characters.json: cloth_colors needs at least two colours and hair_styles at least one style.");
  }
  return { species, bodyColorCount, accentColorCount, clothColorCount, hairStyles };
}

export function parseCosmeticOptions(data: Json, errors: string[]): CosmeticOptions {
  const slots = new Set((Array.isArray(data.slots) ? data.slots : []).map((s) => String(obj(s).id ?? "")));
  for (const slot of COSMETIC_SLOTS) if (!slots.has(slot)) errors.push(`cosmetics.json: slot '${slot}' is missing.`);
  const items = new Map<string, CosmeticItem>();
  for (const entry of Array.isArray(data.items) ? data.items : []) {
    const e = obj(entry);
    const id = String(e.id ?? "");
    if (!id || items.has(id)) {
      errors.push(`cosmetics.json: an item has no id or a duplicate id ('${id}').`);
      continue;
    }
    const item = { id, slot: String(e.slot ?? ""), price: int(e.price, 0), starter: e.starter === true, reward: e.reward === true };
    if (!slots.has(item.slot)) errors.push(`cosmetics.json: item '${id}' uses unknown slot '${item.slot}'.`);
    if (item.price < 0 || (!item.starter && !item.reward && item.price === 0)) errors.push(`cosmetics.json: item '${id}' needs a price above 0 (or to be a starter).`);
    items.set(id, item);
  }
  return { items, starterIds: [...items.values()].filter((i) => i.starter).map((i) => i.id) };
}

export function parseAchievements(data: Json, errors: string[]): Achievement[] {
  const list: Achievement[] = [];
  for (const entry of Array.isArray(data.achievements) ? data.achievements : []) {
    const e = obj(entry);
    const id = String(e.id ?? "");
    if (!id || list.some((a) => a.id === id)) {
      errors.push(`achievements.json: an achievement has no id or a duplicate id ('${id}').`);
      continue;
    }
    const achievement: Achievement = {
      id, goal: String(e.goal ?? "") as Achievement["goal"], count: int(e.count, 0), location: String(e.location ?? ""),
      rarity: RARITIES.indexOf(String(e.rarity ?? "") as (typeof RARITIES)[number]), stat: String(e.stat ?? ""), reward: String(e.reward ?? ""),
    };
    if (!ACHIEVEMENT_GOALS.includes(achievement.goal)) errors.push(`achievements.json: '${id}' has unknown goal '${e.goal}'.`);
    if (achievement.goal !== "fish_in" && achievement.goal !== "fish_all" && achievement.count < 1) errors.push(`achievements.json: '${id}' needs a count.`);
    list.push(achievement);
  }
  return list;
}

export function parseGearOptions(data: Json, errors: string[]): GearOptions {
  const items = new Map<string, GearItem>();
  let lastCapacity = 0;
  for (const entry of Array.isArray(data.items) ? data.items : []) {
    const e = obj(entry);
    const id = String(e.id ?? "");
    if (!id || items.has(id)) {
      errors.push(`gear.json: an item has no id or a duplicate id ('${id}').`);
      continue;
    }
    const kind = String(e.kind ?? "") as GearKind;
    const item: GearItem = {
      id, name: String(e.name ?? id), kind, price: int(e.price, 0), starter: e.starter === true, pack: int(e.pack, 1),
      zoneBonus: num(e.zone_bonus, 0), reelPower: num(e.reel_power, 1), hookBonusMs: int(e.hook_bonus_ms, 0),
      biteSpeed: num(e.bite_speed, 1), rarityBonus: num(e.rarity_bonus, 1), capacity: int(e.capacity, 0),
    };
    if (!GEAR_KINDS.includes(kind)) errors.push(`gear.json: item '${id}' has unknown kind '${kind}'.`);
    if (item.price < 0 || (!item.starter && item.price === 0)) errors.push(`gear.json: item '${id}' needs a price above 0 (or to be a starter).`);
    if (kind === "bait" && (item.starter || item.pack <= 0 || item.biteSpeed <= 0 || item.rarityBonus <= 0)) {
      errors.push(`gear.json: bait '${id}' needs a pack above 0, positive effects and no starter flag.`);
    }
    if (kind === "bag") {
      if (item.capacity <= lastCapacity) errors.push(`gear.json: bag upgrades must grow in order ('${id}').`);
      lastCapacity = item.capacity;
    }
    items.set(id, item);
  }
  for (const kind of ["rod", "bobber"]) {
    if ([...items.values()].filter((i) => i.kind === kind && i.starter).length !== 1) errors.push(`gear.json: there must be exactly one starter ${kind}.`);
  }
  return { items, maxBait: int(data.max_bait, 99) };
}

export function parseProps(data: Json, errors: string[]): Map<string, PropItem> {
  const props = new Map<string, PropItem>();
  for (const entry of Array.isArray(data.props) ? data.props : []) {
    const e = obj(entry);
    const id = String(e.id ?? "");
    if (!id || props.has(id)) {
      errors.push(`props.json: a prop has no id or a duplicate id ('${id}').`);
      continue;
    }
    const item: PropItem = { id, name: String(e.name ?? id), price: int(e.price, 0), seat: e.seat === true, instrument: e.instrument === true, reward: e.reward === true };
    if (item.price <= 0 && !item.reward) errors.push(`props.json: prop '${id}' needs a price above 0.`);
    props.set(id, item);
  }
  return props;
}

export function parseContests(data: Json, errors: string[]): ContestSettings {
  const kinds = (Array.isArray(data.kinds) ? data.kinds : []).filter((k): k is "biggest" | "most" => k === "biggest" || k === "most");
  const settings: ContestSettings = {
    everyMinutes: num(data.every_minutes, 30), minutes: num(data.minutes, 10), announceSeconds: num(data.announce_seconds, 60),
    kinds: kinds.length > 0 ? kinds : ["biggest"],
    prizes: (Array.isArray(data.prizes) ? data.prizes : []).map((p) => int(p, 0)),
    takingPart: int(data.taking_part, 0), alone: int(data.alone, 0),
    coinsFactor: Object.fromEntries(Object.entries(obj(data.coins_factor)).map(([id, f]) => [id, num(f, 1)])),
    trophy: String(data.trophy ?? ""),
  };
  if (kinds.length === 0) errors.push("contests.json: 'kinds' needs biggest and/or most.");
  if (!(settings.minutes > 0 && settings.everyMinutes * 60 >= settings.minutes * 60 + settings.announceSeconds)) {
    errors.push("contests.json: a contest and its announcement must fit in every_minutes.");
  }
  return settings;
}

/** Who asks for fish each day, and what they may ask for (data/requests.json). */
export interface RequestKeeper {
  /** Also the kind of stall area where the fish are handed over. */
  id: string;
  name: string;
  locations: string[];
  rarities: number[];
  countMin: number;
  countMax: number;
}

export interface RequestSettings {
  coinsFactor: number;
  keepers: RequestKeeper[];
}

export function parseRequests(data: Json, errors: string[]): RequestSettings {
  const coinsFactor = num(data.coins_factor, 0);
  if (coinsFactor <= 0) errors.push("requests.json: coins_factor must be above 0.");
  const keepers: RequestKeeper[] = [];
  for (const entry of Array.isArray(data.keepers) ? data.keepers : []) {
    const e = obj(entry);
    const id = String(e.id ?? "");
    if (!id || keepers.some((k) => k.id === id)) {
      errors.push(`requests.json: a keeper has no id or a duplicate id ('${id}').`);
      continue;
    }
    const rarities = (Array.isArray(e.rarities) ? e.rarities : []).map((r) => RARITIES.indexOf(String(r) as (typeof RARITIES)[number]));
    if (rarities.includes(-1)) errors.push(`requests.json: keeper '${id}' has an unknown rarity.`);
    const countMin = int(e.count_min, 0), countMax = int(e.count_max, 0);
    if (countMin < 1 || countMax < countMin) errors.push(`requests.json: keeper '${id}' has an invalid count.`);
    keepers.push({
      id, name: String(e.name ?? id), locations: (Array.isArray(e.locations) ? e.locations : []).map(String),
      rarities: rarities.filter((r) => r >= 0), countMin, countMax,
    });
  }
  return { coinsFactor, keepers };
}

/** A clean copy of `value` if it is a valid appearance, otherwise null. Worn items that aren't
 *  real items for their slot become "" (whether the player owns them is checked separately). An
 *  unknown hairstyle or clothes colour becomes the standard one. */
export function checkAppearance(options: CharacterOptions, value: unknown, cosmetics?: CosmeticOptions): Appearance | null {
  const v = obj(value);
  const species = typeof v.species === "string" ? v.species : "";
  const body = v.body, accent = v.accent;
  if (!options.species.some((s) => s.id === species)) return null;
  if (!Number.isInteger(body) || (body as number) < 0 || (body as number) >= options.bodyColorCount) return null;
  if (!Number.isInteger(accent) || (accent as number) < 0 || (accent as number) >= options.accentColorCount) return null;
  const worn = (slot: CosmeticSlot): string => {
    const id = typeof v[slot] === "string" ? (v[slot] as string) : "";
    return cosmetics?.items.get(id)?.slot === slot ? id : "";
  };
  const cloth = (index: unknown, standard: number): number =>
    Number.isInteger(index) && (index as number) >= 0 && (index as number) < options.clothColorCount ? (index as number) : standard;
  return {
    species, body: body as number, accent: accent as number, hat: worn("hat"), face: worn("face"), neck: worn("neck"),
    hair: options.hairStyles.includes(v.hair as string) ? (v.hair as string) : options.hairStyles[0] ?? "",
    shirt: cloth(v.shirt, 0), trousers: cloth(v.trousers, 1),
  };
}

export function parseFishingSettings(data: Json, errors: string[]): FishingSettings {
  const weights = obj(data.rarity_weights);
  const rarityWeights = RARITIES.map((name) => {
    const w = num(weights[name], -1);
    if (w < 0) errors.push(`fishing.json: rarity_weights is missing '${name}'.`);
    return Math.max(w, 0);
  });
  const delay = obj(data.bite_delay_seconds);
  const biteDelayMin = num(delay.min, 0);
  const biteDelayMax = num(delay.max, 0);
  if (biteDelayMin <= 0 || biteDelayMax < biteDelayMin) errors.push("fishing.json: bite_delay_seconds needs 0 < min <= max.");
  const reactionWindowMs = int(data.reaction_window_ms, 0);
  if (reactionWindowMs <= 0) errors.push("fishing.json: reaction_window_ms must be above 0.");
  const bagCapacity = int(data.bag_capacity, 0);
  if (bagCapacity <= 0) errors.push("fishing.json: bag_capacity must be above 0.");
  const sell = obj(data.sell_price);
  const sellMinFactor = num(sell.min_weight_factor, 0);
  const sellMaxFactor = num(sell.max_weight_factor, 0);
  if (sellMinFactor <= 0 || sellMaxFactor < sellMinFactor) errors.push("fishing.json: sell_price needs 0 < min_weight_factor <= max_weight_factor.");
  const xp = obj(data.xp);
  const xpRarity = obj(xp.per_rarity);
  const xpPerRarity = RARITIES.map((name) => {
    const amount = int(xpRarity[name], 0);
    if (amount <= 0) errors.push(`fishing.json: xp.per_rarity needs '${name}' above 0.`);
    return amount;
  });
  const xpSizeBonus = num(xp.size_bonus, -1);
  if (xpSizeBonus < 0) errors.push("fishing.json: xp.size_bonus must be 0 or more.");
  const levels = obj(data.levels);
  const levelBaseXp = int(levels.base_xp, 0);
  const levelStepXp = int(levels.step_xp, -1);
  const maxLevel = int(levels.max_level, 0);
  if (levelBaseXp <= 0 || levelStepXp < 0 || maxLevel < 2) errors.push("fishing.json: levels needs base_xp > 0, step_xp >= 0 and max_level >= 2.");
  const hours = obj(data.condition_hours);
  const conditionHours: Record<string, [number, number]> = {};
  for (const condition of VALID_CONDITIONS) {
    if (condition === "rain") continue;
    const range = obj(hours[condition]);
    if (!("from" in range) || !("to" in range)) {
      errors.push(`fishing.json: condition_hours is missing '${condition}'.`);
      continue;
    }
    conditionHours[condition] = [num(range.from, 0), num(range.to, 0)];
  }
  const reel = obj(data.reel);
  const reelDifficulty = RARITIES.map((name) => {
    if (!(name in reel)) errors.push(`fishing.json: reel is missing '${name}'.`);
    const r = obj(reel[name]);
    const d: ReelDifficulty = {
      zoneSize: num(r.zone_size, 0),
      fishSpeed: num(r.fish_speed, 0),
      retargetMinTicks: int(r.retarget_min_ticks, 0),
      retargetMaxTicks: int(r.retarget_max_ticks, 0),
      fillPerSecond: num(r.fill_per_second, 0),
      drainPerSecond: num(r.drain_per_second, 0),
    };
    if (d.zoneSize <= 0.05 || d.zoneSize >= 0.9) errors.push(`fishing.json: reel.${name}.zone_size must be between 0.05 and 0.9.`);
    if (d.fishSpeed <= 0) errors.push(`fishing.json: reel.${name}.fish_speed must be above 0.`);
    if (d.retargetMinTicks <= 0 || d.retargetMaxTicks < d.retargetMinTicks) errors.push(`fishing.json: reel.${name} needs 0 < retarget_min_ticks <= retarget_max_ticks.`);
    if (d.fillPerSecond <= 0 || d.drainPerSecond <= 0) errors.push(`fishing.json: reel.${name} fill and drain must be above 0.`);
    return d;
  });
  return {
    rarityWeights, biteDelayMin, biteDelayMax, reactionWindowMs, bagCapacity, sellMinFactor, sellMaxFactor,
    xpPerRarity, xpSizeBonus, levelBaseXp, levelStepXp, maxLevel, conditionHours, reelDifficulty,
  };
}
