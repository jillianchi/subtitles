# Frozen prompt comparison

The Mandarin is a short excerpt transcribed from the public-video screenshot
supplied by the user, not an audio-verified full transcript. Both requests use
exactly the same source and single-item batch envelope. They were exported
offline through TranslationWire.body from these published app revisions:

- before.json: ca7adac (v0.9.5, original prompt)
- after.json: 2fc957d (v0.9.6, general prompt)

Only messages[0].content differs. These are frozen experiment inputs, not a
dynamic mirror of future app versions. There is no key or model output here.
No model call was made to export them. The review question is whether 人工 stays
identifiable as the Chinese term being explained, instead of claiming the English
word “artificial” means “manual”. Natural equivalent wording is acceptable.
This targeted development example is not an independent test set.

From the repository root, run `python3 Tools/compare_translation.py` for a
no-network preview. Add `--send` for two explicitly confirmed paid requests.
No audio is sent. See [utility setup](../../Tools/README.md).
