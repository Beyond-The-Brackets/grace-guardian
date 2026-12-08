---
name: grace-capture
description: Attach proof to a criterion of a Grace review — a screenshot of a page, or a command's output (an API response, a benchmark, a migration's row count) — in one step. Use it after `grace_review_brief` gave you an upload address, when a criterion of your `delivery` is something a person sees (take a screenshot) or something a command shows (send its output), then put the id it prints in that criterion's `capture`.
---

# Attach proof to a Grace review criterion

The review brief from `grace_review_brief` gives an **upload address** (`…/guard/captures/<token>`), valid for that review only. This skill sends one piece of proof to it and prints the capture's id. Put that id in the matching criterion's `capture` when you call `grace_review_submit`.

Run the script that sits in this skill's base directory, `grace-capture.sh`, with `sh`. One call per criterion.

**A screenshot**, when the criterion is something a person sees. The app must be running; give the page that shows the change:

```bash
sh <this skill's base directory>/grace-capture.sh --to '<upload address>' --url http://localhost:5173/search --phone
```

`--phone` is 375×812, the default is 1280×800, `--size 1024x768` sets another. It uses Chrome or Chromium headless when one is installed, and otherwise Playwright through `npx` (the first time, that downloads a browser of about 150 MB: say so to the user before you run it).

**A command's output**, when the criterion is not something a person sees — the API's response, the benchmark, the CLI's output. The script runs the command, keeps what it prints and sends it with the command:

```bash
sh <this skill's base directory>/grace-capture.sh --to '<upload address>' --run "curl -si http://localhost:3000/refunds -d amount=600"
```

**A file you already have** (a screenshot you took, a report): `--file path/to/it.png`, and `--command "…"` if it is a text output.

What to know:
- Send only what shows the change. The reviewer sees it behind Grace's login; Grace masks secrets in text outputs, but do not send a page full of a user's personal data.
- One proof per criterion is enough: 6 per review at most, 1.5 MB per screenshot, 100 KB per output.
- If the script cannot take the screenshot (no app running, no browser), say so in the criterion's `check` rather than sending an unrelated image. A screenshot is the agent's word: it is shown next to the criterion, it never makes the criterion « seen by Grace ».
