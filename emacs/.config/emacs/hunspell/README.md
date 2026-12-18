# Hunspell dictionaries

Patched copies of the `sv_SE` and `en_US` Hunspell dictionaries, used by
Emacs on every machine via `DICPATH` (set in `init.el`, ispell section).
Only the `hunspell` program needs to be installed; system dictionaries
are not used.

## Patch

Both `.aff` files have `'` added to `WORDCHARS`. Without it, Hunspell
splits `doesn't` into `doesn` + `t`, and Emacs ispell (which derives its
word characters from the same line) does too, so contractions get
flagged as misspelled.

## Updating

To update a dictionary, replace its `.aff`/`.dic` with a newer upstream
copy, then re-add `'` to the `WORDCHARS` line (and the `# PATCHED`
comment above it).

Licenses: see `sv_SE-license.txt` and `en_US-license.txt`.
