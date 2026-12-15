/- Theorem 2. A hidden file is a file whose
name starts with a dot, such as .profile. A
glob pattern is a word with * or ?, such as
*.txt. When a glob pattern does not start with
a dot, no hidden file matches it. So echo *
does not list .profile, but echo .* does. -/

-- Mirrors the last loop of glob-match-p:
-- (loop while (and (< pattern-index
--                     pattern-length)
--                  (char= (char pattern
--                    pattern-index) #\*))
--       do (incf pattern-index))
partial def skipStars (pattern : List Char)
    (i : Nat) : Nat :=
  if pattern[i]? == some '*' then
    skipStars pattern (i + 1)
  else i

-- Mirrors the main loop of glob-match-p
-- (expand.lisp). The Lisp variables
-- pattern-index, name-index, star-rest and
-- star-end are the arguments; each setf or
-- incf is a new call with the new values.
-- partial: Lean is not asked to prove that the
-- loop ends, as Lisp is not.
partial def globLoop (pattern name : List Char)
    (patIdx nameIdx : Nat)
    (starRest : Option Nat) (starEnd : Nat) :
    Bool :=
  -- token = (when (< pattern-index
  --   pattern-length) (char pattern ...))
  let token := pattern[patIdx]?
  let escaped := token == some '\\'
  -- while (< name-index name-length)
  if nameIdx < name.length then
    -- ((eql token #\*) (setf star-rest
    --   (incf pattern-index) star-end ...))
    if token == some '*' then
      globLoop pattern name (patIdx + 1) nameIdx
        (some (patIdx + 1)) nameIdx
    -- ((if escaped-p (char= next char)
    --   (or (eql token #\?) (eql token char)))
    --  (incf pattern-index (if escaped-p 2 1))
    --  (incf name-index))
    else if (if escaped then
        pattern[patIdx + 1]? == name[nameIdx]?
      else token == some '?' ||
        token == name[nameIdx]?) then
      globLoop pattern name
        (patIdx + (if escaped then 2 else 1))
        (nameIdx + 1) starRest starEnd
    -- (star-rest (setf pattern-index star-rest
    --   name-index (incf star-end)))
    -- (t (return-from glob-match-p nil))
    else match starRest with
      | some rest =>
        globLoop pattern name rest (starEnd + 1)
          starRest (starEnd + 1)
      | none => false
  -- skip the final stars, then
  -- (= pattern-index pattern-length)
  else skipStars pattern patIdx == pattern.length

-- Mirrors glob-match-p. Its first test:
-- (when (and (plusp name-length)
--            (char= (char name 0) #\.)
--            (not (and (plusp pattern-length)
--                 (char= (char pattern 0) #\.))))
--   (return-from glob-match-p nil))
def globMatchP (pattern name : List Char) :
    Bool :=
  if name.head? = some '.' ∧
      ¬ pattern.head? = some '.' then false
  else globLoop pattern name 0 0 none 0

theorem hidden_files (pattern rest : List Char)
    (h : pattern.head? ≠ some '.') :
    globMatchP pattern ('.' :: rest) = false := by
  simp [globMatchP, h]

-- Run: lean --run 02-hidden-files.lean
-- To check that this model mirrors cclsh, type
-- at the cclsh prompt, in this folder,
--   snippet 02-hidden-files.snippet.lisp
-- It gives the same patterns and names to
-- cclsh's own glob-match-p.
-- Both programs must print the same lines.
def main : IO Unit := do
  for (p, n) in [("*", ".profile"),
      (".*", ".profile"),
      ("?profile", ".profile"),
      ("*.txt", "notes.txt"),
      ("*.txt", "notes.lisp"),
      ("n?tes.*", "notes.txt"),
      ("*s*s*", "spaces"), ("a\\*b", "a*b"),
      ("a\\*b", "axb")] do
    let m := globMatchP p.toList n.toList
    IO.println (p ++ "  " ++ n ++ "  " ++
      (if m then "yes" else "no"))
