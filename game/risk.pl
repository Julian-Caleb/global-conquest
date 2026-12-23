% Risk cards: one per turn, good or bad with a 7:3 chance

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(random)).

% active_effect(Risk, Player): a risk that is still waiting or running
% has_taken_risk: the current player has used their risk this turn
:- dynamic active_effect/2.
:- dynamic has_taken_risk/0.

% risk_card(Type, Key, Name, Description)
risk_card(good, ceasefire, 'Ceasefire Order',
          'Your regions cannot be attacked until your next turn.').
risk_card(good, super_soldier, 'Super Soldier Serum',
          'All your attack dice roll 6 for the rest of this turn.').
risk_card(good, auxiliary, 'Auxiliary Troops',
          'You receive double the additional troops on your next turn.').
risk_card(good, rebellion, 'Rebellion',
          'You gain a random enemy region, including its troops.').
risk_card(good, supply_chain, 'Supply Chain Issue',
          'No other player receives additional troops on their next turn.').
risk_card(bad, pandemic, 'Pandemic',
          'One of your regions loses all but 1 troop.').
risk_card(bad, disaster, 'Natural Disaster',
          'Your turn ends immediately.').
risk_card(bad, drought, 'Drought',
          'The next time you are attacked, all your dice roll 1.').
risk_card(bad, fake_news, 'Fake News',
          'You receive no additional troops on your next turn.').
risk_card(bad, darkness, 'Eternal Darkness',
          'The troop counts of your regions are shuffled among them.').

% Show every risk and what it does
% listRisk
listRisk :-
    write('Good risks:'), nl,
    list_risks(good),
    nl,
    write('Bad risks:'), nl,
    list_risks(bad),
    pause_command.

list_risks(Type) :-
    forall(risk_card(Type, _, Name, Description),
           format('- ~w: ~w~n', [Name, Description])).

% Take a random risk, once per turn
% risk
risk :-
    \+ phase(play), !,
    write('You cannot take a risk right now.'), nl.
risk :-
    has_taken_risk, !,
    write('You have already taken a risk this turn.'), nl.
risk :-
    current_player(Player),
    assertz(has_taken_risk),
    format('~w decided to take a risk!~n~n', [Player]),
    random_type(Type),
    findall(Key, risk_card(Type, Key, _, _), Keys),
    random_member(Chosen, Keys),
    pause_command,
    draw_risk(Chosen, Player),
    pause_command.

% 7 out of 10 risks are good
% random_type(Type)
random_type(Type) :-
    random_between(1, 10, Roll),
    (   Roll =< 7 -> Type = good ; Type = bad ).

% Announce the risk and carry it out
% draw_risk(Key, Player)
draw_risk(Key, Player) :-
    risk_card(_, Key, Name, _),
    format('~w got ~w!~n', [Player, Name]),
    apply_risk(Key, Player).

% apply_risk(Key, Player)
apply_risk(ceasefire, Player) :-
    add_effect(ceasefire, Player),
    format('~w\'s regions cannot be attacked for 1 turn.~n', [Player]).
apply_risk(super_soldier, Player) :-
    add_effect(super_soldier, Player),
    format('~w\'s attack dice will all roll 6 this turn.~n', [Player]),
    (   has_attacked
    ->  format('~w has already attacked this turn, so it has no effect.~n', [Player])
    ;   true
    ).
apply_risk(auxiliary, Player) :-
    add_effect(auxiliary, Player),
    format('~w will receive double the additional troops next turn.~n', [Player]).
apply_risk(rebellion, Player) :-
    findall(Region-Owner,
            ( region_owner(Region, Owner), Owner \== Player ),
            Enemies),
    random_member(Region-Enemy, Enemies),
    retract(region_owner(Region, Enemy)),
    assertz(region_owner(Region, Player)),
    region_troops(Region, Count),
    troop_word(Count, Word),
    format('~w\'s people rebelled! ~w now owns ~w with ~w ~w.~n',
           [Enemy, Player, Region, Count, Word]),
    check_loser(Enemy),
    check_winner(Player).
apply_risk(supply_chain, Player) :-
    turn_order(Order),
    forall(( member(Other, Order), Other \== Player ),
           add_effect(no_troops, Other)),
    write('The other players will receive no additional troops on their next turn.'), nl.
apply_risk(pandemic, Player) :-
    findall(Region,
            ( region_owner(Region, Player), region_troops(Region, N), N > 1 ),
            Crowded),
    (   Crowded == []
    ->  format('All of ~w\'s regions have only 1 troop, so nothing happens.~n', [Player])
    ;   random_member(Region, Crowded),
        set_troops(Region, 1),
        format('Only 1 troop survived in ~w.~n', [Region])
    ).
apply_risk(disaster, Player) :-
    format('~w\'s turn ends immediately.~n~n', [Player]),
    endTurn.
apply_risk(drought, Player) :-
    add_effect(drought, Player),
    format('The next time ~w is attacked, all their dice will roll 1.~n', [Player]).
apply_risk(fake_news, Player) :-
    add_effect(no_troops, Player),
    format('~w will receive no additional troops next turn.~n', [Player]).
apply_risk(darkness, Player) :-
    findall(Region-Count,
            ( region_owner(Region, Player), region_troops(Region, Count) ),
            Pairs),
    pairs_keys_values(Pairs, Regions, Counts),
    random_permutation(Counts, Shuffled),
    maplist(set_troops, Regions, Shuffled),
    format('The troops in ~w\'s regions have been shuffled.~n', [Player]).

% add_effect(Risk, Player)
add_effect(Risk, Player) :-
    retractall(active_effect(Risk, Player)),
    assertz(active_effect(Risk, Player)).

% A ceasefire keeps a player's regions safe
% protected(Player)
protected(Player) :-
    active_effect(ceasefire, Player).

% Value of one attack die
% attack_die(Player, Value)
attack_die(Player, Value) :-
    (   active_effect(super_soldier, Player) -> Value = 6 ; roll_die(Value) ).

% Value of one defence die
% defend_die(Player, Value)
defend_die(Player, Value) :-
    (   active_effect(drought, Player) -> Value = 1 ; roll_die(Value) ).

% A drought only hits one battle
% end_drought(Player)
end_drought(Player) :-
    retractall(active_effect(drought, Player)).

% A ceasefire ends when its owner's next turn starts
% start_turn_risks(Player)
start_turn_risks(Player) :-
    retractall(has_taken_risk),
    retractall(active_effect(ceasefire, Player)).

% end_turn_risks(Player)
end_turn_risks(Player) :-
    retractall(active_effect(super_soldier, Player)).

% Change the additional troops if a risk says so. Losing them beats doubling.
% risk_bonus(Player, BaseBonus, Bonus, Note)
risk_bonus(Player, _, 0, Note) :-
    retract(active_effect(no_troops, Player)), !,
    retractall(active_effect(auxiliary, Player)),
    format(atom(Note), 'A risk stops ~w from getting additional troops this turn.~n', [Player]).
risk_bonus(Player, Base, Bonus, Note) :-
    retract(active_effect(auxiliary, Player)), !,
    Bonus is Base * 2,
    format(atom(Note), 'Auxiliary Troops doubles ~w\'s additional troops!~n', [Player]).
risk_bonus(_, Base, Base, '').

% Clear everything for a new game
% reset_risks
reset_risks :-
    retractall(active_effect(_, _)),
    retractall(has_taken_risk).