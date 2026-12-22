// One fishing location shared by up to 50 players: who is here, where they stand, and the time
// of day. Joining checks the game version, the player's name and their guest key; moving checks
// speed and the location's edges. Fishing runs in FishingSystem (systems/fishing.ts); selling
// happens at the fish stall, buying clothes at the clothes stall; progress is saved per player (persistence/). Travel: the `travel` message
// checks the level, then the game leaves this room and joins the destination's room.

import { createHash } from "node:crypto";
import { Room, ServerError, type Client } from "colyseus";
import { LocationState, PlayerSchema } from "../schema/LocationState.js";
import { JoinError, KICKED_CLOSE_CODE, Msg, PROTOCOL_VERSION } from "../protocol.js";
import { checkName } from "../players/names.js";
import { timeOfDay, weatherNow } from "../systems/worldClock.js";
import { content } from "../content/shared.js";
import { checkAppearance, type Appearance } from "../content/definitions.js";
import { areaAt, isInBounds, isWater, type Layout } from "../content/layouts.js";
import { FishingSystem, type FishingHost } from "../systems/fishing.js";
import { PlayerProgress } from "../players/progress.js";
import { JsonProgressStore, SAVE_VERSION, type ProgressStore } from "../persistence/progressStore.js";
import { RecordBook } from "../systems/records.js";
import { sellPrice } from "../rules/economyRules.js";
import { refusalReason } from "../rules/travelRules.js";
import { buyRefusal, wearsOnlyOwned } from "../rules/cosmeticRules.js";
import { bagCapacity, buyRefusal as gearBuyRefusal, canUse } from "../rules/gearRules.js";
import { Contest } from "../systems/contest.js";
import { MOVE_CODE_MINUTES, moveCodes } from "../systems/moveCodes.js";
import { ChatLimiter } from "../systems/chat.js";
import { dayNumber, handOver, requestFor } from "../rules/requestRules.js";
import { levelFor } from "../rules/progressionRules.js";
import { MAX_ANGLE, skipCount } from "../rules/skipRules.js";
import { placeRefusal, propBuyRefusal } from "../rules/propRules.js";

/** The fastest a player moves, a dash (client/features/player/player.gd DASH_SPEED), in m/s. */
export const TOP_SPEED = 8.75;
/** Leeway on top of that speed, for network hiccups that bunch moves together. */
const SPEED_LEEWAY = 1.5;
const DISTANCE_LEEWAY = 0.75;
const MIN_Y = -5;
const MAX_Y = 30;
/** How often the server measures each player's round trip. */
const PROBE_INTERVAL_MS = 3000;
/** Round trip assumed until the first measurement. */
const DEFAULT_ROUND_TRIP_MS = 150;

/** Everyone online, across all rooms, by guest id. A second join with the same guest key takes
 *  over: the older connection is told and closed, and the new one carries on with the same
 *  (live) progress, so nothing is lost or loaded twice. */
interface OnlineGuest {
  sessionId: string;
  progress: PlayerProgress;
  kick: (reason: string) => void;
}
const onlineGuests = new Map<string, OnlineGuest>();
/** Approved trips: a guest may join this location's room within a short time, whatever their
 *  level (only matters for the development skip; a high enough level always gets in). */
const travelPasses = new Map<string, { location: string; until: number }>();
const TRAVEL_PASS_MS = 30_000;

/** Only a server started with KP_DEV_UNLOCKS=1 honours the game's development "skip the level"
 *  request (Shift+E at a signpost). A real server ignores it. */
export function devUnlocksAllowed(): boolean {
  return process.env.KP_DEV_UNLOCKS === "1";
}

/** Chat rate limits per guest, across rooms (travelling doesn't reset them). */
const chatLimiter = new ChatLimiter();

/** Poses a player may show (client/features/social/poses.gd Poses.ALL); "" = standing. */
export const POSES = ["", "wave", "cheer", "dance", "nap", "sit_log", "sit_bench", "sit_edge", "play_guitar", "play_ocarina", "crouch", "dash", "catch"];
/** Playing an instrument: the pose says which (play_guitar = the guitar). Notes 0 to 7 of a scale. */
export const NOTE_COUNT = 8;
export const NOTE_MIN_GAP_MS = 60;
/** The record board may be asked for at most once a second per player. */
export const RECORDS_MIN_GAP_MS = 1000;

/** Skipping stones: one throw per player this often, and the water must start this far ahead. */
export const SKIP_COOLDOWN_MS = 1500;
export const SKIP_REACH = 2.5;

/** A prop someone put down in this room. Props go back to the owner's bag when they leave. */
export interface PlacedProp {
  key: string;
  prop: string;
  owner: string; // session id
  x: number;
  z: number;
  yaw: number;
}

/** Props can't go where they'd block these. */
const PROP_FREE_AREAS = ["stall", "clothes_stall", "tackle_stall", "general_stall", "signpost"] as const;

/** Most fish one sale may name (more than any bag holds). */
const MAX_SELL_COUNT = 200;

interface Seat {
  guestId: string;
  name: string;
  progress: PlayerProgress;
  roundTripMs: number;
  measured: boolean;
  lastX: number;
  lastY: number;
  lastZ: number;
  lastMoveAt: number;
  lastSkipAt: number;
  lastNoteAt?: number;
  lastRecordsAt?: number;
  lastMoveCodeAt?: number;
}

export interface SkipData {
  angle?: unknown;
  power?: unknown;
  dx?: unknown;
  dz?: unknown;
}

export interface JoinOptions {
  location?: unknown;
  name?: unknown;
  guestKey?: unknown;
  protocol?: unknown;
}

/** A short public id from the secret guest key. The key itself only ever goes to another device of
 *  the same player, traded for a code (systems/moveCodes.ts). */
export function guestIdFor(guestKey: string): string {
  return createHash("sha256").update(guestKey).digest("hex").slice(0, 16);
}

export class LocationRoom extends Room {
  /** Where progress is saved; tests swap in their own store. */
  static store: ProgressStore = new JsonProgressStore();
  /** Everyone's records, shared by all rooms; read from the saves the first time it's needed. */
  private static records: RecordBook | null = null;
  private static recordsFrom: ProgressStore | null = null;

  static recordBook(): RecordBook {
    if (!LocationRoom.records || LocationRoom.recordsFrom !== LocationRoom.store) {
      LocationRoom.records = new RecordBook(LocationRoom.store.list());
      LocationRoom.recordsFrom = LocationRoom.store;
      console.log(`Record board: ${LocationRoom.records.size} players.`);
    }
    return LocationRoom.records;
  }

  maxClients = 50;
  maxMessagesPerSecond = 40;
  state = new LocationState();

  locationId = "";
  layout!: Layout;
  /** Props people have put down here. */
  props: PlacedProp[] = [];
  nextPropKey = 0;
  fishing!: FishingSystem;
  contest!: Contest;
  private seats = new Map<string, Seat>();

  messages = {
    [Msg.move]: (client: Client, data: { x?: unknown; y?: unknown; z?: unknown; yaw?: unknown }) => {
      this.handleMove(client, data);
    },
    [Msg.ping]: (client: Client, data: { t?: unknown }) => {
      client.send(Msg.pong, { t: typeof data?.t === "number" ? data.t : 0 });
    },
    [Msg.probeReply]: (client: Client, data: { t?: unknown }) => {
      this.handleProbeReply(client.sessionId, data);
    },
    [Msg.cast]: (client: Client, data: { spot?: unknown; x?: unknown; z?: unknown }) => {
      this.fishing.cast(client.sessionId, data);
    },
    [Msg.cancelCast]: (client: Client) => {
      this.fishing.cancel(client.sessionId);
    },
    [Msg.hook]: (client: Client) => {
      this.fishing.hook(client.sessionId);
    },
    [Msg.reel]: (client: Client, data: { toggles?: unknown }) => {
      this.fishing.reel(client.sessionId, data);
    },
    [Msg.sell]: (client: Client, data: { uids?: unknown }) => {
      this.handleSell(client, data);
    },
    [Msg.travel]: (client: Client, data: { location?: unknown; skip?: unknown }) => {
      this.handleTravel(client, data);
    },
    [Msg.chat]: (client: Client, data: { text?: unknown }) => {
      this.handleChat(client, data);
    },
    [Msg.appearance]: (client: Client, data: unknown) => {
      this.handleAppearance(client, data);
    },
    [Msg.buy]: (client: Client, data: { item?: unknown }) => {
      this.handleBuy(client, data);
    },
    [Msg.equip]: (client: Client, data: { kind?: unknown; item?: unknown }) => {
      this.handleEquip(client, data);
    },
    [Msg.pose]: (client: Client, data: { pose?: unknown }) => {
      this.handlePose(client, data);
    },
    [Msg.skip]: (client: Client, data: SkipData) => {
      this.handleSkip(client, data);
    },
    [Msg.placeProp]: (client: Client, data: { prop?: unknown; x?: unknown; z?: unknown; yaw?: unknown }) => {
      this.handlePlaceProp(client, data);
    },
    [Msg.pickupProp]: (client: Client, data: { key?: unknown }) => {
      this.handlePickupProp(client, data);
    },
    [Msg.note]: (client: Client, data: { n?: unknown }) => {
      this.handleNote(client, data);
    },
    [Msg.records]: (client: Client) => {
      this.handleRecords(client);
    },
    [Msg.deliver]: (client: Client, data: { keeper?: unknown; day?: unknown }) => {
      this.handleDeliver(client, data);
    },
    [Msg.moveCode]: (client: Client, data: { key?: unknown }) => {
      this.handleMoveCode(client, data);
    },
    [Msg.title]: (client: Client, data: { title?: unknown }) => {
      this.handleTitle(client, data);
    },
  };

  onCreate(options: JoinOptions) {
    this.locationId = String(options?.location ?? "");
    const layout = content.layouts.get(this.locationId);
    if (!layout) throw new ServerError(JoinError.unknownLocation, `There is no place called '${this.locationId}'.`);
    this.layout = layout;
    this.state.timeOfDay = timeOfDay();
    this.state.weather = weatherNow();
    this.state.requestDay = dayNumber(new Date());
    this.contest = new Contest(content.contests, this.locationId);
    this.contest.update(Date.now()); // one may be going on already
    this.clock.setInterval(() => {
      this.state.timeOfDay = timeOfDay();
      this.state.weather = weatherNow();
      this.state.requestDay = dayNumber(new Date()); // new requests at midnight
      this.updateContest();
    }, 1000);
    this.clock.setInterval(() => {
      for (const client of this.clients) client.send(Msg.probe, { t: Date.now() });
    }, PROBE_INTERVAL_MS);
    this.fishing = new FishingSystem(this.fishingHost());
  }

  /** What the fishing system needs from the room. */
  fishingHost(): FishingHost {
    return {
      content,
      layout: this.layout,
      locationId: this.locationId,
      now: () => Date.now(),
      setTimeout: (callback, ms) => this.clock.setTimeout(callback, ms),
      timeOfDay: () => timeOfDay(),
      weather: () => this.state.weather,
      rand: Math.random,
      positionOf: (id) => {
        const seat = this.seats.get(id);
        return seat ? { x: seat.lastX, z: seat.lastZ } : undefined;
      },
      progressOf: (id) => this.seats.get(id)?.progress,
      saveProgress: (id) => this.saveProgress(id),
      roundTripOf: (id) => this.seats.get(id)?.roundTripMs ?? DEFAULT_ROUND_TRIP_MS,
      send: (id, type, data) => this.clients.getById(id)?.send(type, data),
      broadcast: (type, data) => this.broadcast(type, data),
      showFishing: (id, state, bobberX, bobberZ) => {
        const player = this.state.players.get(id);
        if (!player) return;
        player.fishing = state;
        player.bobberX = bobberX;
        player.bobberZ = bobberZ;
      },
      nameOf: (id) => this.state.players.get(id)?.name ?? "Someone",
      landed: (id, fishId, kg) => {
        const seat = this.seats.get(id);
        if (seat && this.contest.landed(seat.guestId, seat.name, fishId, kg, Date.now())) this.sendContest();
      },
    };
  }

  /** A reply to our probe: how long the round trip took (smoothed over a few probes). */
  handleProbeReply(sessionId: string, data: { t?: unknown }, now = Date.now()): void {
    const seat = this.seats.get(sessionId);
    if (!seat || typeof data?.t !== "number") return;
    const sample = now - data.t;
    if (sample < 0 || sample > 5000) return; // not one of ours
    seat.roundTripMs = seat.measured ? seat.roundTripMs * 0.7 + sample * 0.3 : sample;
    seat.measured = true;
  }

  onJoin(client: Client, options: JoinOptions) {
    if (options?.protocol !== PROTOCOL_VERSION) {
      throw new ServerError(JoinError.outdated, "Your game is out of date. Please update it.");
    }
    const name = checkName(options?.name);
    if (!name.ok) throw new ServerError(JoinError.badName, name.reason);
    const key = typeof options?.guestKey === "string" ? options.guestKey : "";
    if (!/^[A-Za-z0-9_-]{16,64}$/.test(key)) throw new ServerError(JoinError.badGuestKey, "Your guest key is invalid.");
    const guestId = guestIdFor(key);
    const earlier = onlineGuests.get(guestId);
    const progress = earlier?.progress ?? this.loadProgress(guestId);
    // A location room needs the level for it (or an approved trip), so it can't be joined directly
    // to skip the signpost's check.
    const pass = travelPasses.get(guestId);
    const hasPass = pass !== undefined && pass.location === this.locationId && pass.until >= Date.now();
    const locked = refusalReason(content, this.locationId, progress.xp, hasPass);
    if (locked) throw new ServerError(JoinError.locationLocked, locked);
    travelPasses.delete(guestId);
    earlier?.kick("You joined from somewhere else.");
    onlineGuests.set(guestId, {
      sessionId: client.sessionId,
      progress,
      kick: (reason) => {
        client.send(Msg.kicked, { reason });
        client.leave(KICKED_CLOSE_CODE);
      },
    });

    const player = new PlayerSchema();
    player.name = name.name;
    [player.x, player.y, player.z] = this.layout.spawn;
    this.showAppearance(player, progress.appearance, guestId);
    player.bobberStyle = progress.gear.bobber;
    player.title = progress.title;
    this.state.players.set(client.sessionId, player);
    this.seats.set(client.sessionId, {
      guestId, name: player.name, progress, roundTripMs: DEFAULT_ROUND_TRIP_MS, measured: false,
      lastX: player.x, lastY: player.y, lastZ: player.z, lastMoveAt: Date.now(), lastSkipAt: 0,
    });
    this.awardAchievements(client.sessionId, client); // also for progress from before they existed
    client.send(Msg.progress, this.seats.get(client.sessionId)!.progress.toMessage());
    LocationRoom.recordBook().update(guestId, player.name, progress.bestSkips, progress.journal);
    client.send(Msg.props, { list: this.props });
    if (this.contest.phase) client.send(Msg.contest, this.contestFor(client.sessionId));
    console.log(`${player.name} joined ${this.locationId} (${this.state.players.size} here)`);
  }

  onLeave(client: Client) {
    this.fishing?.cancel(client.sessionId);
    const seat = this.seats.get(client.sessionId);
    if (seat) {
      this.saveProgress(client.sessionId);
      // Only forget the guest if this connection is still theirs (not replaced by a newer join).
      if (onlineGuests.get(seat.guestId)?.sessionId === client.sessionId) onlineGuests.delete(seat.guestId);
    }
    this.seats.delete(client.sessionId);
    if (this.props.some((p) => p.owner === client.sessionId)) {
      this.props = this.props.filter((p) => p.owner !== client.sessionId);  // back in their bag
      this.broadcast(Msg.props, { list: this.props });
    }
    const player = this.state.players.get(client.sessionId);
    if (!player) return; // the join was refused, so there is nothing to clean up
    this.state.players.delete(client.sessionId);
    console.log(`${player.name} left ${this.locationId} (${this.state.players.size} here)`);
  }

  /** For tests: the server-side record of a connected player. */
  seatOf(sessionId: string): (Seat & { progress: PlayerProgress }) | undefined {
    return this.seats.get(sessionId);
  }

  /** The saved progress for this guest, or a fresh start. */
  loadProgress(guestId: string): PlayerProgress {
    const saved = LocationRoom.store.load(guestId);
    const progress = saved
      ? PlayerProgress.fromSave(saved.progress, content.settings.bagCapacity, (id) => content.fish.has(id),
        (value) => checkAppearance(content.characters, value, content.cosmetics))
      : new PlayerProgress(content.settings.bagCapacity);
    progress.ensureStarters(content.cosmetics);
    progress.ensureGear(content.gear, content.settings);
    if (saved) console.log(`Loaded ${saved.name}: ${progress.bag.length} fish, ${progress.money} coins, ${progress.xp} XP`);
    return progress;
  }

  saveProgress(sessionId: string): void {
    const seat = this.seats.get(sessionId);
    if (!seat) return;
    this.awardAchievements(sessionId);
    try {
      LocationRoom.recordBook().update(seat.guestId, seat.name, seat.progress.bestSkips, seat.progress.journal);
      LocationRoom.store.save({ version: SAVE_VERSION, guestId: seat.guestId, name: seat.name, progress: seat.progress.toSave(), savedAt: Date.now() });
    } catch (error) {
      console.error(`Saving ${seat.name} failed: ${(error as Error).message}`);
    }
  }

  /** Hands out the achievements reached by now and tells the player (the `progress` that follows
   *  every change has them too). Every change is saved, so saveProgress calls this. */
  awardAchievements(sessionId: string, client: Client | undefined = this.clients.getById(sessionId)): void {
    const progress = this.seats.get(sessionId)?.progress;
    if (!progress) return;
    const ids = progress.awardAchievements(content.achievements, content.cosmetics, content.settings, content.allFish());
    if (ids.length > 0) client?.send(Msg.achieved, { ids });
  }

  /** `move_code` message: a code to play this character on another device. The game sends its guest
   *  key along, since the server only remembers what it hashes to. At most one a second. */
  handleMoveCode(client: Client, data: { key?: unknown }, now = Date.now()): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat || typeof data?.key !== "string" || guestIdFor(data.key) !== seat.guestId) return;
    if (now - (seat.lastMoveCodeAt ?? -1000) < 1000) return;
    seat.lastMoveCodeAt = now;
    const code = moveCodes.create({ guestKey: data.key, name: seat.name, location: this.locationId });
    client.send(Msg.moveCode, { code, minutes: MOVE_CODE_MINUTES });
  }

  /** Moves the contest along; when it ends, pays everyone who took part and is still here. */
  updateContest(now = Date.now()): void {
    const event = this.contest.update(now);
    if (event === "soon" || event === "on") this.sendContest(now);
    if (event !== "over") return;
    const { payouts } = this.contest.finish(new Set([...this.seats.values()].map((s) => s.guestId)));
    for (const client of this.clients) {
      const seat = this.seats.get(client.sessionId);
      if (!seat) continue;
      let cup = false; // the first win brings the trophy
      const payout = payouts.find((p) => p.guestId === seat.guestId);
      if (payout) {
        const progress = seat.progress;
        progress.money += payout.coins;
        progress.addStat("contests");
        if (payout.win) {
          progress.addStat("contest_wins");
          const trophy = content.contests.trophy;
          if (trophy && !progress.ownedProps.includes(trophy)) {
            progress.ownedProps.push(trophy);
            cup = true;
          }
        }
        this.saveProgress(client.sessionId);
        client.send(Msg.progress, progress.toMessage());
      }
      client.send(Msg.contest, { ...this.contestFor(client.sessionId, now), phase: "over", coins: payout?.coins ?? 0, win: payout?.win ?? false, cup });
    }
    if (payouts.length > 0) console.log(`Contest in ${this.locationId}: ${payouts.length} took part, ${this.contest.standings()[0].name} came first.`);
  }

  private sendContest(now = Date.now()): void {
    for (const client of this.clients) client.send(Msg.contest, this.contestFor(client.sessionId, now));
  }

  /** The `contest` message as this player sees it: the top 3 and their own place (0 = no fish yet). */
  contestFor(sessionId: string, now = Date.now()) {
    const guestId = this.seats.get(sessionId)?.guestId;
    const standings = this.contest.standings();
    const mine = standings.findIndex((e) => e.guestId === guestId);
    return {
      phase: this.contest.phase as string, kind: this.contest.kind, left: Math.max(this.contest.endsAt - now, 0) / 1000, minutes: content.contests.minutes,
      rows: standings.slice(0, 3).map((e, i) => ({ name: e.name, value: e.value, fish: e.fish, mine: i === mine })),
      rank: mine + 1, value: standings[mine]?.value ?? 0, fishers: standings.length,
    };
  }

  /** `title` message: wear the title of an earned achievement ("" = none); everyone sees it. */
  handleTitle(client: Client, data: { title?: unknown }): void {
    const seat = this.seats.get(client.sessionId);
    const player = this.state.players.get(client.sessionId);
    const title = data?.title;
    if (!seat || !player || typeof title !== "string" || (title !== "" && !seat.progress.achievements.includes(title))) return;
    seat.progress.title = title;
    player.title = title;
    this.saveProgress(client.sessionId);
    client.send(Msg.progress, seat.progress.toMessage());
  }

  /** `travel` message: may this player go to `location`? If so the game leaves this room and joins
   *  that location's room (where onJoin checks again, honouring the pass given here). */
  handleTravel(client: Client, data: { location?: unknown; skip?: unknown }, now = Date.now()): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat) return;
    const location = typeof data?.location === "string" ? data.location : "";
    const skip = data?.skip === true && devUnlocksAllowed();
    const reason = location === this.locationId ? "You are already here." : refusalReason(content, location, seat.progress.xp, skip);
    if (reason) {
      client.send(Msg.travelRefused, { location, reason });
      return;
    }
    this.fishing.cancel(client.sessionId);
    this.saveProgress(client.sessionId);
    travelPasses.set(seat.guestId, { location, until: now + TRAVEL_PASS_MS });
    client.send(Msg.travelApproved, { location });
  }

  /** `appearance` message: a new character, checked against data/characters.json and
   *  data/cosmetics.json (only owned clothes), then saved. */
  handleAppearance(client: Client, data: unknown): void {
    const seat = this.seats.get(client.sessionId);
    const player = this.state.players.get(client.sessionId);
    const appearance = checkAppearance(content.characters, data, content.cosmetics);
    if (!seat || !player || !appearance || !wearsOnlyOwned(appearance, seat.progress.owned)) return;
    seat.progress.appearance = appearance;
    this.saveProgress(client.sessionId);
    this.showAppearance(player, appearance, seat.guestId);
    client.send(Msg.progress, seat.progress.toMessage());
  }

  /** Puts a character in the room state; without one yet, a human in a colour picked from the guest id. */
  showAppearance(player: PlayerSchema, appearance: Appearance | null, guestId: string): void {
    const look = appearance ?? {
      species: content.characters.species[0]?.id ?? "human",
      body: parseInt(guestId.slice(0, 2), 16) % Math.max(content.characters.bodyColorCount, 1),
      accent: 0, hat: "", face: "", neck: "", hair: content.characters.hairStyles[0] ?? "", shirt: 0, trousers: 1,
    };
    player.species = look.species;
    player.body = look.body;
    player.accent = look.accent;
    player.hat = look.hat;
    player.face = look.face;
    player.neck = look.neck;
    player.hair = look.hair;
    player.shirt = look.shirt;
    player.trousers = look.trousers;
  }

  /** `buy` message: buys a cosmetic if the player stands at a clothes stall (CosmeticRules), or
   *  fishing gear at a tackle stall (GearRules). */
  handleBuy(client: Client, data: { item?: unknown }): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat) return;
    const gearItem = content.gear.items.get(typeof data?.item === "string" ? data.item : "");
    if (gearItem) {
      this.buyGear(client, seat, gearItem.id);
      return;
    }
    const propItem = content.props.get(typeof data?.item === "string" ? data.item : "");
    if (propItem) {
      if (!areaAt(this.layout, "general_stall", seat.lastX, seat.lastZ)) {
        client.send(Msg.buyRefused, { reason: "Walk up to the General Store to buy." });
        return;
      }
      const reason = propBuyRefusal(propItem, seat.progress.money, seat.progress.ownedProps);
      if (reason) {
        client.send(Msg.buyRefused, { reason });
        return;
      }
      seat.progress.money -= propItem.price;
      seat.progress.ownedProps.push(propItem.id);
      this.saveProgress(client.sessionId);
      client.send(Msg.progress, seat.progress.toMessage());
      client.send(Msg.bought, { item: propItem.id });
      return;
    }
    if (!areaAt(this.layout, "clothes_stall", seat.lastX, seat.lastZ)) {
      client.send(Msg.buyRefused, { reason: "Walk up to the clothes stall to buy." });
      return;
    }
    const id = typeof data?.item === "string" ? data.item : "";
    const item = content.cosmetics.items.get(id);
    const reason = buyRefusal(item, seat.progress.money, seat.progress.owned);
    if (reason || !item) {
      client.send(Msg.buyRefused, { reason });
      return;
    }
    seat.progress.money -= item.price;
    seat.progress.owned.push(item.id);
    this.saveProgress(client.sessionId);
    client.send(Msg.progress, seat.progress.toMessage());
    client.send(Msg.bought, { item: item.id });
  }

  /** `chat` message: checked, then sent to everyone in this room (`chat` with who said it). */
  handleChat(client: Client, data: { text?: unknown }, now = Date.now()): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat) return;
    const check = chatLimiter.check(seat.guestId, data?.text, now);
    if (!check.ok) {
      if (check.reason) client.send(Msg.chatRefused, { reason: check.reason });
      return;
    }
    this.broadcast(Msg.chat, { id: client.sessionId, name: seat.name, text: check.text });
  }

  /** `sell` message: sells the listed fish if the player stands at a fish stall. */
  handleSell(client: Client, data: { uids?: unknown }): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat) return;
    if (!areaAt(this.layout, "stall", seat.lastX, seat.lastZ)) {
      client.send(Msg.sellRefused, { reason: "Walk up to the fish stall to sell." });
      return;
    }
    const uids = Array.isArray(data?.uids) ? data.uids.filter((u): u is number => Number.isInteger(u)).slice(0, MAX_SELL_COUNT) : [];
    const sold = seat.progress.removeFish(uids);
    if (sold.length === 0) return;
    let coins = 0;
    for (const fish of sold) {
      const def = content.fish.get(fish.fishId);
      if (def) coins += sellPrice(def, fish.weightKg, content.settings);
    }
    seat.progress.money += coins;
    seat.progress.addStat("sold_coins", coins);
    this.saveProgress(client.sessionId);
    client.send(Msg.progress, seat.progress.toMessage());
    client.send(Msg.sold, { count: sold.length, coins });
  }

  /** `deliver` message: hands a stall keeper the fish they asked for today (RequestRules), standing
   *  at their stall. Once per keeper per day; `day` is the day the game showed, so a request that
   *  changed at midnight isn't filled by surprise. */
  handleDeliver(client: Client, data: { keeper?: unknown; day?: unknown }, now = new Date()): void {
    const seat = this.seats.get(client.sessionId);
    const keeper = content.requests.keepers.find((k) => k.id === data?.keeper);
    if (!seat || !keeper) return;
    const refuse = (reason: string) => client.send(Msg.deliverRefused, { reason });
    const day = dayNumber(now);
    const request = requestFor(keeper, day, content.allFish(), content.settings, content.requests.coinsFactor);
    if (!request) return;
    if (data?.day !== day) return refuse("There's a new request today.");
    if (!areaAt(this.layout, keeper.id as Parameters<typeof areaAt>[1], seat.lastX, seat.lastZ)) return refuse("Walk up to the stall to hand over fish.");
    const progress = seat.progress;
    if (progress.requestsDone(day).includes(keeper.id)) return refuse("You already helped here today.");
    const uids = handOver(progress.bag, request.fish, request.count);
    if (uids.length === 0) return refuse("You don't have enough of them yet.");
    progress.removeFish(uids);
    const levelBefore = levelFor(progress.xp, content.settings);
    progress.money += request.coins;
    progress.xp += request.xp;
    progress.markRequestDone(day, keeper.id);
    progress.addStat("requests");
    const levelAfter = levelFor(progress.xp, content.settings);
    this.saveProgress(client.sessionId);
    client.send(Msg.progress, progress.toMessage());
    client.send(Msg.delivered, { keeper: keeper.id, coins: request.coins, xp: request.xp, new_level: levelAfter > levelBefore ? levelAfter : 0 });
  }

  buyGear(client: Client, seat: Seat & { progress: PlayerProgress }, id: string): void {
    if (!areaAt(this.layout, "tackle_stall", seat.lastX, seat.lastZ)) {
      client.send(Msg.buyRefused, { reason: "Walk up to the tackle stall to buy." });
      return;
    }
    const progress = seat.progress;
    const item = content.gear.items.get(id)!;
    const reason = gearBuyRefusal(item, progress.money, progress.gear, content.gear);
    if (reason) {
      client.send(Msg.buyRefused, { reason });
      return;
    }
    progress.money -= item.price;
    if (item.kind === "bait") progress.gear.bait[item.id] = (progress.gear.bait[item.id] ?? 0) + item.pack;
    else progress.gear.owned.push(item.id);
    if (item.kind === "bag") progress.capacity = Math.max(progress.capacity, bagCapacity(content.settings, progress.gear, content.gear));
    this.saveProgress(client.sessionId);
    client.send(Msg.progress, progress.toMessage());
    client.send(Msg.bought, { item: item.id });
  }

  /** `pose` message: sitting or an emote, shown to everyone; unknown poses are ignored. */
  handlePose(client: Client, data: { pose?: unknown }): void {
    const player = this.state.players.get(client.sessionId);
    const pose = data?.pose;
    if (!player || typeof pose !== "string" || !POSES.includes(pose)) return;
    // Holding an instrument needs owning it.
    if (pose.startsWith("play_") && !this.seats.get(client.sessionId)?.progress.ownedProps.includes(pose.slice(5))) return;
    player.pose = pose;
  }

  /** `note` message: one note (0 to 7) on the instrument the player is holding; everyone else in
   *  the room hears it (`note` with who and which instrument). At most one every NOTE_MIN_GAP_MS. */
  handleNote(client: Client, data: { n?: unknown }, now = Date.now()): void {
    const seat = this.seats.get(client.sessionId);
    const player = this.state.players.get(client.sessionId);
    const n = data?.n;
    if (!seat || !player || !player.pose.startsWith("play_")) return;
    if (!Number.isInteger(n) || (n as number) < 0 || (n as number) >= NOTE_COUNT) return;
    if (now - (seat.lastNoteAt ?? 0) < NOTE_MIN_GAP_MS) return;
    seat.lastNoteAt = now;
    this.broadcast(Msg.note, { id: client.sessionId, instrument: player.pose.slice(5), n }, { except: client });
  }

  /** `records` message: the record board, as this player sees it (answered with `records`). */
  handleRecords(client: Client, now = Date.now()): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat || now - (seat.lastRecordsAt ?? -RECORDS_MIN_GAP_MS) < RECORDS_MIN_GAP_MS) return;
    seat.lastRecordsAt = now;
    client.send(Msg.records, LocationRoom.recordBook().boardFor(seat.guestId, [...content.fish.keys()]));
  }

  /** `skip` message: a stone thrown from where the player stands, in direction (dx, dz), with the
   *  two presses of the skipping minigame (angle in degrees, throw 0..1). The server rolls the luck,
   *  counts the skips (SkipRules), keeps the player's best and shows the throw to everyone. */
  handleSkip(client: Client, data: SkipData, now = Date.now(), luck = Math.floor(Math.random() * 3) - 1): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat) return;
    const { angle, power, dx, dz } = data ?? {};
    if (![angle, power, dx, dz].every((v) => typeof v === "number" && Number.isFinite(v))) return;
    const length = Math.hypot(dx as number, dz as number);
    if (length < 0.01 || now - seat.lastSkipAt < SKIP_COOLDOWN_MS) return;
    const ux = (dx as number) / length;
    const uz = (dz as number) / length;
    if (!isWater(this.layout, seat.lastX + ux * SKIP_REACH, seat.lastZ + uz * SKIP_REACH)) {
      client.send(Msg.skipRefused, { reason: "Stand at the water's edge to skip stones." });
      return;
    }
    seat.lastSkipAt = now;
    const skips = skipCount(Math.min(Math.max(angle as number, 0), MAX_ANGLE), Math.min(Math.max(power as number, 0), 1), luck);
    const newBest = skips > seat.progress.bestSkips;
    if (newBest) {
      seat.progress.bestSkips = skips;
      this.saveProgress(client.sessionId);
      client.send(Msg.progress, seat.progress.toMessage());
    }
    this.broadcast(Msg.skipped, {
      id: client.sessionId, name: seat.name, skips, new_best: newBest,
      x: seat.lastX, y: seat.lastY, z: seat.lastZ, dx: ux, dz: uz,
    });
  }

  /** `place_prop` message: puts one of the player's props down at (x, z), turned `yaw`. */
  handlePlaceProp(client: Client, data: { prop?: unknown; x?: unknown; z?: unknown; yaw?: unknown }): void {
    const seat = this.seats.get(client.sessionId);
    if (!seat) return;
    const { prop, x, z, yaw } = data ?? {};
    if (typeof prop !== "string" || ![x, z, yaw].every((v) => typeof v === "number" && Number.isFinite(v))) return;
    const [px, pz] = [x as number, z as number];
    const mine = this.props.filter((p) => p.owner === client.sessionId).map((p) => p.prop);
    const nearest = Math.min(Infinity, ...this.props.map((p) => Math.hypot(p.x - px, p.z - pz)));
    const owned = seat.progress.ownedProps.filter((id) => content.props.has(id));
    let reason = content.props.get(prop)?.instrument ? "Play it instead (Props > Play)." : "";
    reason ||= placeRefusal(prop, owned, mine, Math.hypot(px - seat.lastX, pz - seat.lastZ), nearest);
    if (!reason && (!isInBounds(this.layout, px, pz) || isWater(this.layout, px, pz))) reason = "It can't go there.";
    if (!reason && PROP_FREE_AREAS.some((kind) => areaAt(this.layout, kind, px, pz))) reason = "That would be in the way.";
    if (reason) {
      client.send(Msg.propRefused, { reason });
      return;
    }
    this.nextPropKey += 1;
    this.props.push({ key: `p${this.nextPropKey}`, prop, owner: client.sessionId, x: px, z: pz, yaw: yaw as number });
    this.broadcast(Msg.props, { list: this.props });
  }

  /** `pickup_prop` message: takes one of the player's own props back. */
  handlePickupProp(client: Client, data: { key?: unknown }): void {
    const index = this.props.findIndex((p) => p.key === data?.key && p.owner === client.sessionId);
    if (index < 0) return;
    this.props.splice(index, 1);
    this.broadcast(Msg.props, { list: this.props });
  }

  /** `equip` message: use an owned rod or bobber, or a bait the player has ("" bait = none). */
  handleEquip(client: Client, data: { kind?: unknown; item?: unknown }): void {
    const seat = this.seats.get(client.sessionId);
    const player = this.state.players.get(client.sessionId);
    const kind = typeof data?.kind === "string" ? data.kind : "";
    const id = typeof data?.item === "string" ? data.item : "";
    if (!seat || !player || !canUse(seat.progress.gear, kind, id, content.gear)) return;
    const gear = seat.progress.gear;
    if (kind === "rod") gear.rod = id;
    else if (kind === "bobber") gear.bobber = id;
    else gear.baitInUse = id;
    player.bobberStyle = gear.bobber;
    this.saveProgress(client.sessionId);
    client.send(Msg.progress, seat.progress.toMessage());
  }

  /** Accepts a position if it is reachable at dashing speed and inside the location. */
  handleMove(client: Client, data: { x?: unknown; y?: unknown; z?: unknown; yaw?: unknown }, now = Date.now()): boolean {
    const player = this.state.players.get(client.sessionId);
    const seat = this.seats.get(client.sessionId);
    if (!player || !seat) return false;
    const { x, y, z, yaw } = data ?? {};
    if (![x, y, z, yaw].every((v) => typeof v === "number" && Number.isFinite(v))) return false;
    const nx = x as number, ny = y as number, nz = z as number;
    const seconds = Math.max((now - seat.lastMoveAt) / 1000, 0.05);
    const distance = Math.hypot(nx - seat.lastX, nz - seat.lastZ);
    const reachable = distance <= TOP_SPEED * SPEED_LEEWAY * seconds + DISTANCE_LEEWAY;
    if (!reachable || !isInBounds(this.layout, nx, nz) || ny < MIN_Y || ny > MAX_Y) {
      client.send(Msg.moveRejected, { x: seat.lastX, y: seat.lastY, z: seat.lastZ });
      return false;
    }
    seat.lastX = nx;
    seat.lastY = ny;
    seat.lastZ = nz;
    seat.lastMoveAt = now;
    player.x = nx;
    player.y = ny;
    player.z = nz;
    player.yaw = yaw as number;
    return true;
  }
}
