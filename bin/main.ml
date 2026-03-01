let usage = "Usage:\n  <cmd> | clip       copy stdin into history\n  clip [N]            paste Nth most recent entry (default: 1)\n  clip list           show history\n  clip clear          clear all history"

let paste n =
  match Clip.get n with
  | Some s -> print_string s
  | None ->
    if n = 1 then (Printf.eprintf "clip: history is empty\n"; exit 1)
    else (Printf.eprintf "clip: no entry #%d in history\n" n; exit 1)

let () =
  if not (Unix.isatty Unix.stdin) then begin
    (* Copy mode: read from stdin and store *)
    let content = Clip.read_stdin () in
    if content <> "" then Clip.store content
  end else
    match Sys.argv with
    | [| _ |] -> paste 1
    | [| _; ("list" | "ls") |] -> Clip.list_history ()
    | [| _; "clear" |] -> Clip.clear_history ()
    | [| _; arg |] -> (
        match int_of_string_opt arg with
        | Some n when n >= 1 -> paste n
        | _ -> Printf.eprintf "%s\n" usage; exit 1)
    | _ -> Printf.eprintf "%s\n" usage; exit 1
