# Traffic Light UI enhancer

A Transport Fever 3 mod that improves the traffic light phase editor at crossings.

![Cover](_metadata/0.png)

## Features

- **Reorder phases:** move a phase up or down instead of deleting and re-adding it.
- **Insert below:** add a new phase (all lanes red) directly below any existing phase.
- **Rename phases:** custom names are shown in the phase list (`#1: My name`).
- **Exact durations:** Duration and Min. Duration use whole-number inputs with +1/-1 buttons instead of sliders.
  Min. Duration is capped at the phase duration and only editable when skipping is allowed.
- **Copy & paste phases:** copy the phase setup (lanes, durations, skipping, names) of one intersection and paste it onto
  another. Lanes are matched by road direction, so the target may be rotated or have different lane numbering, but it
  needs the same number of roads. Unmatched lanes and crosswalks stay red. The clipboard is kept until the game is
  restarted.
- **Add/update red phases:** one click (below Copy / Paste) sets every red phase (all lanes and crosswalks red) to the
  configured name, duration and skipping (plus Min. Duration when skipping is allowed; otherwise Min. Duration is only
  lowered to fit), and inserts a red phase after every phase
  that is not already followed by one, so clicking again changes nothing. Name, duration, "Allow Skipping" and (only when
  skipping is allowed) Min. Duration are set per savegame via the gear button next to it (defaults: "Red phase" /
  "Rotphase", 2 s, no skipping, 0 s).
- **Fixed "Set All to Red":** only the phase whose button was clicked turns red. In the base game it changed the
  selected phase and overwrote every other phase with a copy of the clicked one.

## Settings

- **Debug log** (mod parameter, off by default): writes diagnostic lines to `stdout.txt`, e.g. how copy & paste matched
  the roads and crosswalks of an intersection.

- **Red phase duration / Red phase: allow skipping / Red phase min. duration** (mod parameters, 2 s / off / 0 s): defaults for "Add/update red phases". Once
  changed in the traffic light window, the savegame's own values win over these parameters.

## Known limitations

- **Phase names are lost when the mod is removed.** Names are stored in the savegame by the mod's game script.
  Loading a save without the mod drops that state (`Removing entity … for GameScript …/phase_names.gs which is no
  longer available` in `stdout.txt`); re-adding the mod does not bring the names back. The same applies to the red phase settings. Phase order, durations and
  all other settings are stored in the game's own traffic light data and stay intact.

## Installation

- **mod.io:** subscribe in the in-game mod browser.
- **Local:** copy `mod.json`, `strings.json`, `_content.json`, `_metadata/` and `content/` into a folder in the mod directory of the game and enable the mod.
