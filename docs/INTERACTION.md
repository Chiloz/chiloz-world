# Universal Interaction Framework (Gameplay Phase 1)

`public/interact.js` is the one place that decides "what can the player do here". It owns detection, validation, the prompt and the lifecycle.
`public/interactworld.js` holds the adapters that connect the existing world to it. Nothing else scans for interactables any more.

## How it works
1. **Register** static things with `I.register({...})` or dynamic ones with `I.provider({ scan(player) -> [def] })`. Each has `id`, `group`, `kind`, `name`, `pos`, `r`, `actions[]`.
2. **Detect** (10 Hz): flat reach `r`, floor tolerance (`floorTol`, so you cannot use a chair on another storey), optional `facing` cone, and a **wall check** (`los`): the straight line from the player to the target must not cross a solid, except within `ignoreR` of the target (its own body).
3. **Prioritise**: score = distance - 0.9 x how directly you face it - `priority`; the current target is kept unless another is clearly better (0.45 m), so the prompt does not flicker.
4. **Prompt**: one pill per action, name above. E or Z runs action 1, Shift+E / Shift+Z runs action 2, and every pill is tappable (phones show no key hints). While something is in progress the prompt becomes "Stop" / "Get up".
5. **Validate**: each action's `can(ctx)` and every global `gate(fn)` may refuse with a reason (shown as a toast, `refused` event).
6. **Run** `run(ctx)`; return `{ hold: true, onCancel, onDone, until, moveCancel }` to keep it in progress. `ctx.finish()` / `ctx.cancel()` end it. Walking away (`moveCancel`, default 0.6 m), Escape, teleport, removal of the object or `I.cancel()` cancel it and call `onCancel`.
7. **Clean up**: `I.dispose(group)` removes everything a location registered (and cancels an interaction in progress); `I.clear()` removes all. Objects can also hide themselves with `enabled()` (used to switch everything off underground).

## Integration points for the next phases (no edits to interact.js needed)
| Phase | Hook |
|---|---|
| 2 NPC dialogue / social | set `I.services.dialogue = { start(npc, ctx) }`; the resident "Talk" action calls it instead of the built-in chat. Add social actions to the `residents` provider in `interactworld.js` (gift, trade, ask about quest). |
| 3 Inventory & money | set `I.services.inventory / .money`; put prices and item ids in `action.meta`; `I.gate(ctx => has(ctx.meta.requires) \|\| 'You need a key.')` blocks an action; use `onDone` / the `done` event to take or give items. Collectibles: `kind: 'item'`, action `Pick up`, `run` adds to the inventory and calls `h.remove()`. |
| 4 Quests & exploration | `I.on('start' \| 'done' \| 'cancel' \| 'refused', e => ...)` carries `{ obj, action }` with `meta`, so a quest can count "talked to X", "opened door Y", "sat 3 times". `quests.js` coins can become `Pick up` interactables. |

## Demonstrations (existing world objects)
* **Door**: the nearest Mini Town house door. Enter / Leave (state-aware label) and Knock, with a short blink transition.
* **Chair**: every sit/bed/lounger/bar/gym/braai hotspot of the hotel and the coffee shop (`actions.js` behaviour unchanged, now wall-checked).
* **NPC**: the nearest resident: Talk (existing AI chat) and Wave.

## Not done in Phase 1
* Hinged, closable door objects (open/close with a collider). The framework supports the state and the collider hook; the existing houses only have a painted door, so a real door needs a new asset in a later step.
* Computers, TVs, lifts as registered interactables: the hotel lift keeps its own Q/E panel for now; register it the same way when Phase 2 or 3 needs it.
