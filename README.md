<div align="center">

# 🌍 Global Conquest

*A command-line strategy game inspired by Risk. Claim the world, deploy your troops, move across your territories, take risks, and conquer every region.*

</div>

<br>

## 🎯 Purpose of the project

This project is intended to:

- 🧠 Practice declaratives programming through a turn-based strategy game with Prolog.

---

## 🗂️ Project layout

- 📂 `game/` — contains the Prolog game rules:
  - `main.pl` — starts the game and manages players, setup, and cleanup.
  - `map.pl` — defines continents, regions, map layout, and neighbours.
  - `troops.pl` — handles region claiming and initial troop deployment.
  - `turn.pl` — handles turns, drafting, movement, attacks, and player details.
  - `dice.pl` — provides dice-roll helpers.
  - `risk.pl` — defines risk cards and their effects.
- 🌐 `web.pl` — serves the local dashboard and connects browser commands to the game.
- 🖥️ `index.html` — responsive game dashboard for desktop and mobile.
- 🐳 `deployment/` — contains the Dockerfile, Render Blueprint, and Prolog startup script.

---

## ▶️ Run the game

> Run `swipl game/main.pl` from the project directory.

At the Prolog prompt, enter:

```prolog
startWebServer.
```

Open `http://localhost:8000` in a browser. The command panel acts as a Prolog terminal: enter `startGame.`, then enter the player count and names in that same command box when prompted. The dashboard displays and updates the map automatically, so there is no `map.` command. You can also use the original SWI-Prolog prompt directly.

---

## 🖥️ Dashboard commands

- Type each Prolog command or prompted response into the same command box. Supported game commands are listed in [COMMANDS.md](COMMANDS.md).
- On desktop, select **Commands** below the territory map to open a popup of the current phase's commands and short descriptions. Run `commands.` in the terminal for the full command and parameter details. The Commands button is hidden on mobile.
- Click a region to insert a phase-appropriate command into the command box.
- The dashboard is served locally by SWI-Prolog and uses the same game state as the Prolog session.
- Run `terminate.` to reset the game without exiting SWI-Prolog; the dashboard clears its terminal and map. Enter `startGame.` to begin another game.
- Use `stopWebServer.` in Prolog to stop serving the dashboard.

---

## ⚙️ Game mechanics

### 🌐 Map and setup

- The map contains 24 regions across North America, Europe, Asia, South America, Africa, and Australia.
- Two, three, and four players receive 24, 16, and 12 starting troops respectively.
- Players claim empty regions in turn; claiming a region places 1 troop there.
- After every region is claimed, each player distributes their remaining troops.
- Use `placeAutomatic.` to distribute remaining troops randomly among owned regions.

### 🪖 Turns and reinforcements

- At the start of a turn, a player receives reinforcements based on all owned regions:
  - North America: 3 troops
  - Europe: 3 troops
  - Asia: 5 troops
  - South America: 2 troops
  - Africa: 2 troops
  - Australia: 1 troop
- Players can draft troops with `draft(Location, Count).`.
- Each player can make at most 3 successful troop moves per turn with `move(From, To, Count).`.
- A move must leave at least 1 troop behind in the source region.
- End the turn with `endTurn.`.

### ⚔️ Attacks

- Attack with `attack.`.
- A region can attack only if it has more than 1 troop and borders an enemy region.
- The target cannot be protected by a ceasefire.
- Each side rolls 1 six-sided die per troop involved.
- The defender wins ties.
- If the attacker wins, they choose guards for the conquered region.
- Each player can attack once per turn.

### ⚠️ Risks

- Take one random risk per turn with `risk.`.
- Seven out of ten risks are good; three are bad.
- Use `listRisk.` to view all risk names and descriptions.
- Risk effects can add troops, protect regions, change dice rolls, cause troop loss, or end a turn immediately.

### 🏆 Winning

- A player who owns every region wins immediately.
- A player with no regions left is eliminated and loses all undeployed troops.

---

## 🤖 AI usage

Copilot assisted with generating:

- README and command documentation
- Code understanding and project structure summaries
- User Interface and deployment

---

<sub>Inspired by IF2121 Computational Logic - Project #1</sub>
