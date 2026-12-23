% Main file of the game

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(readutil)).
:- use_module(library(time)).
:- prolog_load_context(directory, GameDirectory),
   directory_file_path(GameDirectory, 'dice.pl', DiceFile),
   directory_file_path(GameDirectory, 'map.pl', MapFile),
   directory_file_path(GameDirectory, 'troops.pl', TroopsFile),
   directory_file_path(GameDirectory, 'turn.pl', TurnFile),
   directory_file_path(GameDirectory, 'risk.pl', RiskFile),
   ensure_loaded(DiceFile),
   ensure_loaded(MapFile),
   ensure_loaded(TroopsFile),
   ensure_loaded(TurnFile),
   ensure_loaded(RiskFile).

% Brief pauses for command and phase transitions
pause_command :-
    sleep(0.5).
pause_transition :-
    sleep(1).

% Game data, filled in by startGame
% turn_order(Names)
:- dynamic turn_order/1.
% player_troops(Name, Count)
:- dynamic player_troops/2.
% phase(Phase): claim, deploy or play
:- dynamic phase/1.
% current_player(Name)
:- dynamic current_player/1.
% region_owner(Region, Name)
:- dynamic region_owner/2.
% region_troops(Region, Count)
:- dynamic region_troops/2.
% moves_made(Count): moves used in the current turn
:- dynamic moves_made/1.
% has_attacked: set once the current player has used their attack
:- dynamic has_attacked/0.
% eliminated(Name): players who are out of the game
:- dynamic eliminated/1.

% Number of troops each player receives, based on the number of players
% starting_troops(PlayerCount, Troops)
starting_troops(2, 24).
starting_troops(3, 16).
starting_troops(4, 12).

% Show a prompt and read one line, with or without a period at the end
% ask(Prompt, Answer)
ask(Prompt, Answer) :-
    write(Prompt),
    flush_output,
    prompt(OldPrompt, ''),
    read_line_to_string(user_input, Line),
    prompt(_, OldPrompt),
    Line \== end_of_file,
    normalize_space(string(Trimmed), Line),
    (   string_concat(Text, ".", Trimmed)
    ->  normalize_space(string(Answer), Text)
    ;   Answer = Trimmed
    ).

% Keep asking until the number of players is between 2 and 4
% ask_player_count(Count)
ask_player_count(Count) :-
    ask('Input the number of players: ', Answer),
    (   number_string(Number, Answer),
        starting_troops(Number, _)
    ->  Count = Number
    ;   write('This game can only be played by 2 to 4 players.'), nl, nl,
        ask_player_count(Count)
    ).

% Ask the name of players I up to Count, rejecting empty and repeated names
% ask_names(I, Count, NamesCurrent, Names)
ask_names(I, Count, Names, Names) :-
    I > Count, !.
ask_names(I, Count, Acc, Names) :-
    format(atom(Prompt), 'Input player ~w\'s name: ', [I]),
    ask(Prompt, Answer),
    atom_string(Name, Answer),
    (   Name == ''
    ->  write('The name cannot be empty.'), nl,
        ask_names(I, Count, Acc, Names)
    ;   memberchk(Name, Acc)
    ->  write('That name is already taken.'), nl,
        ask_names(I, Count, Acc, Names)
    ;   append(Acc, [Name], NewAcc),
        Next is I + 1,
        ask_names(Next, Count, NewAcc, Names)
    ).

% Every player throws the dice, the highest total goes first.
% Players with the same total throw again to settle their order.
% decide_order(Names, Order)
decide_order([Name], [Name]) :- !.
decide_order(Names, Order) :-
    maplist(throw_for, Names, Results),
    sort(1, @>=, Results, Sorted),
    group_pairs_by_key(Sorted, Groups),
    maplist(settle_group, Groups, Ordered),
    append(Ordered, Order).

% Throw the dice for one player and announce the result
% throw_for(Name, Total-Name)
throw_for(Name, Total-Name) :-
    roll_dice(Total),
    format('~w threw the dice and got ~w.~n', [Name, Total]).

% Order the players who got the same total
% settle_group(Total-Names, Order)
settle_group(_-[Name], [Name]) :- !.
settle_group(Total-Names, Order) :-
    atomic_list_concat(Names, ', ', Tied),
    format('~nTie at ~w between ~w. Throwing again.~n', [Total, Tied]),
    decide_order(Names, Order).

% Give every player their starting troops
% give_troops(Names, PlayerCount)
give_troops(Names, PlayerCount) :-
    starting_troops(PlayerCount, Troops),
    forall(member(Name, Names), assertz(player_troops(Name, Troops))),
    format('Each player received ~w troops.~n', [Troops]).

% Register the players, decide the turn order, hand out the troops,
% and start claiming regions
% startGame
startGame :-
    reset_risks,
    retractall(turn_order(_)),
    retractall(eliminated(_)),
    retractall(player_troops(_, _)),
    retractall(phase(_)),
    retractall(region_owner(_, _)),
    retractall(region_troops(_, _)),
    ask_player_count(Count),
    ask_names(1, Count, [], Names),
    nl,
    decide_order(Names, Order),
    assertz(turn_order(Order)),
    atomic_list_concat(Order, ' - ', OrderText),
    Order = [Starter|_],
    format('~nTurn order: ~w~n~w goes first.~n~n', [OrderText, Starter]),
    give_troops(Order, Count),
    nl,
    create_map,
    pause_transition,
    start_claiming.

% Show the commands available in the current game phase
% commands
commands :-
    phase(Phase), !,
    format('~nCommands available this turn (~w):~n', [Phase]),
    phase_commands(Phase).
commands :-
    format('~nCommands available:~n', []),
    print_inspection_commands,
    print_general_commands.

phase_commands(claim) :-
    write('- takeLocation(Location). Location: an unclaimed region code (case-insensitive).'), nl,
    print_inspection_commands,
    print_general_commands.
phase_commands(deploy) :-
    write('- placeTroops(Location, Count). Location: one of your regions; Count: positive troops to place.'), nl,
    write('- placeAutomatic. Distribute all remaining troops randomly.'), nl,
    print_inspection_commands,
    print_general_commands.
phase_commands(play) :-
    current_player(Player),
    (   player_troops(Player, Remaining),
        Remaining > 0
    ->  write('- draft(Location, Count). Location: one of your regions; Count: positive troops to place, up to your reserve.'), nl
    ;   true
    ),
    (   moves_made(Moves),
        max_moves(MaxMoves),
        Moves < MaxMoves,
        region_owner(From, Player),
        region_owner(To, Player),
        From \== To
    ->  write('- move(From, To, Count). From/To: two different regions you own; Count: positive troops, leaving at least 1 at From.'), nl
    ;   true
    ),
    (   can_attack_from(Player, _)
    ->  write('- attack. Start an interactive attack.'), nl,
        write('- attack(From, Count, To, Guards). From/To: source and enemy target; Count: attackers; Guards: troops left in a conquered region (dashboard).'), nl
    ;   true
    ),
    (   \+ has_taken_risk
    ->  write('- risk. Draw one risk card this turn.'), nl
    ;   true
    ),
    write('- endTurn. End your turn.'), nl,
    print_inspection_commands,
    print_general_commands.
phase_commands(over) :-
    print_inspection_commands,
    print_general_commands.
phase_commands(_) :-
    print_inspection_commands,
    print_general_commands.

print_inspection_commands :-
    write('- checkRegionDetail(Location). Location: a region code.'), nl,
    write('- checkSelfDetail. Show your player details.'), nl,
    write('- checkListPlayers. Show all players.'), nl,
    write('- checkPlayerDetail(Name). Name: a player name.'), nl,
    write('- checkPlayerTerritories(Name). Name: a player name.'), nl,
    write('- listRisk. List the risk cards.'), nl.

print_general_commands :-
    write('- commands. Show commands available in the current phase.'), nl,
    write('- startGame. Start or restart a game.'), nl,
    write('- terminate. Reset the game.'), nl.

% Delete the current game and return to the ready state
% terminate
terminate :-
    delete_game,
    write('Game reset. Enter startGame. to start a new game.'), nl.

% Forget everything about the current game
delete_game :-
    reset_risks,
    retractall(turn_order(_)),
    retractall(eliminated(_)),
    retractall(player_troops(_, _)),
    retractall(phase(_)),
    retractall(current_player(_)),
    retractall(region_owner(_, _)),
    retractall(region_troops(_, _)),
    retractall(moves_made(_)),
    retractall(has_attacked),
    retractall(map_regions(_)).

:- prolog_load_context(directory, GameDirectory),
   directory_file_path(GameDirectory, '..', RepositoryDirectory),
   directory_file_path(RepositoryDirectory, 'web.pl', WebFile),
   ensure_loaded(WebFile).