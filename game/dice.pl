% Dice throwing for the games
:- use_module(library(random)).

% Throw one 6-sided die
% roll_die(Value)
roll_die(Value) :-
    random_between(1, 6, Value).

% Throw two 6-sided dice and add them up
% roll_dice(Total)
roll_dice(Total) :-
    roll_die(First),
    roll_die(Second),
    Total is First + Second.