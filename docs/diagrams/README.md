# Diagram exports

1. Open either `.mmd` file as text and paste it into [Mermaid Live](https://mermaid.live).
2. Adjust the theme/layout and export PNG with an opaque background.
3. Save the PNG beside its source, using the same filename stem.
4. Replace the corresponding Mermaid code block with the Markdown below.

In `docs/ARCHITECTURE.md`, under **Request sequence**:

```markdown
![Request sequence](diagrams/request-sequence.png)
```

In the root `README.md`, under **How it works**:

```markdown
![How Subtitles works](docs/diagrams/how-it-works.png)
```

Keep the source links below the images. Update the `.mmd` file when editing a
diagram; if an inline Mermaid copy remains, update that too. PNGs are not generated
by the app build.
