(lang dune 3.21)

(name clip)

(generate_opam_files true)

(package
 (name clip)
 (synopsis "Clipboard history manager backed by SQLite")
 (description
  "Pipe into clip to copy, pipe out of clip to paste. History is stored in ~/.clip.sqlite and accessible by index.")
 (depends ocaml sqlite3)
 (tags ("clipboard" "history" "sqlite")))
