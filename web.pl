:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_json)).
:- use_module(library(http/http_files)).
:- use_module(library(http/http_parameters)).
:- use_module(library(http/http_cors)).
:- use_module(library(http/thread_httpd)).
:- use_module(library(settings)).
:- use_module(library(pairs)).
:- use_module(library(socket)).

:- dynamic web_server_port/1.
:- dynamic web_server_host/1.
:- dynamic web_log_sequence/1.
:- dynamic web_log_entry/3.
:- dynamic web_index_file/1.
:- dynamic web_terminal_streams/2.
:- dynamic web_terminal_input_stream/1.
:- dynamic web_terminal_output_queue/1.
:- dynamic web_terminal_output_sequence/1.
:- dynamic web_terminal_output_entry/2.
:- dynamic web_terminal_clear_generation/1.
:- dynamic web_terminal_thread/1.
:- dynamic web_terminal_output_thread/1.
:- dynamic web_terminal_mode/1.
:- dynamic web_cached_state/1.

:- prolog_load_context(directory, WebDirectory),
   directory_file_path(WebDirectory, 'index.html', IndexFile),
   assertz(web_index_file(IndexFile)).

:- http_handler(root(api/state), api_state, []).
:- http_handler(root(api/command), api_command, []).
:- http_handler(root(api/terminal_output), api_terminal_output, []).
:- http_handler(root(.), serve_dashboard, [prefix]).

% Start the local dashboard server
% startWebServer
startWebServer :-
    startWebServer(8000).

% startWebServer(Port)
startWebServer(Port) :-
    startWebServer(Port, localhost).

% startWebServer(Port, Host)
startWebServer(Port, Host) :-
    (   web_server_port(RunningPort)
    ->  (   web_server_host(RunningHost)
        ->  true
        ;   RunningHost = localhost
        ),
        format('Dashboard is already listening on ~w:~w~n',
               [RunningHost, RunningPort])
    ;   configure_web_cors,
        start_web_terminal,
        catch(http_server(http_dispatch, [port(Port), ip(Host), workers(4)]),
              Error,
              ( stop_web_terminal,
                throw(Error)
              )),
        assertz(web_server_port(Port)),
        assertz(web_server_host(Host)),
        format('Dashboard listening on ~w:~w~n', [Host, Port])
    ).

configure_web_cors :-
    (   getenv('ALLOWED_ORIGIN', Origin)
    ->  set_setting(http:cors, [Origin])
    ;   set_setting(http:cors, [])
    ).

% Stop the dashboard server
% stopWebServer
stopWebServer :-
    (   retract(web_server_port(Port))
    ->  http_stop_server(Port, []),
        retractall(web_server_host(_)),
        stop_web_terminal,
        write('Dashboard server stopped.'), nl
    ;   write('Dashboard server is not running.'), nl
    ).

start_web_terminal :-
    tcp_socket(ServerSocket),
    tcp_bind(ServerSocket, localhost:Port),
    tcp_listen(ServerSocket, 1),
    tcp_socket(ClientSocket),
    tcp_connect(ClientSocket, localhost:Port),
    tcp_accept(ServerSocket, GameSocket, _),
    tcp_close_socket(ServerSocket),
    tcp_open_socket(ClientSocket, ClientStreams),
    tcp_open_socket(GameSocket, GameStreams),
    stream_pair(ClientStreams, ClientInput, ClientOutput),
    stream_pair(GameStreams, GameInput, GameOutput),
    set_stream(ClientInput, encoding(utf8)),
    set_stream(ClientOutput, encoding(utf8)),
    set_stream(GameInput, encoding(utf8)),
    set_stream(GameOutput, encoding(utf8)),
    set_stream(ClientOutput, buffer(false)),
    set_stream(GameOutput, buffer(false)),
    message_queue_create(OutputQueue),
    assertz(web_terminal_streams(ClientStreams, GameStreams)),
    assertz(web_terminal_input_stream(ClientOutput)),
    assertz(web_terminal_output_queue(OutputQueue)),
    assertz(web_terminal_output_sequence(0)),
    assertz(web_terminal_clear_generation(0)),
    assertz(web_terminal_mode(command)),
    with_mutex(global_conquest_state,
               ( web_snapshot(State),
                 replace_cached_state(State)
               )),
    thread_create(web_terminal_output_reader(ClientInput, OutputQueue),
                  OutputThread,
                  [detached(true)]),
    thread_create(web_terminal_loop(GameInput, GameOutput),
                  TerminalThread,
                  [detached(true)]),
    assertz(web_terminal_output_thread(OutputThread)),
    assertz(web_terminal_thread(TerminalThread)).

stop_web_terminal :-
    retractall(web_terminal_input_stream(_)),
    retractall(web_terminal_output_queue(_)),
    retractall(web_terminal_mode(_)),
    retractall(web_terminal_output_thread(_)),
    retractall(web_terminal_thread(_)),
    retractall(web_terminal_output_sequence(_)),
    retractall(web_terminal_clear_generation(_)),
    retractall(web_terminal_output_entry(_, _)),
    retractall(web_cached_state(_)),
    (   retract(web_terminal_streams(ClientStreams, GameStreams))
    ->  close(ClientStreams),
        close(GameStreams)
    ;   true
    ).

serve_dashboard(Request) :-
    memberchk(path(Path), Request),
    (   Path == '/'
    ;   Path == '/index.html'
    ), !,
    web_index_file(IndexFile),
    http_reply_file(IndexFile, [unsafe(true)], Request).
serve_dashboard(Request) :-
    http_404([], Request).

api_state(Request) :-
    (   memberchk(method(options), Request)
    ->  api_preflight(Request)
    ;   memberchk(method(get), Request)
    ->  cors_enable,
        (   web_cached_state(State)
        ->  true
        ;   State = _{}
        ),
        reply_json_dict(State)
    ;   reply_json_dict(_{error: "Method not allowed"}, [status(405)])
    ).

api_preflight(Request) :-
    cors_enable(Request, [methods([get])]),
    format('~n').

api_command_preflight(Request) :-
    cors_enable(Request,
                [ methods([post]),
                  headers([content_type])
                ]),
    format('~n').

api_command(Request) :-
    (   memberchk(method(options), Request)
    ->  api_command_preflight(Request)
    ;   memberchk(method(post), Request)
    ->  cors_enable,
        catch(api_command_request(Request), Error, api_error_response(Error))
    ;   reply_json_dict(_{error: "Method not allowed"}, [status(405)])
    ).

api_terminal_output(Request) :-
    (   memberchk(method(options), Request)
    ->  api_preflight(Request)
    ;   memberchk(method(get), Request)
    ->  cors_enable,
        http_parameters(Request, [after(After, [integer, default(0)])]),
        web_terminal_output_queue(Queue),
        with_mutex(
            web_terminal_drain,
            (   drain_web_terminal_output(Queue, NewChunks),
                maplist(record_web_terminal_output, NewChunks)
            )
        ),
        with_mutex(
            web_terminal_output,
            (   findall(_{id: Id, text: Text},
                        ( web_terminal_output_entry(Id, Text),
                          Id > After
                        ),
                        Chunks),
                (   web_terminal_output_sequence(Cursor)
                ->  true
                ;   Cursor = 0
                ),
                (   web_terminal_mode(Mode)
                ->  true
                ;   Mode = command
                ),
                web_terminal_clear_generation(ClearGeneration)
            )
        ),
        reply_json_dict(_{
            chunks: Chunks,
            cursor: Cursor,
            mode: Mode,
            clearGeneration: ClearGeneration
        })
    ;   reply_json_dict(_{error: "Method not allowed"}, [status(405)])
    ).

api_command_request(Request) :-
    http_read_json_dict(Request, RequestData),
    (   get_dict(command, RequestData, CommandText),
        string(CommandText),
        string_length(CommandText, Length),
        Length > 0,
        Length =< 500
    ->  true
    ;   throw(error(domain_error(command_text, invalid), _))
    ),
    web_terminal_input_stream(InputStream),
    with_mutex(
        web_terminal_input,
        (   format(InputStream, '~s~n', [CommandText]),
            flush_output(InputStream)
        )
    ),
    (   web_terminal_mode(Mode)
    ->  true
    ;   Mode = command
    ),
    reply_json_dict(_{ok: true, mode: Mode}).

api_error_response(Error) :-
    message_to_string(Error, Message),
    (   (   Error = error(domain_error(_, _), _)
        ;   Error = error(syntax_error(_), _)
        ;   Error = error(type_error(_, _), _)
        )
    ->  Status = 400
    ;   Status = 500
    ),
    reply_json_dict(_{ok: false, error: Message}, [status(Status)]).

web_terminal_output_reader(Stream, Queue) :-
    wait_for_input([Stream], Ready, infinite),
    (   Ready == []
    ->  web_terminal_output_reader(Stream, Queue)
    ;   get_char(Stream, Character),
        (   Character == end_of_file
        ->  true
        ;   read_available_terminal_chars(Stream, Remaining),
            atom_chars(Text, [Character|Remaining]),
            thread_send_message(Queue, output(Text)),
            web_terminal_output_reader(Stream, Queue)
        )
    ).

read_available_terminal_chars(Stream, Characters) :-
    wait_for_input([Stream], Ready, 0),
    (   Ready == []
    ->  Characters = []
    ;   get_char(Stream, Character),
        (   Character == end_of_file
        ->  Characters = []
        ;   Characters = [Character|Tail],
            read_available_terminal_chars(Stream, Tail)
        )
    ).

web_terminal_loop(Input, Output) :-
    set_prolog_IO(Input, Output, user_error),
    set_stream(Output, buffer(false)),
    web_terminal_iteration.

web_terminal_iteration :-
    set_web_terminal_mode(command),
    write('?- '),
    flush_output,
    (   catch(read_term(user_input, Goal,
                        [ variable_names(Variables),
                          syntax_errors(error)
                        ]),
              Error,
              ( terminal_report_error(Error),
                fail
              ))
    ->  (   Goal == end_of_file
        ->  true
        ;   set_web_terminal_mode(executing),
            skip_line(user_input),
            with_mutex(
                global_conquest_state,
                (   catch(terminal_execute(Goal, Variables),
                          Error,
                          terminal_report_error(Error)),
                    web_snapshot(State),
                    replace_cached_state(State)
                )
            ),
            nl,
            flush_output,
            web_terminal_iteration
        )
    ;   web_terminal_iteration
    ).

terminal_execute(Goal, Variables) :-
    terminal_expand_query(Goal, Variables, ExpandedGoal, RemainingVariables),
    normalize_web_command(ExpandedGoal, RemainingVariables, Command),
    (   call_web_command(Command)
    ->  terminal_write_bindings(RemainingVariables)
    ;   write('false.')
    ).

terminal_expand_query(Goal, Variables, ExpandedGoal, RemainingVariables) :-
    (   current_predicate(user:expand_query/4),
        user:expand_query(Goal, ExpandedGoal, Variables, RemainingVariables)
    ->  true
    ;   ExpandedGoal = Goal,
        RemainingVariables = Variables
    ).

terminal_write_bindings(Variables) :-
    findall(Name=Value,
            ( member(Name=Value, Variables),
              nonvar(Value)
            ),
            BoundVariables),
    (   BoundVariables == []
    ->  write('true.')
    ;   terminal_write_binding_list(BoundVariables)
    ).

terminal_write_binding_list([Name=Value]) :-
    !,
    format('~w = ', [Name]),
    write_term(Value, [quoted(true), numbervars(true)]).
terminal_write_binding_list([Name=Value|Bindings]) :-
    format('~w = ', [Name]),
    write_term(Value, [quoted(true), numbervars(true)]),
    write(', '),
    terminal_write_binding_list(Bindings).

terminal_report_error(Error) :-
    message_to_string(Error, Message),
    format(user_output, 'ERROR: ~s', [Message]),
    nl,
    flush_output(user_output).

set_web_terminal_mode(Mode) :-
    with_mutex(
        web_terminal_output,
        ( retractall(web_terminal_mode(_)),
          assertz(web_terminal_mode(Mode))
        )
    ).

record_web_terminal_output(Text) :-
    with_mutex(
        web_terminal_output,
        (   (   retract(web_terminal_output_sequence(Previous))
            ->  Sequence is Previous + 1
            ;   Sequence = 1
            ),
            assertz(web_terminal_output_sequence(Sequence)),
            assertz(web_terminal_output_entry(Sequence, Text)),
            findall(Id, web_terminal_output_entry(Id, _), Ids),
            length(Ids, Length),
            Excess is Length - 1000,
            (   Excess > 0
            ->  length(Removed, Excess),
                append(Removed, _, Ids),
                forall(member(Id, Removed),
                       retractall(web_terminal_output_entry(Id, _)))
            ;   true
            )
        )
    ).

drain_web_terminal_output(Queue, Chunks) :-
    collect_web_terminal_output(Queue, [], ReversedParts),
    (   ReversedParts == []
    ->  Chunks = []
    ;   reverse(ReversedParts, Parts),
        atomics_to_string(Parts, "", Text),
        Chunks = [Text]
    ).

collect_web_terminal_output(Queue, Parts, Collected) :-
    (   thread_get_message(Queue, output(Text), [timeout(0)])
    ->  collect_web_terminal_output(Queue, [Text|Parts], Collected)
    ;   Collected = Parts
    ).

normalize_web_command(takeLocation(Input), Variables, take_location(Region)) :-
    !,
    input_region(Variables, Input, Region).
normalize_web_command(placeTroops(Input, Count), Variables,
                      place_troops(Region, Count)) :-
    !,
    input_region(Variables, Input, Region),
    integer(Count),
    Count > 0.
normalize_web_command(placeAutomatic, _, place_automatic) :- !.
normalize_web_command(draft(Input, Count), Variables, draft(Region, Count)) :-
    !,
    input_region(Variables, Input, Region),
    integer(Count),
    Count > 0.
normalize_web_command(move(FromInput, ToInput, Count), Variables,
                      move(From, To, Count)) :-
    !,
    input_region(Variables, FromInput, From),
    input_region(Variables, ToInput, To),
    integer(Count),
    Count > 0.
normalize_web_command(attack(FromInput, Count, ToInput, Guards), Variables,
                      web_attack(From, Count, To, Guards)) :-
    !,
    input_region(Variables, FromInput, From),
    input_region(Variables, ToInput, To),
    integer(Count),
    integer(Guards).
normalize_web_command(endTurn, _, end_turn) :- !.
normalize_web_command(risk, _, risk) :- !.
normalize_web_command(listRisk, _, list_risks) :- !.
normalize_web_command(commands, _, commands) :- !.
normalize_web_command(terminate, _, reset_game) :- !.
normalize_web_command(checkSelfDetail, _, check_self_detail) :- !.
normalize_web_command(checkListPlayers, _, check_list_players) :- !.
normalize_web_command(checkRegionDetail(Input), Variables,
                      check_region_detail(Region)) :-
    !,
    input_region(Variables, Input, Region).
normalize_web_command(checkPlayerDetail(Input), Variables,
                      check_player_detail(Name)) :-
    !,
    input_player_name(Variables, Input, Name).
normalize_web_command(checkPlayerTerritories(Input), Variables,
                      check_player_territories(Name)) :-
    !,
    input_player_name(Variables, Input, Name).
normalize_web_command(startGame, _, start_game) :- !.
normalize_web_command(Goal, _, direct(Goal)) :-
    web_server_host(Host),
    memberchk(Host, [localhost, '127.0.0.1']),
    !.
normalize_web_command(_, _, _) :-
    throw(error(permission_error(execute, web_command, unsupported), _)).

input_region(_, Input, Region) :-
    nonvar(Input),
    atom(Input),
    region_code(Input, Region),
    !.
input_region(Variables, Input, Region) :-
    input_player_name(Variables, Input, Name),
    region_code(Name, Region),
    !.
input_region(_, _, _) :-
    throw(error(domain_error(region_code, invalid), _)).

input_player_name(_, Input, Input) :-
    nonvar(Input),
    atom(Input),
    !.
input_player_name(_, Input, Name) :-
    nonvar(Input),
    string(Input),
    !,
    atom_string(Name, Input).
input_player_name(Variables, Input, Name) :-
    var(Input),
    member(VariableName=Variable, Variables),
    Variable == Input,
    VariableName \== '_',
    atom_string(Name, VariableName),
    !.
input_player_name(_, _, _) :-
    throw(error(domain_error(player_name, invalid), _)).

call_web_command(take_location(Region)) :-
    takeLocation(Region).
call_web_command(place_troops(Region, Count)) :-
    placeTroops(Region, Count).
call_web_command(place_automatic) :-
    placeAutomatic.
call_web_command(draft(Region, Count)) :-
    draft(Region, Count).
call_web_command(move(From, To, Count)) :-
    move(From, To, Count).
call_web_command(web_attack(From, Count, To, Guards)) :-
    web_attack(From, Count, To, Guards).
call_web_command(end_turn) :-
    endTurn.
call_web_command(risk) :-
    risk.
call_web_command(list_risks) :-
    listRisk.
call_web_command(commands) :-
    commands.
call_web_command(reset_game) :-
    clear_web_terminal_output,
    terminate.
call_web_command(check_self_detail) :-
    checkSelfDetail.
call_web_command(check_list_players) :-
    checkListPlayers.
call_web_command(check_region_detail(Region)) :-
    checkRegionDetail(Region).
call_web_command(check_player_detail(Name)) :-
    checkPlayerDetail(Name).
call_web_command(check_player_territories(Name)) :-
    checkPlayerTerritories(Name).
call_web_command(start_game) :-
    startGame.
call_web_command(direct(Goal)) :-
    call(Goal).

clear_web_terminal_output :-
    web_terminal_output_queue(Queue),
    with_mutex(
        web_terminal_drain,
        (   drain_web_terminal_output(Queue, _),
            with_mutex(
                web_terminal_output,
                (   web_terminal_output_sequence(PreviousSequence),
                    NextSequence is PreviousSequence + 1,
                    retractall(web_terminal_output_sequence(_)),
                    assertz(web_terminal_output_sequence(NextSequence)),
                    retractall(web_terminal_output_entry(_, _)),
                    retractall(web_log_sequence(_)),
                    retractall(web_log_entry(_, _, _)),
                    web_terminal_clear_generation(PreviousGeneration),
                    NextGeneration is PreviousGeneration + 1,
                    retractall(web_terminal_clear_generation(_)),
                    assertz(web_terminal_clear_generation(NextGeneration))
                )
            )
        )
    ).

record_web_log(Command, Output) :-
    (   retract(web_log_sequence(Previous))
    ->  Sequence is Previous + 1
    ;   Sequence = 1
    ),
    assertz(web_log_sequence(Sequence)),
    assertz(web_log_entry(Sequence, Command, Output)),
    findall(Id, web_log_entry(Id, _, _), Ids),
    length(Ids, Length),
    Excess is Length - 60,
    (   Excess > 0
    ->  length(Removed, Excess),
        append(Removed, _, Ids),
        forall(member(Id, Removed), retractall(web_log_entry(Id, _, _)))
    ;   true
    ).

web_snapshot(State) :-
    (   phase(Phase)
    ->  true
    ;   Phase = not_started
    ),
    (   current_player(Current)
    ->  true
    ;   Current = ''
    ),
    (   Current \== '',
        Phase \== over,
        next_player(Current, Next)
    ->  true
    ;   Next = ''
    ),
    (   turn_order(Order)
    ->  true
    ;   Order = []
    ),
    findall(EliminatedPlayer, eliminated(EliminatedPlayer), EliminatedPlayers),
    append(Order, EliminatedPlayers, Names),
    findall(_{code: Region, owner: Owner, troops: Troops},
            web_region(Region, Owner, Troops),
            Territories),
    (   map_regions(MapBoxes)
    ->  findall(_{code: Code, top: Top, left: Left, bottom: Bottom, right: Right},
                ( member(region_box(Code, _, box(Top, Left, Bottom, Right)),
                         MapBoxes) ),
                MapRegions)
    ;   MapRegions = []
    ),
    maplist(web_player(Current), Names, Players),
    findall(_{id: Id, command: Command, output: Output},
            web_log_entry(Id, Command, Output),
            Logs),
    (   turn_order(_)
    ->  Running = true
    ;   Running = false
    ),
    (   has_attacked
    ->  Attacked = true
    ;   Attacked = false
    ),
    (   moves_made(Moves)
    ->  true
    ;   Moves = 0
    ),
    with_output_to(string(CommandText), commands),
    split_string(CommandText, "\n", " \t\r", CommandLines),
    exclude(command_listing_header, CommandLines, AvailableCommands),
    State = _{
        running: Running,
        phase: Phase,
        currentPlayer: Current,
        nextPlayer: Next,
        players: Players,
        territories: Territories,
        mapRegions: MapRegions,
        logs: Logs,
        hasAttacked: Attacked,
        movesMade: Moves,
        turnOrder: Order,
        availableCommands: AvailableCommands
    }.

command_listing_header("").
command_listing_header(Line) :-
    sub_string(Line, 0, 18, _, "Commands available").

replace_cached_state(State) :-
    retractall(web_cached_state(_)),
    assertz(web_cached_state(State)).

web_region(Region, Owner, Troops) :-
    region(_, Region),
    (   region_owner(Region, RegionOwner)
    ->  Owner = RegionOwner,
        region_troops(Region, Troops)
    ;   Owner = '',
        Troops = 0
    ).

web_player(Current, Name, Player) :-
    aggregate_all(count, region_owner(_, Name), RegionCount),
    active_troops(Name, ActiveTroops),
    (   player_troops(Name, ReserveTroops)
    ->  true
    ;   ReserveTroops = 0
    ),
    (   eliminated(Name)
    ->  Eliminated = true
    ;   Eliminated = false
    ),
    (   Current == Name
    ->  Active = true
    ;   Active = false
    ),
    Player = _{
        name: Name,
        regionCount: RegionCount,
        activeTroops: ActiveTroops,
        reserveTroops: ReserveTroops,
        active: Active,
        eliminated: Eliminated
    }.

web_attack(_, _, _, _) :-
    \+ phase(play), !,
    write('You cannot attack right now.'), nl.
web_attack(_, _, _, _) :-
    has_attacked, !,
    write('You have already attacked this turn.'), nl.
web_attack(FromInput, Count, ToInput, Guards) :-
    current_player(Player),
    web_attack_source_status(Player, FromInput, Count, Source, SourceStatus),
    (   SourceStatus == valid
    ->  web_attack_target_status(Player, Source, ToInput, Count, Guards,
                                Target, TargetStatus),
        (   TargetStatus == valid
        ->  resolve_web_attack(Player, Source, Count, Target, Guards)
        ;   report_web_attack_error(TargetStatus, Count)
        )
    ;   report_web_attack_error(SourceStatus, Count)
    ).

web_attack_source_status(Player, Input, Count, Source, Status) :-
    (   region_code(Input, Source)
    ->  (   can_attack_from(Player, Source)
        ->  region_troops(Source, Available),
            (   integer(Count), Count > 0, Count < Available
            ->  Status = valid
            ;   Status = invalid_attackers
            )
        ;   Status = invalid_source
        )
    ;   Status = missing_source
    ).

web_attack_target_status(Player, Source, Input, Count, Guards, Target, Status) :-
    (   region_code(Input, Target)
    ->  (   enemy_neighbour(Player, Source, Target)
        ->  (   integer(Guards), between(1, Count, Guards)
            ->  Status = valid
            ;   Status = invalid_guards
            )
        ;   Status = invalid_target
        )
    ;   Status = missing_target
    ).

report_web_attack_error(missing_source, _) :-
    write('That source region does not exist.'), nl.
report_web_attack_error(invalid_source, _) :-
    write('That region cannot attack an enemy right now.'), nl.
report_web_attack_error(invalid_attackers, _) :-
    write('Choose a positive number of attackers and leave 1 troop behind.'), nl.
report_web_attack_error(missing_target, _) :-
    write('That target region does not exist.'), nl.
report_web_attack_error(invalid_target, _) :-
    write('The target must be an unprotected neighbouring enemy region.'), nl.
report_web_attack_error(invalid_guards, Count) :-
    format('The conquered region needs 1 to ~w guards.~n', [Count]).

resolve_web_attack(Player, Source, Count, Target, Guards) :-
    region_owner(Target, Defender),
    region_troops(Target, Defenders),
    assertz(has_attacked),
    format('~w attacks ~w from ~w with ~w troops.~n', [Player, Target, Source, Count]),
    roll_army(Player, Count, attack_die(Player), AttackScore),
    roll_army(Defender, Defenders, defend_die(Defender), DefendScore),
    end_drought(Defender),
    (   AttackScore > DefendScore
    ->  format('~w wins the battle.~n', [Player]),
        finish_conquest(Player, Source, Target, Defender, Guards)
    ;   repel(Player, Source, Count, Defender, Target)
    ).
