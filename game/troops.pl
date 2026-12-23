% Claiming regions and deploying troops

:- use_module(library(lists)).
:- use_module(library(random)).
:- use_module(library(apply)).

% Reset the regions and let the first player pick
% start_claiming
start_claiming :-
    retractall(region_owner(_, _)),
    retractall(region_troops(_, _)),
    turn_order([First|_]),
    set_turn(claim, First),
    announce_claim.

% Claim an empty region and put 1 troop on it
% takeLocation(Location)
takeLocation(_) :-
    \+ phase(claim), !,
    write('You cannot pick a region right now.'), nl.
takeLocation(Location) :-
    current_player(Player),
    (   \+ region_code(Location, _)
    ->  write('That region does not exist.'), nl, nl,
        announce_claim
    ;   region_code(Location, Region),
        region_owner(Region, _)
    ->  write('This region has already been claimed. You cannot pick it.'), nl, nl,
        announce_claim
    ;   region_code(Location, Region),
        assertz(region_owner(Region, Player)),
        assertz(region_troops(Region, 1)),
        retract(player_troops(Player, Left)),
        NewLeft is Left - 1,
        assertz(player_troops(Player, NewLeft)),
        format('~w takes region ~w.~n~n', [Player, Region]),
        pause_command,
        after_claim(Player)
    ).

% Turn the typed location (e.g. af3) into a region name (e.g. 'AF3')
% region_code(Location, Region)
region_code(Location, Region) :-
    atom(Location),
    upcase_atom(Location, Region),
    region(_, Region), !.

% Pass the turn, or move on to deployment when every region is taken
% after_claim(Player)
after_claim(Player) :-
    region(_, Region),
    \+ region_owner(Region, _), !,
    next_player(Player, Next),
    set_turn(claim, Next),
    announce_claim.
after_claim(_) :-
    write('Every region has been claimed.'), nl, nl,
    write('Time to distribute the troops.'), nl, nl,
    pause_transition,
    turn_order([First|_]),
    set_turn(deploy, First),
    announce_deploy.

% Put some of the remaining troops in one of your own regions
% placeTroops(Location, Count)
placeTroops(_, _) :-
    \+ phase(deploy), !,
    write('You cannot place troops right now.'), nl.
placeTroops(Location, Count) :-
    current_player(Player),
    player_troops(Player, Left),
    (   \+ region_code(Location, _)
    ->  write('That region does not exist.'), nl, nl,
        announce_deploy
    ;   region_code(Location, Region),
        \+ region_owner(Region, Player)
    ->  write('This region belongs to another player. You cannot place troops there.'), nl, nl,
        announce_deploy
    ;   \+ ( integer(Count), Count > 0 )
    ->  write('The number of troops must be a positive whole number.'), nl, nl,
        announce_deploy
    ;   Count > Left
    ->  troop_word(Left, Word),
        format('You only have ~w ~w left.~n~n', [Left, Word]),
        announce_deploy
    ;   region_code(Location, Region),
        add_troops(Player, Region, Count),
        after_deploy(Player)
    ).

% Spread all remaining troops randomly over your own regions
% placeAutomatic
placeAutomatic :-
    \+ phase(deploy), !,
    write('You cannot place troops right now.'), nl.
placeAutomatic :-
    current_player(Player),
    player_troops(Player, Left),
    findall(Region, region_owner(Region, Player), Regions),
    length(Picks, Left),
    maplist(pick_region(Regions), Picks),
    msort(Picks, Sorted),
    clumped(Sorted, Totals),
    forall(member(Region-Count, Totals), add_troops(Player, Region, Count)),
    pause_command,
    after_deploy(Player).

pick_region(Regions, Region) :-
    random_member(Region, Regions).

% Move Count troops from the player to the region
% add_troops(Player, Region, Count)
add_troops(Player, Region, Count) :-
    retract(region_troops(Region, Old)),
    New is Old + Count,
    assertz(region_troops(Region, New)),
    retract(player_troops(Player, Left)),
    NewLeft is Left - Count,
    assertz(player_troops(Player, NewLeft)),
    troop_word(Count, Word),
    format('~w puts ~w ~w in region ~w.~n', [Player, Count, Word, Region]).

% Keep the turn while troops remain, otherwise pass it on
% after_deploy(Player)
after_deploy(Player) :-
    player_troops(Player, Left),
    Left > 0, !,
    troop_word(Left, Word),
    format('~w ~w remaining.~n~n', [Left, Word]),
    pause_command,
    announce_deploy.
after_deploy(Player) :-
    format('~n~w\'s troops have been deployed.~n~n', [Player]),
    (   next_player(Player, Next),
        player_troops(Next, Left),
        Left > 0
    ->  set_turn(deploy, Next),
        announce_deploy
    ;   write('All players have deployed their troops.'), nl,
        write('Starting the game.'), nl, nl,
        turn_order([First|_]),
        start_turn(First)
    ).

% The player after Player in the turn order, going back to the start at the end
% next_player(Player, Next)
next_player(Player, Next) :-
    turn_order(Order),
    Order = [First|_],
    (   append(_, [Player, Following|_], Order)
    ->  Next = Following
    ;   Next = First
    ).

% set_turn(Phase, Player)
set_turn(Phase, Player) :-
    retractall(phase(_)),
    retractall(current_player(_)),
    assertz(phase(Phase)),
    assertz(current_player(Player)).

announce_claim :-
    current_player(Player),
    format('~w\'s turn to pick a region.~n', [Player]).

announce_deploy :-
    current_player(Player),
    format('~w\'s turn to deploy troops.~n', [Player]).

% troop_word(Count, Word)
troop_word(1, troop) :- !.
troop_word(_, troops).