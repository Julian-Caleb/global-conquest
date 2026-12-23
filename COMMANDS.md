| Command | Description |
|---|---|
| `swipl game/main.pl` | Starts SWI-Prolog and loads the Global Conquest game. |
| `startWebServer.` | Serves the connected dashboard at `http://localhost:8000`. |
| `startWebServer(Port).` | Serves the dashboard at the specified local port. |
| `startWebServer(Port, Host).` | Serves the dashboard on the specified network interface and port. Use `localhost` for local access; public deployments should restrict browser commands to the supported game commands. |
| `stopWebServer.` | Stops the local dashboard server. |
| `commands.` | Prints commands available in the current phase, including their arguments and parameter meanings. On desktop, the map's Commands button opens a popup with short descriptions. |
| `startGame.` | Begins a new game and prompts for player count and names in the terminal where it is entered. In the dashboard, enter each response as the next line in the same command box. |
| `terminate.` | Resets the current game state without exiting SWI-Prolog. The dashboard clears its terminal and map; enter `startGame.` to begin again. |
| `takeLocation(Location).` | Claims an empty region during the claim phase. `Location` is a region code such as `af3`. |
| `placeTroops(Location, Count).` | Places `Count` remaining troops in an owned region during troop deployment. |
| `placeAutomatic.` | Randomly distributes all remaining troops among the current player's owned regions. |
| `draft(Location, Count).` | Adds `Count` available troops to an owned region during the play phase. |
| `move(From, To, Count).` | Moves `Count` troops from owned region `From` to owned region `To`, leaving at least 1 troop behind. |
| `attack.` | Starts an attack by choosing a source region, attackers, and an enemy neighbouring target. |
| `risk.` | Takes one random risk card for the active player, once per turn. |
| `listRisk.` | Lists all good and bad risk cards and their effects. |
| `endTurn.` | Ends the active player's turn and passes play to the next player. |
| `checkSelfDetail.` | Displays details of the active player. |
| `checkPlayerDetail(Name).` | Displays details of a named player. `Name` can be typed without quotes. |
| `checkListPlayers.` | Lists all players and their region and troop summaries. |
| `checkRegionDetail(Location).` | Displays a region's owner, troop count, and neighbouring regions. |
| `checkPlayerTerritories(Name).` | Lists a named player's owned regions grouped by continent. |
