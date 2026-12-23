:- prolog_load_context(directory, DeploymentDirectory),
   directory_file_path(DeploymentDirectory, '..', RepositoryDirectory),
   directory_file_path(RepositoryDirectory, 'game', GameDirectory),
   directory_file_path(GameDirectory, 'main.pl', MainFile),
   ensure_loaded(MainFile).

:- initialization(start_render_server, main).

start_render_server :-
    getenv('PORT', PortText),
    atom_number(PortText, Port),
    startWebServer(Port, '0.0.0.0'),
    thread_get_message(_).
