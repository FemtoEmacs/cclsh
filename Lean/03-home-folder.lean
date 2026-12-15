/- Theorem 3. The home folder is the folder
named by the HOME variable. When a word of a
command line is ~ alone or starts with ~/, the
shell replaces that ~ by the home folder, as in
ls ~/notes.txt. When the user presses Tab on a
file name, what Tab writes is never changed by
this replacement, even for a file named ~. -/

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

-- Mirrors tilde-expand (expand.lisp).
-- (home-directory) reads HOME, so the model
-- receives its value as the argument home.
-- (cond ((string= word "~") (home-directory))
--       ((and (> (length word) 1)
--             (char= (char word 0) #\~)
--             (char= (char word 1) #\/))
--        (concatenate 'string (home-directory)
--                     (subseq word 1)))
--       (t word))
def tildeExpand (home word : List Char) :
    List Char :=
  if word = ['~'] then home
  else if word.length > 1 ∧
      word.head? = some '~' ∧
      word[1]? = some '/' then
    home ++ word.drop 1
  else word

-- What Tab writes never starts with ~.
theorem head_not_tilde (name : List Char) :
    (completionEscape true 0 name).head? ≠
      some '~' := by
  cases name with
  | nil => simp [completionEscape]
  | cons c cs =>
    simp only [completionEscape]
    split
    · simp
    · rename_i hC
      intro e; simp at e; subst e; simp at hC

theorem tab_and_home (home name : List Char) :
    tildeExpand home (completionEscape true 0
      name) = completionEscape true 0 name := by
  have hh := head_not_tilde name
  have h1 : completionEscape true 0 name ≠
      ['~'] := by
    intro e; rw [e] at hh; exact hh rfl
  have h2 : ¬ ((completionEscape true 0
      name).length > 1 ∧
      (completionEscape true 0 name).head? =
        some '~' ∧
      (completionEscape true 0 name)[1]? =
        some '/') := fun h => hh h.2.1
  unfold tildeExpand
  rw [if_neg h1, if_neg h2]

def str (cs : List Char) : String :=
  String.join (cs.map toString)

-- Run: lean --run 03-home-folder.lean
-- To check that this model mirrors cclsh, type
-- at the cclsh prompt, in this folder,
--   snippet 03-home-folder.snippet.lisp
-- Both programs must print the same lines.
def main : IO Unit := do
  let home := "/home/ana".toList
  for w in ["~", "~/notes.txt", "~notes",
      "\\~", "a~b"] do
    IO.println (w ++ "  tilde-expand: " ++
      str (tildeExpand home w.toList))
  for n in ["~", "~notes", "notes.txt"] do
    let t := completionEscape true 0 n.toList
    IO.println (n ++ "  Tab: " ++ str t ++
      "  tilde-expand: " ++
      str (tildeExpand home t))
