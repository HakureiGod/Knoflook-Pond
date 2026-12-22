# Protocol

Every message between the game and the server, one row each. Names live in
`client/core/net/protocol.gd` and `server/src/protocol.ts`; the room state layout in
`client/core/net/location_schema.gd` and `server/src/schema/LocationState.ts`.

Protocol version: **16** (2: fishing; 3: saved progress, selling, takeover; 4: travel; 5: chat; 6: characters; 7: clothes; 8: gear; 9: weather; 10: sitting and emotes; 11: stone skipping; 12: props; 13: instruments; 14: record board; 15: daily requests; 16: achievements). Bump it on both sides when a message or the state changes in a way an
older game can't handle; the server then refuses older games with "please update".

## Joining

The game joins the room `location` with these options. Players asking for the same `location`
share a room (up to 50 players).

| Option | Type | Rule |
| --- | --- | --- |
| `location` | string | A built location from `locations.json` (refused: 4005), whose level the player has reached, or with a travel pass for it from an approved `travel` (refused: 4006) |
| `name` | string | 3 to 16 letters, numbers and spaces, no slurs (refused: 4002) |
| `guestKey` | string | 16 to 64 of `A-Z a-z 0-9 _ -`, a secret made once per device (refused: 4004). Joining again with a key that is already online takes over: the older connection gets `kicked` and is closed (code 4000, a normal leave), and the new one continues with the same progress. |
| `protocol` | number | Must equal the server's protocol version (refused: 4001) |

## Room state (everyone in the room sees it)

| Field | Type | Meaning |
| --- | --- | --- |
| `players` | map of player | Everyone here, by session id |
| `players.*.name` | string | Display name |
| `players.*.x`, `y`, `z` | number | Position (feet), metres |
| `players.*.yaw` | number | Facing, radians (the player visual's `rotation.y`) |
| `players.*.hair`, `.shirt`, `.trousers` | string, uint8, uint8 | Hairstyle id and cloth colours from `characters.json`, for types that are `dressed` (since version 17) |
| `players.*.species` | string | Character type from `characters.json` (human, garlic, cat, frog, fox, dog, wolf, bird) |
| `players.*.body`, `accent` | uint8 | Indexes into `characters.json`'s body and accent palettes |
| `players.*.fishing` | uint8 | 0 not fishing, 1 bobber out, 2 a fish is biting, 3 reeling in |
| `players.*.bobberX`, `bobberZ` | number | Where their bobber is, while fishing |
| `players.*.hat`, `face`, `neck` | string | Cosmetic item ids from `cosmetics.json` they wear ("" = nothing) |
| `players.*.bobberStyle` | string | The bobber they use, from `gear.json` (others draw it in its colour) |
| `players.*.pose` | string | Sitting or an emote (version 10): `wave`, `cheer`, `dance`, `nap`, `sit_log`, `sit_bench`, `sit_edge`, `play_guitar`, `play_ocarina`, `crouch`, `dash`, `catch` (showing off a caught fish), or "" when standing |
| `players.*.title` | string | The achievement whose title they wear (version 16), "" = none |
| `timeOfDay` | number | Hours since midnight, from the server's world clock (updated every second) |
| `weather` | string | `clear`, `cloudy`, `rain` or `fog` (version 9), from `WeatherRules` with the server's seed and world time, updated every second. In rain, fish with the `rain` condition can bite. |
| `requestDay` | number | Which day it is for the daily requests (version 15): whole days since 1 January 1970 on the server's calendar, so it changes at the server's midnight. |

## Messages

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `move` | game → server | `{x, y, z, yaw}` | About 10 per second while moving, 1 per second while still. Accepted if reachable at dashing speed (8.75 m/s, with leeway) and inside the location. |
| `move_rejected` | server → game | `{x, y, z}` | The last accepted position; the game puts the player back there. |
| `ping` | game → server | `{t}` | Every 2 seconds, `t` = the game's clock in ms. |
| `pong` | server → game | `{t}` | The same `t`, so the game can show the round trip. |

| `probe` | server → game | `{t}` | Every 3 seconds; the game answers at once so the server knows the round trip. |
| `probe_reply` | game → server | `{t}` | The same `t`. |

### Fishing

The server keeps the secrets (which fish, how heavy, when it bites) and decides every step.
The player's bag, coins and XP online live on the server, saved per player (one JSON file each in
`server/saves/`, right after every catch or sale and on leaving); `progress` tells the game what
they are.

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `cast` | game → server | `{spot, x, z}` | Bobber landed at (x, z). Refused unless the player stands in fishing spot `spot`, (x, z) is water on the layout's water map, and it is within 12 m (11 m cast plus leeway). |
| `cast_refused` | server → game | `{reason}` | The game shows the reason and reels in. |
| `bite` | server → game | `{window_ms}` | A fish bites now. `window_ms` includes the bobber's bonus (`GearRules`). |
| `hook` | game → server | `{}` | In time if it arrives within `window_ms` + the player's round trip + 100 ms (the allowance is capped at 600 ms). Too late counts as a miss. |
| `bite_missed` | server → game | `{}` | The fish got away; another will bite on the same cast. |
| `reel_started` | server → game | `{seed, zoneSize, fishSpeed, retargetMinTicks, retargetMaxTicks, fillPerSecond, drainPerSecond}` | The reel fight starts with this challenge (`ReelSim`). |
| `reel` | game → server | `{toggles}` | Ticks where the reel button changed. Replayed with `ReelSim`; lost if the fight would have ended faster than real time allows (400 ms leeway) or the presses are invalid. No answer within 65 s also loses. |
| `progress` | server → game | `{money, xp, inventory: {capacity, next_uid, fish: [{uid, fish_id, weight_kg, caught_at}]}}` | The player's bag, coins and XP, in the layout of the game's `PlayerState`. Sent on joining and before every `catch_result`. |
| `catch_result` | server → game | `{landed, fish_id, weight_kg, uid, released_bag_full, xp_gained, new_level}` | How the fight ended (`landed: false` has no other fields). |
| `cancel_cast` | game → server | `{}` | Stops fishing (reeling in early). |
| `caught` | server → everyone | `{id, name, fish_id, weight_kg, rarity}` | Someone landed a fish; others show it above them, and announce rare and legendary ones. |

### Selling and connection

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `sell` | game → server | `{uids}` | Sells those fish from the bag. Refused unless the player stands in a stall area; unknown uids are ignored; prices from the server's data. |
| `sold` | server → game | `{count, coins}` | After a `progress` with the new bag and coins. |
| `sell_refused` | server → game | `{reason}` | Shown to the player. |
| `kicked` | server → game | `{reason}` | Sent just before closing a connection replaced by a newer join; the game shows the reason and returns to the menu instead of reconnecting. |

### Travel

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `travel` | game → server | `{location, skip}` | May the player go there? Checked with `TravelRules` (level, built). `skip` (Shift+E in development builds) is only honoured by a server started with `KP_DEV_UNLOCKS=1`. |
| `travel_refused` | server → game | `{location, reason}` | Shown to the player. |
| `travel_approved` | server → game | `{location}` | Progress is saved and a 30-second travel pass is given for that location. The game leaves this room and joins `location`'s room. |

### Chat

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `chat` | game → server | `{text}` | Tidied (control characters and extra spaces removed), then refused if empty, over 120 characters, sooner than 1 second after the last message, the 6th within 10 seconds, or containing a blocked word (checked word by word, also with look-alike digits and spaced-out letters). |
| `chat` | server → everyone | `{id, name, text}` | Everyone in the room (the sender too) shows it in the log and as a speech bubble above `id`. |
| `chat_refused` | server → game | `{reason}` | Shown to the sender. |

## Characters (version 6) and clothes (version 7)

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `appearance` | game → server | `{species, body, accent, hat, face, neck, hair, shirt, trousers}` | Checked against `characters.json` (unknown type or colour index: ignored). A worn item that isn't an item for that slot becomes ""; wearing one the player doesn't own ignores the whole change. An unknown `hair` (a hairstyle id) or `shirt`/`trousers` (indexes into `cloth_colors`) becomes the standard one. Saved with the player's progress and shown to everyone through the `players.*` fields. |
| `buy` | game → server | `{item}` | Buys a cosmetic. Refused unless the player stands in a `clothes_stall` area, then checked with `CosmeticRules` (known, not a starter, not owned, enough coins). |
| `bought` | server → game | `{item}` | After a `progress` with the new coins and `owned_cosmetics`. |
| `buy_refused` | server → game | `{reason}` | Shown to the player. |

## Sitting and emotes (version 10)

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `pose` | game → server | `{pose}` | One of the poses above; shown to everyone through `players.*.pose`. Anything else is ignored. Where the player sits comes from their normal `move` messages. |

## Props (version 12)

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `buy` | game → server | `{item}` | Also buys props (data/props.json) when standing at the General Store (`general_stall` area); one of each. `progress` carries `owned_props`. |
| `place_prop` | game → server | `{prop, x, z, yaw}` | Puts one of the player's props down. Checked with `PropRules` (owned, not already out, at most 3 out, within 3 m of the player, 1.2 m from other props), then: inside the bounds, not in water, not on a stall or signpost. |
| `pickup_prop` | game → server | `{key}` | Takes one of the player's own props back. |
| `prop_refused` | server → game | `{reason}` | Shown to the player. |
| `props` | server → everyone in the room | `{list: [{key, prop, owner, x, z, yaw}]}` | Every prop out in this place (owner = session id). Sent on join and after every change. A player's props go back in their bag when they leave the room. |

## Instruments (version 13)

Guitar and ocarina are props with `"instrument": true` (bought like props, never put down: `place_prop` refuses them). Holding one is a pose, `play_guitar` or `play_ocarina`, accepted only if the player owns that instrument.

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `note` | game → server | `{n}` | Note 0 to 7 (a major scale) on the instrument the player is holding. Ignored unless holding one, and more than one every 60 ms. |
| `note` | server → everyone else in the room | `{id, instrument, n}` | Someone played a note. Games play it quieter the further away it is and float a music note above the player. The player who played it isn't sent it (they heard it already). |

## Record board (version 14)

| Message | Direction | Data | Meaning |
|---|---|---|---|
| `records` | game → server | `{}` | Asks for the record board (the board at Forest Pond). At most once a second per player. |
| `records` | server → game | `{fish, kinds, skips, caught, players, me}` | The board as this player sees it, built by RecordRules (`core/rules/record_rules.gd` = `rules/recordRules.ts`) from every saved player: `fish` is `[{fish, kg, name, mine}]` (the heaviest of each kind and who caught it), `kinds`/`skips`/`caught` are the top 10 `[{name, value, mine}]`, `players` how many players the board knows, `me` the player's own `{kinds, skips, caught: {rank, value}, fish_records}` (rank 0 = not on the list yet). Only names are sent, never guest keys. |

The server reads everyone's records from the saves when it starts and updates a player's whenever their progress is saved.

## Daily requests (version 15)

Each stall keeper asks for one kind of fish a day. Nobody sends the requests: game and server both work them out from `requestDay` and `data/requests.json` (RequestRules, `core/rules/request_rules.gd` = `rules/requestRules.ts`).

| Message | Direction | Data | Meaning |
|---|---|---|---|
| `deliver` | game → server | `{keeper, day}` | Hands today's fish to this keeper (`stall`, `general_stall`, `tackle_stall` or `clothes_stall`). `day` is the day the game showed. |
| `delivered` | server → game | `{keeper, coins, xp, new_level}` | Done, after a `progress` with the new bag, coins and XP. `new_level` is 0 unless the player levelled up. |
| `deliver_refused` | server → game | `{reason}` | Not at that stall, not enough fish, already done today, or the day has changed. |

The server takes the lightest fish of that kind. `progress` also carries `requests`: `{day, done: [keeper]}`.

## Achievements (version 16)

The list is `data/achievements.json`; AchievementRules (`core/rules/achievement_rules.gd` = `rules/achievementRules.ts`) says how far a player is. The server hands them out whenever it saves a player's progress, and on joining (for progress from before they existed), together with their reward item.

| Message | Direction | Data | Meaning |
|---|---|---|---|
| `achieved` | server → game | `{ids}` | Newly earned. Comes just before a `progress` that includes them. |
| `title` | game → server | `{title}` | Wear the title of this earned achievement (its id, "" = none). Unearned ones are ignored. |

`players.*.title` is the achievement id whose title that player wears. `progress` also carries `achievements` (ids), `title` and `stats` (`night_fish`, `rain_fish`, `requests`, `sold_coins`: counters that nothing else keeps).

## Fishing contests

Each room runs its own contest from `data/contests.json` (`systems/contest.ts`): every half hour on the server's clock, 10 minutes long, announced a minute before. Every fish landed in that room counts. Offline there are none.

| Message | Direction | Data | Meaning |
|---|---|---|---|
| `contest` | server → game | `{phase, kind, left, minutes, rows: [{name, value, fish, mine}], rank, value, fishers, coins?, win?, cup?}` | Sent on joining (if there is one), when it's announced (`phase` "soon"), begins ("on"), when the standings change, and when it ends ("over"). `kind` is `biggest` (`value` = kg) or `most` (`value` = number of fish); `left` is seconds until the phase ends; `rows` the top 3; `rank` 0 = no fish yet. "over" adds the prize, after a `progress` with the coins; `cup` = this win brought the golden cup. |

Only players still in the room at the end count. With at least two people fishing, the first gets a win and the golden cup. `progress.stats` counts `contests` and `contest_wins`.

## Playing on another device

The guest key is the character. A code hands it to another device, so both play as the same character (joining on one takes over from the other, as always). Codes are kept in the server's memory only (`systems/moveCodes.ts`): 8 letters and digits, used once, for 10 minutes.

| Message | Direction | Data | Meaning |
|---|---|---|---|
| `move_code` | game → server | `{key}` | Asks for a code. `key` is the player's own guest key (the server only remembers its hash); anything else is ignored. A new code replaces the last one. |
| `move_code` | server → game | `{code, minutes}` | The code, like `ABCD-2345`. |

The other device joins the room `move` with `{protocol, code}`. A wrong, used or old code is refused (4007). Otherwise it gets one message, `moved` `{key, name, location}`, saves the key and leaves.

## Fish journal

`progress` also carries `journal`: `{fish_id: {count, heaviest_kg, first_at}}` (first_at in Unix seconds), every kind of fish the player has caught, including fish let go because the bag was full. `catch_result` also carries `new_species` (the first of its kind) and `new_record` (heavier than any before). Saves from before the journal start it from the fish in the bag. Older games ignore these fields, so the protocol version stays 11.

## Stone skipping (version 11)

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `skip` | game → server | `{angle, power, dx, dz}` | A stone thrown from where the player stands, towards (dx, dz), with the two presses of the minigame: `angle` in degrees (0 to 45) and `power` (0 to 1). Ignored more than once per 1.5 s. Refused unless the ground 2.5 m ahead is water. The server rolls the luck (-1, 0 or +1) and counts the skips with `SkipRules`. A new best is saved and sent in `progress` (`best_skips`) first. |
| `skip_refused` | server → game | `{reason}` | Shown to the player. |
| `skipped` | server → everyone in the room | `{id, name, skips, new_best, x, y, z, dx, dz}` | Someone skipped a stone (our own throws too): where from, which way, how many skips, and whether it beat their best. Every game shows the stone. |

## Fishing gear (version 8)

| Message | Direction | Data | What happens |
| --- | --- | --- | --- |
| `buy` | game → server | `{item}` | For a `gear.json` item: refused unless the player stands in a `tackle_stall` area, then checked with `GearRules` (not a starter, not owned, bag upgrades in order, bait box holds `max_bait`, enough coins). Bait adds a pack; a bag upgrade raises the bag size. Answered like clothes: `progress`, then `bought` or `buy_refused`. |
| `equip` | game → server | `{kind, item}` | Use an owned rod or bobber, or a bait the player has (`kind` "bait", `item` "" = no bait). Ignored if not allowed; answered with `progress`. |

`progress` also carries `gear`: `{owned, bait: {id: count}, rod, bobber, bait_in_use}`. Gear changes fishing on the server: the bait in use when casting sets the bite wait and rare-fish chances, and one is used when a fish is hooked (a `progress` follows); the bobber lengthens the hook window; the rod's zone and power are in `reel_started`.

`progress` also carries `owned_cosmetics` (item ids; everyone owns the starter items) and `appearance` (`{species, body, accent, hat, face, neck, hair, shirt, trousers}`, or `null` before the player has made a character; the game then opens the character creator). Until then others see a human in a colour picked from the guest id.

If the connection drops for any other reason, the game rejoins with the same name and guest key
every 2.5 seconds for up to 20 seconds. Nothing is lost but a cast in progress.

The server disconnects a game that sends more than 40 messages per second.
