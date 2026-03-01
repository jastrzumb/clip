let db_path () =
  let home =
    try Sys.getenv "HOME"
    with Not_found -> (
      try Sys.getenv "USERPROFILE"
      with Not_found ->
        Printf.eprintf "clip: HOME and USERPROFILE unset, using current directory\n";
        ".")
  in
  Filename.concat home ".clip.sqlite"

let finalize stmt =
  match Sqlite3.finalize stmt with
  | Sqlite3.Rc.OK -> ()
  | rc ->
    Printf.eprintf "clip: finalize error: %s\n" (Sqlite3.Rc.to_string rc);
    exit 1

let close_db db =
  if not (Sqlite3.db_close db) then begin
    Printf.eprintf "clip: failed to close database\n";
    exit 1
  end

let open_db () =
  let path = db_path () in
  let db = Sqlite3.db_open path in
  (* Pragmas are performance hints; warn but don't abort if they fail. *)
  (match Sqlite3.exec db "PRAGMA journal_mode=WAL" with
   | Sqlite3.Rc.OK -> ()
   | rc ->
     Printf.eprintf "clip: warning: could not set WAL mode: %s\n"
       (Sqlite3.Rc.to_string rc));
  (match Sqlite3.exec db "PRAGMA synchronous=NORMAL" with
   | Sqlite3.Rc.OK -> ()
   | rc ->
     Printf.eprintf "clip: warning: could not set synchronous=NORMAL: %s\n"
       (Sqlite3.Rc.to_string rc));
  let sql =
    "CREATE TABLE IF NOT EXISTS clips (\
     id INTEGER PRIMARY KEY AUTOINCREMENT, \
     content TEXT NOT NULL, \
     created_at DATETIME DEFAULT CURRENT_TIMESTAMP)"
  in
  (match Sqlite3.exec db sql with
   | Sqlite3.Rc.OK -> ()
   | rc ->
     Printf.eprintf "clip: db init error (%s): %s\n" path (Sqlite3.Rc.to_string rc);
     exit 1);
  db

let read_stdin () =
  let buf = Buffer.create 4096 in
  let chunk = Bytes.create 4096 in
  (try
     let rec loop () =
       let n = input stdin chunk 0 4096 in
       if n > 0 then (Buffer.add_subbytes buf chunk 0 n; loop ())
     in
     loop ()
   with End_of_file -> ());
  Buffer.contents buf

let store content =
  let db = open_db () in
  (* Skip if the most recent entry is identical *)
  let stmt = Sqlite3.prepare db "SELECT content FROM clips ORDER BY id DESC LIMIT 1" in
  let duplicate =
    match Sqlite3.step stmt with
    | Sqlite3.Rc.ROW -> (
        match Sqlite3.column stmt 0 with
        | Sqlite3.Data.TEXT s -> s = content
        | _ -> false)
    | _ -> false
  in
  finalize stmt;
  if not duplicate then begin
    let stmt = Sqlite3.prepare db "INSERT INTO clips (content) VALUES (?)" in
    (match Sqlite3.bind stmt 1 (Sqlite3.Data.TEXT content) with
     | Sqlite3.Rc.OK -> ()
     | rc ->
       Printf.eprintf "clip: bind error: %s\n" (Sqlite3.Rc.to_string rc);
       exit 1);
    (match Sqlite3.step stmt with
     | Sqlite3.Rc.DONE -> ()
     | rc ->
       Printf.eprintf "clip: insert error: %s\n" (Sqlite3.Rc.to_string rc);
       exit 1);
    finalize stmt
  end;
  close_db db

(** Retrieve the nth most recent clip (1 = most recent). *)
let get n =
  let db = open_db () in
  let stmt =
    Sqlite3.prepare db
      "SELECT content FROM clips ORDER BY id DESC LIMIT 1 OFFSET ?"
  in
  (match Sqlite3.bind stmt 1 (Sqlite3.Data.INT (Int64.of_int (n - 1))) with
   | Sqlite3.Rc.OK -> ()
   | rc ->
     Printf.eprintf "clip: bind error: %s\n" (Sqlite3.Rc.to_string rc);
     exit 1);
  let result =
    match Sqlite3.step stmt with
    | Sqlite3.Rc.ROW -> (
        match Sqlite3.column stmt 0 with
        | Sqlite3.Data.TEXT s -> Some s
        | _ -> None)
    | _ -> None
  in
  finalize stmt;
  close_db db;
  result

(** Delete all clips from history. *)
let clear_history () =
  let db = open_db () in
  (match Sqlite3.exec db "DELETE FROM clips" with
   | Sqlite3.Rc.OK -> ()
   | rc ->
     Printf.eprintf "clip: clear error: %s\n" (Sqlite3.Rc.to_string rc);
     exit 1);
  close_db db

(** Print a numbered history listing (most recent first). *)
let list_history () =
  let db = open_db () in
  let stmt =
    Sqlite3.prepare db
      "SELECT content, created_at FROM clips ORDER BY id DESC LIMIT 50"
  in
  let rec loop rank =
    match Sqlite3.step stmt with
    | Sqlite3.Rc.ROW ->
      let content =
        match Sqlite3.column stmt 0 with Sqlite3.Data.TEXT s -> s | _ -> ""
      in
      let ts =
        match Sqlite3.column stmt 1 with Sqlite3.Data.TEXT s -> s | _ -> ""
      in
      let flat =
        content
        |> String.split_on_char '\n'
        |> List.map String.trim
        |> String.concat " "
      in
      let preview =
        if String.length flat > 72 then String.sub flat 0 72 ^ "..."
        else flat
      in
      Printf.printf "%3d  %-19s  %s\n" rank ts preview;
      loop (rank + 1)
    | Sqlite3.Rc.DONE -> ()
    | rc ->
      Printf.eprintf "clip: query error: %s\n" (Sqlite3.Rc.to_string rc);
      exit 1
  in
  loop 1;
  finalize stmt;
  close_db db
