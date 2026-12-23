% Player turns during the game

:- use_module(library(lists)).
:- use_module(library(apply)).

% Additional troops for each region owned, based on its continent
% troop_bonus(ContinentCode, Troops)
troop_bonus(na, 3).
troop_bonus(eu, 3).
troop_bonus(as, 5).
troop_bonus(sa, 2).
troop_bonus(af, 2).
troop_bonus(au, 1).

% Begin a player's turn and give them their additional troops
% start_turn(Player)
start_turn(Player) :-
    set_turn(play, Player),
    retractall(moves_made(_)),
    assertz(moves_made(0)),
    retractall(has_attacked),
    start_turn_risks(Player),
    additional_troops(Player, Base),
    risk_bonus(Player, Base, Bonus, Note),
    retract(player_troops(Player, Old)),
    New is Old + Bonus,
    assertz(player_troops(Player, New)),
    troop_word(Bonus, Word),
    format('~w\'s turn.~n', [Player]),
    write(Note),
    format('~w received ~w additional ~w.~n', [Player, Bonus, Word]),
    pause_transition.

% Add up the bonus of every region the player owns
% additional_troops(Player, Total)
additional_troops(Player, Total) :-
    findall(Bonus,
            ( region_owner(Region, Player),
              region(Continent, Region),
              troop_bonus(Continent, Bonus) ),
            Bonuses),
    sum_list(Bonuses, Total).

% Finish the current turn and pass it to the next player
% endTurn
endTurn :-
    \+ phase(play), !,
    write('You cannot end a turn right now.'), nl.
endTurn :-
    current_player(Player),
    format('~w ended their turn.~n~n', [Player]),
    end_turn_risks(Player),
    pause_transition,
    next_player(Player, Next),
    start_turn(Next).

% Put some of your additional troops on one of your regions
% draft(Location, Count)
draft(_, _) :-
    \+ phase(play), !,
    write('You cannot draft troops right now.'), nl.
draft(Location, Count) :-
    current_player(Player),
    (   \+ region_code(Location, _)
    ->  write('That region does not exist.'), nl
    ;   region_code(Location, Region),
        \+ region_owner(Region, Player)
    ->  write('You don\'t own this region.'), nl
    ;   \+ ( integer(Count), Count > 0 )
    ->  write('The number of troops must be a positive whole number.'), nl
    ;   region_code(Location, Region),
        deploy_draft(Player, Region, Count)
    ).

% Deploy the troops if the player has enough, then show the totals
% deploy_draft(Player, Region, Count)
deploy_draft(Player, Region, Count) :-
    troop_word(Count, Word),
    format('~w deploys ~w additional ~w in ~w.~n~n', [Player, Count, Word, Region]),
    player_troops(Player, Left),
    (   Count > Left
    ->  write('You don\'t have enough troops.'), nl,
        write('Draft cancelled.'), nl, nl
    ;   retract(player_troops(Player, Left)),
        NewLeft is Left - Count,
        assertz(player_troops(Player, NewLeft)),
        retract(region_troops(Region, Old)),
        New is Old + Count,
        assertz(region_troops(Region, New))
    ),
    region_troops(Region, Total),
    player_troops(Player, Remaining),
    format('Total troops in ~w~t~30|: ~w~n', [Region, Total]),
    format('Additional troops left~t~30|: ~w~n', [Remaining]),
    pause_command.

% Number of moves allowed in one turn
% max_moves(Count)
max_moves(3).

% Move troops between two of your regions, leaving at least 1 behind
% move(From, To, Count)
move(_, _, _) :-
    \+ phase(play), !,
    write('You cannot move troops right now.'), nl.
move(_, _, _) :-
    moves_made(Made), max_moves(Max), Made >= Max, !,
    format('You have already moved ~w times this turn.~n', [Max]).
move(From, To, Count) :-
    current_player(Player),
    (   \+ ( region_code(From, _), region_code(To, _) )
    ->  write('That region does not exist.'), nl
    ;   region_code(From, Source),
        region_code(To, Target),
        \+ ( region_owner(Source, Player), region_owner(Target, Player) )
    ->  write('You don\'t own this region.'), nl
    ;   region_code(From, Region), region_code(To, Region)
    ->  write('Choose two different regions.'), nl
    ;   \+ ( integer(Count), Count > 0 )
    ->  write('The number of troops must be a positive whole number.'), nl
    ;   region_code(From, Source),
        region_code(To, Target),
        move_troops(Player, Source, Target, Count)
    ).

% Only a successful move counts towards the limit
% move_troops(Player, Source, Target, Count)
move_troops(Player, Source, Target, Count) :-
    troop_word(Count, Word),
    format('~w moves ~w ~w from ~w to ~w.~n', [Player, Count, Word, Source, Target]),
    region_troops(Source, SourceOld),
    (   Count >= SourceOld
    ->  nl,
        write('You don\'t have enough troops.'), nl,
        write('Move cancelled.'), nl
    ;   region_troops(Target, TargetOld),
        SourceNew is SourceOld - Count,
        TargetNew is TargetOld + Count,
        retract(region_troops(Source, SourceOld)),
        assertz(region_troops(Source, SourceNew)),
        retract(region_troops(Target, TargetOld)),
        assertz(region_troops(Target, TargetNew)),
        retract(moves_made(Made)),
        NewMade is Made + 1,
        assertz(moves_made(NewMade)),
        format('Total troops in ~w: ~w~n', [Source, SourceNew]),
        format('Total troops in ~w: ~w~n', [Target, TargetNew]),
        pause_command
    ).

% Attack a neighbouring enemy region, only once per turn
% attack
attack :-
    \+ phase(play), !,
    write('You cannot attack right now.'), nl.
attack :-
    has_attacked, !,
    write('You have already attacked this turn.'), nl.
attack :-
    current_player(Player),
    \+ can_attack_from(Player, _), !,
    write('None of your regions can attack. You need more than 1 troop next to an enemy without a ceasefire.'), nl.
attack :-
    current_player(Player),
    format('~w is attacking.~n~n', [Player]),
    choose_source(Player, Source),
    format('~w is getting ready to attack.~n~n', [Source]),
    choose_attackers(Source, Count),
    troop_word(Count, Word),
    format('~w sends ~w ~w to attack.~n~n', [Player, Count, Word]),
    choose_target(Player, Source, Target),
    assertz(has_attacked),
    battle(Player, Source, Count, Target).

% A region can attack if it has more than 1 troop and an enemy neighbour
% can_attack_from(Player, Region)
can_attack_from(Player, Region) :-
    region_owner(Region, Player),
    region_troops(Region, Troops),
    Troops > 1,
    once(enemy_neighbour(Player, Region, _)).

% An enemy neighbour that is not protected by a ceasefire
% enemy_neighbour(Player, Region, Neighbour)
enemy_neighbour(Player, Region, Neighbour) :-
    any_enemy_neighbour(Player, Region, Neighbour),
    region_owner(Neighbour, Owner),
    \+ protected(Owner).

% any_enemy_neighbour(Player, Region, Neighbour)
any_enemy_neighbour(Player, Region, Neighbour) :-
    region(_, Neighbour),
    adjacent(Region, Neighbour),
    region_owner(Neighbour, Owner),
    Owner \== Player.

% Ask until the player picks a region that can attack
% choose_source(Player, Source)
choose_source(Player, Source) :-
    ask('Choose the region you want to attack from: ', Answer),
    atom_string(Location, Answer),
    (   region_code(Location, Region),
        can_attack_from(Player, Region)
    ->  Source = Region
    ;   region_code(Location, Region),
        region_owner(Region, Player),
        \+ any_enemy_neighbour(Player, Region, _)
    ->  write('You have no enemies in your neighbouring regions. Please choose again.'), nl, nl,
        choose_source(Player, Source)
    ;   region_code(Location, Region),
        region_owner(Region, Player),
        \+ enemy_neighbour(Player, Region, _)
    ->  write('Your neighbouring enemies are protected by a ceasefire. Please choose again.'), nl, nl,
        choose_source(Player, Source)
    ;   write('That region is invalid. Please choose again.'), nl, nl,
        choose_source(Player, Source)
    ).

% At least 1 troop has to stay behind as a guard
% choose_attackers(Source, Count)
choose_attackers(Source, Count) :-
    region_troops(Source, Troops),
    format('In ~w, you have ~w troops.~n', [Source, Troops]),
    Max is Troops - 1,
    (   ask_number('Choose how many troops you want to send: ', 1, Max, Number)
    ->  Count = Number
    ;   write('The number of troops is invalid. Please choose again.'), nl, nl,
        choose_attackers(Source, Count)
    ).

% choose_target(Player, Source, Target)
choose_target(Player, Source, Target) :-
    findall(Region, enemy_neighbour(Player, Source, Region), Targets),
    write('Choose the region that you want to attack.'), nl,
    forall(nth1(I, Targets, Region), format('~w. ~w~n', [I, Region])),
    length(Targets, Max),
    (   ask_number('Choose: ', 1, Max, Number)
    ->  nth1(Number, Targets, Target), nl
    ;   write('Input is invalid. Please choose again.'), nl, nl,
        choose_target(Player, Source, Target)
    ).

% Read a whole number from Min to Max, fail if the answer is anything else
% ask_number(Prompt, Min, Max, Number)
ask_number(Prompt, Min, Max, Number) :-
    ask(Prompt, Answer),
    number_string(Number, Answer),
    integer(Number),
    between(Min, Max, Number).

% Both sides roll one die per troop. The defender wins a tie.
% battle(Attacker, Source, Count, Target)
battle(Attacker, Source, Count, Target) :-
    region_owner(Target, Defender),
    region_troops(Target, Defenders),
    write('The attack has begun.'), nl,
    roll_army(Attacker, Count, attack_die(Attacker), AttackScore),
    roll_army(Defender, Defenders, defend_die(Defender), DefendScore),
    end_drought(Defender),
    pause_transition,
    nl,
    (   AttackScore > DefendScore
    ->  conquer(Attacker, Source, Count, Target)
    ;   repel(Attacker, Source, Count, Defender, Target)
    ).

% Die is the predicate that gives the value of one die for this player
% roll_army(Player, DiceCount, Die, Total)
roll_army(Player, DiceCount, Die, Total) :-
    format('~w~n', [Player]),
    numlist(1, DiceCount, Numbers),
    maplist(roll_and_show(Die), Numbers, Values),
    sum_list(Values, Total),
    format('Total: ~w.~n', [Total]),
    pause_command.

roll_and_show(Die, Number, Value) :-
    call(Die, Value),
    format('Dice ~w: ~w.~n', [Number, Value]).

% The defenders die and the attacking troops are split between both regions
% conquer(Attacker, Source, Count, Target)
conquer(Attacker, Source, Count, Target) :-
    region_owner(Target, Defender),
    format('~w wins! ~w is now owned by ~w.~n', [Attacker, Target, Attacker]),
    choose_guards(Target, Count, Guards),
    finish_conquest(Attacker, Source, Target, Defender, Guards).

% Complete a conquest after the guards have been selected
% finish_conquest(Attacker, Source, Target, Defender, Guards)
finish_conquest(Attacker, Source, Target, Defender, Guards) :-
    region_troops(Source, Old),
    Left is Old - Guards,
    retract(region_owner(Target, _)),
    assertz(region_owner(Target, Attacker)),
    set_troops(Source, Left),
    set_troops(Target, Guards),
    format('~nTotal troops in ~w: ~w.~n', [Source, Left]),
    format('Total troops in ~w: ~w.~n', [Target, Guards]),
    check_loser(Defender),
    check_winner(Attacker),
    pause_command.

% choose_guards(Target, Count, Guards)
choose_guards(Target, Count, Guards) :-
    format(atom(Prompt), 'Choose how many troops will guard ~w (1 - ~w): ', [Target, Count]),
    (   ask_number(Prompt, 1, Count, Number)
    ->  Guards = Number
    ;   write('The number of troops is invalid. Please choose again.'), nl,
        choose_guards(Target, Count, Guards)
    ).

% A player with no regions left has lost and leaves the turn order.
% Their undeployed troops are removed too.
% check_loser(Player)
check_loser(Player) :-
    region_owner(_, Player), !.
check_loser(Player) :-
    retract(turn_order(Order)),
    delete(Order, Player, Remaining),
    assertz(turn_order(Remaining)),
    retractall(player_troops(Player, _)),
    assertz(eliminated(Player)),
    format('~n~w has lost all their regions and troops. ~w is out of the game.~n',
           [Player, Player]).

% A player who owns every region wins and the game is over
% check_winner(Player)
check_winner(Player) :-
    region(_, Region),
    \+ region_owner(Region, Player), !.
check_winner(Player) :-
    retractall(phase(_)),
    assertz(phase(over)),
    format('~n~w has conquered every region and wins the game!~n', [Player]),
    write('Type startGame. to play again.'), nl.

% The attacking troops are lost
% repel(Attacker, Source, Count, Defender, Target)
repel(Attacker, Source, Count, Defender, Target) :-
    format('~w wins! Attack failed.~n~n', [Defender]),
    region_troops(Source, Old),
    Left is Old - Count,
    set_troops(Source, Left),
    region_troops(Target, Defenders),
    format('~w\'s troops in ~w: ~w.~n', [Attacker, Source, Left]),
    format('~w\'s troops in ~w: ~w.~n', [Defender, Target, Defenders]),
    pause_command.

% set_troops(Region, Count)
set_troops(Region, Count) :-
    retractall(region_troops(Region, _)),
    assertz(region_troops(Region, Count)).

% Let capitalised names and region codes be typed without quotes.
% Prolog reads capitalised words as variables, so put the typed atom back.
:- multifile user:expand_query/4.
:- dynamic user:expand_query/4.

user:expand_query(Goal, Goal, Bindings, Rest) :-
    nonvar(Goal),
    Goal =.. [Command, Argument],
    memberchk(Command, [checkPlayerDetail, checkPlayerTerritories]),
    var(Argument),
    select(Name=Variable, Bindings, Rest),
    Variable == Argument, !,
    Argument = Name.

user:expand_query(Goal, Goal, Bindings, Rest) :-
    nonvar(Goal),
    Goal =.. [takeLocation, Argument],
    var(Argument),
    select(Name=Variable, Bindings, Rest),
    Variable == Argument, !,
    Argument = Name.

user:expand_query(Goal, Goal, Bindings, Rest) :-
    nonvar(Goal),
    Goal =.. [checkRegionDetail, Argument],
    var(Argument),
    select(Name=Variable, Bindings, Rest),
    Variable == Argument, !,
    Argument = Name.

user:expand_query(Goal, Goal, Bindings, Rest) :-
    nonvar(Goal),
    Goal =.. [placeTroops, Location, _],
    var(Location),
    select(Name=Variable, Bindings, Rest),
    Variable == Location, !,
    Location = Name.

user:expand_query(Goal, Goal, Bindings, Rest) :-
    nonvar(Goal),
    Goal =.. [draft, Location, _],
    var(Location),
    select(Name=Variable, Bindings, Rest),
    Variable == Location, !,
    Location = Name.

user:expand_query(Goal, Goal, Bindings, Rest) :-
    nonvar(Goal),
    Goal =.. [move, From, To, _],
    (   var(From),
        select(FromName=FromVariable, Bindings, AfterFrom),
        FromVariable == From
    ->  From = FromName
    ;   AfterFrom = Bindings
    ),
    (   var(To),
        select(ToName=ToVariable, AfterFrom, Rest),
        ToVariable == To
    ->  To = ToName
    ;   Rest = AfterFrom
    ).

% Show the details of the active player
% checkSelfDetail
checkSelfDetail :-
    current_player(Player), !,
    print_player(Player).
checkSelfDetail :-
    write('The game has not started yet.'), nl.

% Show the details of a certain player
% checkPlayerDetail(Name)
checkPlayerDetail(Name) :-
    (   find_player(Name, Player)
    ->  print_player(Player)
    ;   no_player(Name)
    ).

% Show every player, starting with the active one
% checkListPlayers
checkListPlayers :-
    current_player(Current), !,
    turn_order(Order),
    once(append(Before, [Current|After], Order)),
    append([Current|After], Before, Players),
    forall(member(Player, Players), print_summary(Player, Current)).
checkListPlayers :-
    write('The game has not started yet.'), nl.

% Show the owner, troops and neighbours of a region
% checkRegionDetail(Location)
checkRegionDetail(Location) :-
    region_code(Location, Region), !,
    (   region_owner(Region, Owner) -> true ; Owner = 'None' ),
    (   region_troops(Region, Troops) -> true ; Troops = 0 ),
    findall(Other, ( region(_, Other), adjacent(Region, Other) ), Others),
    atomic_list_concat(Others, ', ', Neighbours),
    print_field('Code', Region),
    print_field('Owner', Owner),
    print_field('Troop Count', Troops),
    print_field('Neighbours', Neighbours).
checkRegionDetail(_) :-
    write('That region does not exist.'), nl.

% Show the regions of a player, grouped by continent
% checkPlayerTerritories(Name)
checkPlayerTerritories(Name) :-
    \+ find_player(Name, _), !,
    no_player(Name).
checkPlayerTerritories(Name) :-
    find_player(Name, Player),
    (   region_owner(_, Player)
    ->  forall(continent(Code, FullName),
               print_territories(Player, Code, FullName))
    ;   format('~w has no regions.~n', [Player])
    ).

% print_territories(Player, ContinentCode, ContinentName)
print_territories(Player, Continent, FullName) :-
    findall(Region,
            ( region(Continent, Region), region_owner(Region, Player) ),
            Owned),
    (   Owned == []
    ->  true
    ;   length(Owned, Count),
        aggregate_all(count, region(Continent, _), Total),
        format('~w (~w/~w)~n', [FullName, Count, Total]),
        forall(member(Region, Owned),
               ( region_troops(Region, Troops),
                 format('~w~t~8|: ~w~n', [Region, Troops]) ))
    ).

% Find a registered player using exact case
% find_player(Name, Player)
find_player(Name, Player) :-
    atom(Name),
    turn_order(Order),
    memberchk(Name, Order),
    Player = Name.

no_player(Name) :-
    atom(Name),
    eliminated(Player),
    Player == Name, !,
    format('~w has been eliminated.~n', [Player]).
no_player(Name) :-
    format('There is no player named ~w.~n', [Name]).

% Number of troops the player has placed on the map
% active_troops(Player, Total)
active_troops(Player, Total) :-
    findall(Troops,
            ( region_owner(Region, Player), region_troops(Region, Troops) ),
            All),
    sum_list(All, Total).

% print_player(Player)
print_player(Player) :-
    findall(FullName,
            ( continent(Code, FullName),
              once(( region(Code, Region), region_owner(Region, Player) )) ),
            Continents),
    (   Continents == []
    ->  ContinentText = '-'
    ;   atomic_list_concat(Continents, ', ', ContinentText)
    ),
    aggregate_all(count, region_owner(_, Player), Count),
    active_troops(Player, Active),
    player_troops(Player, Additional),
    print_field('Name', Player),
    print_field('Continent', ContinentText),
    print_field('Region Count', Count),
    print_field('Active Troop Count', Active),
    print_field('Additional Troop Count', Additional).

% Total troops are the placed ones plus the ones still in reserve
% print_summary(Player, CurrentPlayer)
print_summary(Player, Current) :-
    (   Player == Current -> Mark = ' (You)' ; Mark = '' ),
    aggregate_all(count, region_owner(_, Player), Count),
    active_troops(Player, Active),
    player_troops(Player, Additional),
    Total is Active + Additional,
    format('~w~w~n', [Player, Mark]),
    print_field('Region Count', Count),
    print_field('Total Troops', Total).

% print_field(Label, Value)
print_field(Label, Value) :-
    format('~w~t~24|: ~w~n', [Label, Value]).