/- Theorem 4. A glob pattern is a word with a
* or ? that has no backslash before it; the
shell replaces it by the names of the files it
matches, as in ls *.txt. When the user presses
Tab on a file name, what Tab writes is never a
glob pattern, even for a file named my*file. -/

-- *completion-escaped-characters*
def escapedChars : List Char :=
  [' ', '\x22', '\'', '\\', '$', '*', '?',
   '(', ')', '&']

-- Mirrors completion--escape, as in Theorem 1:
-- (loop for char across text
--       for index from 0
--       do (when (or (member char ...)
--                    (and escape-leading-tilde
--                         (zerop index)
--                         (char= char #\~)))
--            (write-char #\\ escaped))
--          (write-char char escaped))
def completionEscape (tilde : Bool) :
    Nat → List Char → List Char
  | _, [] => []
  | index, char :: rest =>
    (if escapedChars.contains char ||
        (tilde && index == 0 && char == '~')
     then ['\\'] else []) ++
    char ::
      completionEscape tilde (index + 1) rest

-- Mirrors glob-pattern-p (expand.lisp):
-- (loop with index = 0
--       while (< index (length text))
--       do (cond ((char= char #\\)
--                 (incf index 2))
--                ((member char '(#\* #\?))
--                 (return t))
--                (t (incf index)))
--       finally (return nil))
-- A lone final backslash skips past the end.
def globPatternP : List Char → Bool
  | [] => false
  | [char] => char = '*' ∨ char = '?'
  | char :: next :: rest =>
    if char = '\\' then globPatternP rest
    else if char = '*' ∨ char = '?' then true
    else globPatternP (next :: rest)

theorem tab_no_glob (tilde : Bool)
    (name : List Char) : ∀ index : Nat,
    globPatternP (completionEscape tilde
      index name) = false := by
  induction name with
  | nil => intro index; rfl
  | cons c cs ih =>
    intro index
    have hi := ih (index + 1)
    by_cases h : (escapedChars.contains c ||
        (tilde && index == 0 && c == '~')) = true
    · simp only [completionEscape, h,
        ↓reduceIte, List.cons_append,
        List.nil_append]
      simp [globPatternP, hi]
    · have hc : c ≠ '\\' ∧ c ≠ '*' ∧
          c ≠ '?' := by
        refine ⟨?_, ?_, ?_⟩ <;> intro e <;>
          subst e <;> simp [escapedChars] at h
      simp only [completionEscape, h]
      rcases hX : completionEscape tilde
          (index + 1) cs with _ | ⟨n, X⟩ <;>
        simp_all [globPatternP]

def str (cs : List Char) : String :=
  String.join (cs.map toString)

-- Run: lean --run 04-no-glob.lean
-- To check that this model mirrors cclsh, type
-- at the cclsh prompt, in this folder,
--   snippet 04-no-glob.snippet.lisp
-- Both programs must print the same lines.
def main : IO Unit := do
  for w in ["*.txt", "n?tes", "a\\*b", "notes",
      "a\\"] do
    IO.println (w ++ "  glob: " ++
      (if globPatternP w.toList
       then "yes" else "no"))
  for n in ["my*file", "what?", "notes.txt"] do
    let t := completionEscape true 0 n.toList
    IO.println (n ++ "  Tab: " ++ str t ++
      "  glob: " ++
      (if globPatternP t then "yes" else "no"))
