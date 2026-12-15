# Dictionary

Purpose: keep your own word list with several pronunciations per entry. The program does not supply words or pronunciations and does not check them; entries are what you type or import.

Open the **Dictionary** tab. The list is on the left, the entry form on the right.

## Steps

1. **New**, then fill in **Headword** and **Language** (both required; the language is your own tag). Add pronunciations one per line as `ipa: …`, `reio: …` or `other: …`. Gloss, notes and source are optional. Press **Save entry**.
2. Pick an entry in the list to edit it, then **Save entry**. **Delete entry** removes it.
3. The search box matches words (all must match) in any field; ASCII letters ignore case.
4. **Export…** writes everything to a file you choose. **Import…** reads such a file and shows a preview before anything changes; see `reio-dictionary(5)` for the four choices. Existing entries are replaced only if you pick **Replace conflicting**.

## Good to know

- Changes are stored immediately (atomically) in `~/.local/share/reio-studio/dictionary.json`; there is no Save button for the dictionary. See `reio-dictionary(5)` for backups.
- An entry with the same headword and language as an existing one is refused, never merged.
- Imported entries are marked `[imported]` and are read-only. **Copy to new** copies the form so you can change the headword or language and save it as your own.
- If the store file is unreadable or invalid, the program says so and does not overwrite it. Use **Export…** to keep your changes.
- Pronunciation lines in the `reio` system show with the RE_iO Script font.
