(* Each test runs with HOME pointed at a fresh temp directory so tests are
   isolated from each other and from the user's real clip history. *)

let with_tmp_home f =
  let dir = Filename.temp_file "clip_test_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o700;
  let old = try Some (Sys.getenv "HOME") with Not_found -> None in
  Unix.putenv "HOME" dir;
  Fun.protect f ~finally:(fun () ->
    (match old with
     | Some v -> Unix.putenv "HOME" v
     | None -> Unix.putenv "HOME" ".");
    let db = Filename.concat dir ".clip.sqlite" in
    List.iter
      (fun p -> try Sys.remove p with Sys_error _ -> ())
      [ db; db ^ "-wal"; db ^ "-shm" ];
    (try Unix.rmdir dir with Unix.Unix_error _ -> ()))

let test name f =
  with_tmp_home f;
  Printf.printf "PASS  %s\n%!" name

let () =
  test "store and retrieve" (fun () ->
    Clip.store "hello";
    assert (Clip.get 1 = Some "hello"));

  test "empty history returns None" (fun () ->
    assert (Clip.get 1 = None));

  test "most recent entry is returned first" (fun () ->
    Clip.store "first";
    Clip.store "second";
    Clip.store "third";
    assert (Clip.get 1 = Some "third");
    assert (Clip.get 2 = Some "second");
    assert (Clip.get 3 = Some "first"));

  test "out-of-range index returns None" (fun () ->
    Clip.store "only";
    assert (Clip.get 2 = None));

  test "clear_history removes all entries" (fun () ->
    Clip.store "hello";
    Clip.clear_history ();
    assert (Clip.get 1 = None));

  test "consecutive duplicates are not stored" (fun () ->
    Clip.store "hello";
    Clip.store "hello";
    assert (Clip.get 1 = Some "hello");
    assert (Clip.get 2 = None));

  test "non-consecutive duplicates are stored" (fun () ->
    Clip.store "hello";
    Clip.store "world";
    Clip.store "hello";
    assert (Clip.get 1 = Some "hello");
    assert (Clip.get 2 = Some "world");
    assert (Clip.get 3 = Some "hello"))
