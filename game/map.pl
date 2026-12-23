% File to generate the world map randomly
:- encoding(utf8).
:- use_module(library(random)).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(aggregate)).

% The continents
% continent(Code, FullName)
continent(na, 'North America').
continent(eu, 'Europe').
continent(as, 'Asia').
continent(sa, 'South America').
continent(af, 'Africa').
continent(au, 'Australia').

% The regions
% region(ContinentCode, Name)
% North America (5 regions)
region(na, 'NA1').
region(na, 'NA2').
region(na, 'NA3').
region(na, 'NA4').
region(na, 'NA5').

% Europe (5 regions)
region(eu, 'EU1').
region(eu, 'EU2').
region(eu, 'EU3').
region(eu, 'EU4').
region(eu, 'EU5').

% Asia (7 regions)
region(as, 'AS1').
region(as, 'AS2').
region(as, 'AS3').
region(as, 'AS4').
region(as, 'AS5').
region(as, 'AS6').
region(as, 'AS7').

% South America (2 regions)
region(sa, 'SA1').
region(sa, 'SA2').

% Africa (3 regions)
region(af, 'AF1').
region(af, 'AF2').
region(af, 'AF3').

% Australia (2 regions)
region(au, 'AU1').
region(au, 'AU2').

% World map grid size
world_map_size(32, 96).

% Smallest inside size of a region (wide enough for a label like 'AS1 (10)')
min_inner_width(10).
min_inner_height(2).

% A block is box(Top, Left, Bottom, Right). The edges are walls, and
% neighbouring blocks share a wall. Because blocks are only ever cut by
% straight horizontal or vertical lines, every block is a rectangle.

% Cut Box into one smaller box per item. Items are item(Key, Weight),
% and a bigger weight gets a bigger share of the area.
% partition(Items, Box, Placed)
partition([item(Key, _)], Box, [Key-Box]) :- !,
    big_enough(Box).
partition(Items, Box, Placed) :-
    random_permutation(Items, Shuffled),
    append(First, Second, Shuffled),
    First = [_|_], Second = [_|_],
    total_weight(First, W1),
    total_weight(Second, W2),
    Share is W1 / (W1 + W2),
    preferred_directions(Box, Directions),
    member(Direction, Directions),
    cut(Direction, Box, Share, BoxA, BoxB),
    partition(First, BoxA, PlacedA),
    partition(Second, BoxB, PlacedB),
    append(PlacedA, PlacedB, Placed).

total_weight(Items, Total) :-
    findall(W, member(item(_, W), Items), Ws),
    sum_list(Ws, Total).

big_enough(box(Top, Left, Bottom, Right)) :-
    min_inner_width(MinW),
    min_inner_height(MinH),
    Right - Left - 1 >= MinW,
    Bottom - Top - 1 >= MinH.

% Cut across the longer side first (a text cell is about twice as tall as wide)
preferred_directions(box(Top, Left, Bottom, Right), Directions) :-
    (   Right - Left > 2 * (Bottom - Top)
    ->  Directions = [vertical, horizontal]
    ;   Directions = [horizontal, vertical]
    ).

% Place a straight wall roughly at Share of the box, with some randomness
cut(vertical, box(T, L, B, R), Share, box(T, L, B, C), box(T, C, B, R)) :-
    cut_position(L, R, Share, 4, C).
cut(horizontal, box(T, L, B, R), Share, box(T, L, C, R), box(C, L, B, R)) :-
    cut_position(T, B, Share, 1, C).

cut_position(Low, High, Share, Jitter, Position) :-
    Min is -Jitter,
    random_between(Min, Jitter, Offset),
    Position is Low + round((High - Low) * Share) + Offset,
    Position > Low,
    Position < High.

% First give every continent a block, then cut it into its regions
% generate_regions(MaxRow, MaxCol, Regions)
generate_regions(MaxRow, MaxCol, Regions) :-
    findall(item(Cont, N),
            ( continent(Cont, _),
              aggregate_all(count, region(Cont, _), N) ),
            Continents),
    partition(Continents, box(1, 1, MaxRow, MaxCol), ContBoxes),
    maplist(split_continent, ContBoxes, Nested),
    append(Nested, Regions), !.

split_continent(Cont-Box, Regions) :-
    findall(item(Name, 1), region(Cont, Name), Items),
    partition(Items, Box, Placed),
    findall(region_box(Name, Cont, B), member(Name-B, Placed), Regions).

% Build region label like 'NA1 (0)' from Name and Troops list
% region_label(Name, Troops, Label)
region_label(Name, Troops, Label) :-
    (   member(troops(Name, Count), Troops)
    ->  true
    ;   Count = 0
    ),
    format(atom(Label), '~w (~w)', [Name, Count]).

% A cell is inside a block (walls excluded)
inside(Row, Col, box(T, L, B, R)) :-
    Row > T, Row < B, Col > L, Col < R.

% Determine character to print at (Row, Col)
% cell_char(Row, Col, MaxRow, MaxCol, Regions, Troops, Char)
cell_char(Row, Col, _, _, Regions, Troops, Char) :-
    (   member(region_box(Name, _, Box), Regions),
        inside(Row, Col, Box)
    ->  label_char(Row, Col, Box, Name, Troops, Char)
    ;   wall_char(Row, Col, Regions, Char)
    ).

% Character of the label in the top-left corner of a block, or a space
% label_char(Row, Col, Box, Name, Troops, Char)
label_char(Row, Col, box(Top, Left, _, _), Name, Troops, Char) :-
    (   Row =:= Top + 1,
        region_label(Name, Troops, Label),
        Offset is Col - Left - 1,
        Offset >= 1,
        atom_chars(Label, Chars),
        nth1(Offset, Chars, C)
    ->  Char = C
    ;   Char = ' '
    ).

% Pick a wall character from its four arms (0 = none, 1 = thin, 2 = bold)
% wall_char(Row, Col, Regions, Char)
wall_char(Row, Col, Regions, Char) :-
    Up is Row - 1, Down is Row + 1,
    Left is Col - 1, Right is Col + 1,
    vertical_weight(Up, Row, Col, Regions, U),
    vertical_weight(Row, Down, Col, Regions, D),
    horizontal_weight(Left, Col, Row, Regions, L),
    horizontal_weight(Col, Right, Row, Regions, R),
    box_char(U, D, L, R, Char).

% Weight of the line joining (Row1, Col) and (Row2, Col)
% vertical_weight(Row1, Row2, Col, Regions, Weight)
vertical_weight(Row1, Row2, Col, Regions, Weight) :-
    findall(Cont,
            ( member(region_box(_, Cont, box(T, L, B, R)), Regions),
              ( Col =:= L ; Col =:= R ),
              Row1 >= T, Row2 =< B ),
            Conts),
    line_weight(Conts, Weight).

% Weight of the line joining (Row, Col1) and (Row, Col2)
% horizontal_weight(Col1, Col2, Row, Regions, Weight)
horizontal_weight(Col1, Col2, Row, Regions, Weight) :-
    findall(Cont,
            ( member(region_box(_, Cont, box(T, L, B, R)), Regions),
              ( Row =:= T ; Row =:= B ),
              Col1 >= L, Col2 =< R ),
            Conts),
    line_weight(Conts, Weight).

% Weight from the continents on both sides of a line (one side only = map edge)
% line_weight(Continents, Weight)
line_weight([], 0) :- !.
line_weight([_], 2) :- !.
line_weight([C1, C2|_], Weight) :-
    ( C1 == C2 
    -> Weight = 1 
    ; Weight = 2 ).

% Box-drawing character for each combination of arm weights
% box_char(Up, Down, Left, Right, Char)
box_char(0,0,0,1, '╶').
box_char(0,0,0,2, '╺').
box_char(0,0,1,0, '╴').
box_char(0,0,1,1, '─').
box_char(0,0,1,2, '╼').
box_char(0,0,2,0, '╸').
box_char(0,0,2,1, '╾').
box_char(0,0,2,2, '━').
box_char(0,1,0,0, '╷').
box_char(0,1,0,1, '┌').
box_char(0,1,0,2, '┍').
box_char(0,1,1,0, '┐').
box_char(0,1,1,1, '┬').
box_char(0,1,1,2, '┮').
box_char(0,1,2,0, '┑').
box_char(0,1,2,1, '┭').
box_char(0,1,2,2, '┯').
box_char(0,2,0,0, '╻').
box_char(0,2,0,1, '┎').
box_char(0,2,0,2, '┏').
box_char(0,2,1,0, '┒').
box_char(0,2,1,1, '┰').
box_char(0,2,1,2, '┲').
box_char(0,2,2,0, '┓').
box_char(0,2,2,1, '┱').
box_char(0,2,2,2, '┳').
box_char(1,0,0,0, '╵').
box_char(1,0,0,1, '└').
box_char(1,0,0,2, '┕').
box_char(1,0,1,0, '┘').
box_char(1,0,1,1, '┴').
box_char(1,0,1,2, '┶').
box_char(1,0,2,0, '┙').
box_char(1,0,2,1, '┵').
box_char(1,0,2,2, '┷').
box_char(1,1,0,0, '│').
box_char(1,1,0,1, '├').
box_char(1,1,0,2, '┝').
box_char(1,1,1,0, '┤').
box_char(1,1,1,1, '┼').
box_char(1,1,1,2, '┾').
box_char(1,1,2,0, '┥').
box_char(1,1,2,1, '┽').
box_char(1,1,2,2, '┿').
box_char(1,2,0,0, '╽').
box_char(1,2,0,1, '┟').
box_char(1,2,0,2, '┢').
box_char(1,2,1,0, '┧').
box_char(1,2,1,1, '╁').
box_char(1,2,1,2, '╆').
box_char(1,2,2,0, '┪').
box_char(1,2,2,1, '╅').
box_char(1,2,2,2, '╈').
box_char(2,0,0,0, '╹').
box_char(2,0,0,1, '┖').
box_char(2,0,0,2, '┗').
box_char(2,0,1,0, '┚').
box_char(2,0,1,1, '┸').
box_char(2,0,1,2, '┺').
box_char(2,0,2,0, '┛').
box_char(2,0,2,1, '┹').
box_char(2,0,2,2, '┻').
box_char(2,1,0,0, '╿').
box_char(2,1,0,1, '┞').
box_char(2,1,0,2, '┡').
box_char(2,1,1,0, '┦').
box_char(2,1,1,1, '╀').
box_char(2,1,1,2, '╄').
box_char(2,1,2,0, '┩').
box_char(2,1,2,1, '╃').
box_char(2,1,2,2, '╇').
box_char(2,2,0,0, '┃').
box_char(2,2,0,1, '┠').
box_char(2,2,0,2, '┣').
box_char(2,2,1,0, '┨').
box_char(2,2,1,1, '╂').
box_char(2,2,1,2, '╊').
box_char(2,2,2,0, '┫').
box_char(2,2,2,1, '╉').
box_char(2,2,2,2, '╋').

% Print a single row from Col to MaxCol
% print_row(Col, Row, MaxRow, MaxCol, Regions, Troops)
print_row(Col, _, _, MaxCol, _, _) :-
    Col > MaxCol, !.
print_row(Col, Row, MaxRow, MaxCol, Regions, Troops) :-
    cell_char(Row, Col, MaxRow, MaxCol, Regions, Troops, Char),
    write(Char),
    NextCol is Col + 1,
    print_row(NextCol, Row, MaxRow, MaxCol, Regions, Troops).

% Print all rows from Row to MaxRow
% print_rows(Row, MaxRow, MaxCol, Regions, Troops)
print_rows(Row, MaxRow, _, _, _) :-
    Row > MaxRow, !.
print_rows(Row, MaxRow, MaxCol, Regions, Troops) :-
    print_row(1, Row, MaxRow, MaxCol, Regions, Troops),
    nl,
    NextRow is Row + 1,
    print_rows(NextRow, MaxRow, MaxCol, Regions, Troops).

% The map is generated once and stored, so it stays the same for the whole game
% map_regions(Regions)
:- dynamic map_regions/1.
% Filled in while the game is played (see main.pl)
:- dynamic region_troops/2.

% Generate a new map and remember it
% create_map
create_map :-
    world_map_size(MaxRow, MaxCol),
    generate_regions(MaxRow, MaxCol, Regions),
    retractall(map_regions(_)),
    assertz(map_regions(Regions)).

% Two regions are neighbours when their blocks share part of a wall.
% Touching only at a corner does not count.
% adjacent(Region1, Region2)
adjacent(Name1, Name2) :-
    map_regions(Regions),
    member(region_box(Name1, _, box(T1, L1, B1, R1)), Regions),
    member(region_box(Name2, _, box(T2, L2, B2, R2)), Regions),
    Name1 \== Name2,
    (   ( R1 =:= L2 ; R2 =:= L1 ),
        min(B1, B2) - max(T1, T2) >= 2
    ->  true
    ;   ( B1 =:= T2 ; B2 =:= T1 ),
        min(R1, R2) - max(L1, L2) >= 2
    ).

% Print the stored map. Troops holds troops(Name, Count) entries.
% print_map(Troops)
print_map(Troops) :-
    map_regions(Regions), !,
    catch(set_stream(user_output, encoding(utf8)), error(permission_error(_, _, _), _), true),
    world_map_size(MaxRow, MaxCol),
    print_rows(1, MaxRow, MaxCol, Regions, Troops), !.
print_map(_) :-
    write('There is no map yet. Type startGame. first.'), nl.