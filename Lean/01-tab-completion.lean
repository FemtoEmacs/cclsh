/-
A few theorems to bring evidence that the
CCLSH shell, the terminal emulator and their
installers are correct.
-/
/- Theorem 1. When the user presses Tab on a
file name, cclsh completes the name with a
backslash before each of these characters:
space " ' \ $ * ? ( ) &, and ~ at the start of
the name. When the line runs, the command
receives the original file name as a single
argument with the added backslashes removed. -/

-- *completion-escaped-characters*
def escapedChars : List Char :=
  [' ', '\x22', '\'', '\\', '$', '*', '?',
   '(', ')', '&']

-- Mirrors completion--escape:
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

-- Mirrors escape-remove:
-- (cond ((and (char= char #\\)
--             (< (1+ index) length))
--        (write-char (char text (1+ index))
--                    clean)
--        (incf index 2))
--       (t (write-char char clean)
--          (incf index)))
def escapeRemove : List Char → List Char
  | [] => []
  | [char] => [char]
  | char :: next :: rest =>
    if char = '\\' then next :: escapeRemove rest
    else char :: escapeRemove (next :: rest)

theorem tab_completion (tilde : Bool)
    (name : List Char) : ∀ index : Nat,
    escapeRemove (completionEscape tilde
      index name) = name := by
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
      simp [escapeRemove, hi]
    · have hc : c ≠ '\\' := by
        intro e; subst e
        simp [escapedChars] at h
      simp only [completionEscape, h]
      rcases hX : completionEscape tilde
          (index + 1) cs with _ | ⟨n, X⟩ <;>
        simp_all [escapeRemove]

def str (cs : List Char) : String :=
  String.join (cs.map toString)

-- Run: lean --run 01-tab-completion.lean
-- To check that this model mirrors cclsh, type
-- at the cclsh prompt, in this folder,
--   snippet 01-tab-completion.snippet.lisp
-- It gives the same names to cclsh's own
-- completion--escape and escape-remove.
-- Both programs must print the same lines.
def main : IO Unit := do
  for n in ["notes.txt", "file with spaces.txt",
      "a\\b", "~", "(x) & $y*?"] do
    let t := completionEscape true 0 n.toList
    let r := escapeRemove t
    IO.println (n ++ "  Tab: " ++ str t ++
      "  escape-remove: " ++ str r)
