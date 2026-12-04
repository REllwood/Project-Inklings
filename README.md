<p align="center">
  <img src=".github/assets/icon.png" width="128" height="128" alt="The Inklings app icon">
</p>

<h1 align="center">Inklings</h1>

<p align="center">
  A writing app for the Mac, with an AI companion beside the page.<br>
  It helps you draft, brainstorm, catch plot holes and get past a blank page.
</p>

<p align="center">
  <a href="https://github.com/REllwood/Project-Inklings/releases/latest">Download for macOS</a>
</p>

![The Lighthouse Door open in Inklings. The companion has reviewed the manuscript and found that chapter 1 and the story bible give two different dates for a death.](.github/assets/screenshots/review.png)

Inklings is built for long writing. Novels come first, and short stories, non-fiction, essays and speeches work too. The companion reads your chapter, your notes and your story bible, and it answers in a panel beside the page. It never changes your words unless you ask it to.

You choose the companion. It can run entirely on your Mac with Apple Intelligence, LM Studio or Ollama, or it can use Claude Code or Codex with your own subscription.

## What it does

- A quiet, centred page with Markdown styling as you type, Paper, Sepia and Night themes, focus mode, typewriter scrolling and read aloud.
- Ask for the next few lines and they appear faintly in the page. Tab keeps them and Escape dismisses them. You can also rewrite, expand or tighten any passage, or change its tone.
- Brainstorm what happens next, plot twists, stakes, characters, names, settings, subplots, endings and titles, from your premise and notes.
- Review the manuscript for plot holes and continuity, pacing, characters and line edits, or get a beta reader's view. Each note quotes the passage it is about and links straight to it.
- When you are stuck, get questions to answer, three ways forward, the next few beats, a rough draft to push against, or a sprint timer.
- Keep characters, places, objects and lore in a story bible. The companion checks your manuscript against it, and you can interview any character in their own voice.
- Speeches show their speaking time against your target, and the companion can rewrite lines for the ear.
- Export to Word, a book-style PDF, Rich Text, Markdown or plain text.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src=".github/assets/screenshots/continue.png" alt="A suggested continuation shown faintly in the page, with Tab to keep and Escape to dismiss"></td>
    <td width="50%"><img src=".github/assets/screenshots/ideas.png" alt="The Ideas tab with suggestions for what happens next"></td>
  </tr>
  <tr>
    <td>Suggestions appear in the page. Tab keeps them, Escape dismisses them.</td>
    <td>Ideas come from your premise, your notes and the page you are on.</td>
  </tr>
  <tr>
    <td><img src=".github/assets/screenshots/bible.png" alt="A character page in the story bible, with the character answering questions in an interview"></td>
    <td><img src=".github/assets/screenshots/speech.png" alt="A wedding toast with its speaking time and the speech writing tools"></td>
  </tr>
  <tr>
    <td>Interview a character from your story bible.</td>
    <td>Speeches show their speaking time as you write.</td>
  </tr>
  <tr>
    <td><img src=".github/assets/screenshots/library.png" alt="The library with four projects and a twelve-day writing streak"></td>
    <td><img src=".github/assets/screenshots/paper.png" alt="The page in the light Paper theme, with the Unstick tab open"></td>
  </tr>
  <tr>
    <td>The library shows today's word count and your streak.</td>
    <td>The Paper theme, with ways to get unstuck.</td>
  </tr>
</table>

## Choose your companion

| Companion | Where your text goes | What you need |
| --- | --- | --- |
| Apple Intelligence | Stays on your Mac | A Mac with Apple Intelligence turned on |
| LM Studio | Stays on your Mac | LM Studio with a chat model loaded and its local server started |
| Ollama | Stays on your Mac | Ollama with a model pulled |
| Claude Code | Sent to Anthropic | The `claude` command-line tool, signed in with your Claude subscription |
| Codex | Sent to OpenAI | The `codex` command-line tool, signed in with your ChatGPT subscription |

Settings shows which companions are ready. Turn on **Coach only** if you want feedback, questions and ideas, but never prose written for you.

<p align="center">
  <img src=".github/assets/screenshots/settings.png" width="560" alt="The companion settings, listing the five companions and whether each one keeps your text on your Mac">
</p>

## Install

1. Download `Inklings.zip` from the [latest release](https://github.com/REllwood/Project-Inklings/releases/latest).
2. Unzip it and drag Inklings into your Applications folder.
3. Inklings is not notarised by Apple yet, so macOS blocks it the first time you open it. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

Inklings needs a Mac with Apple silicon and macOS 26 or later.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/REllwood/Project-Inklings.git
cd Project-Inklings
xcodebuild -project Inklings.xcodeproj -scheme Inklings -configuration Release -derivedDataPath .build/xcode build
open .build/xcode/Build/Products/Release/Inklings.app
```

You can also open `Inklings.xcodeproj` in Xcode and press Run. The project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so run `xcodegen generate` after you change that file.

## Files and privacy

Projects are plain files in `~/Library/Application Support/Inklings/Projects`, with one Markdown file per chapter, so you can back them up or open them in any editor.

Inklings only sends text when you ask the companion for something, and only to the companion you chose. Claude Code runs with its tools turned off, and Codex runs read-only. Both run in an empty folder of their own, without your plugins or hooks, and are told not to run commands or read files.

The sample projects in these screenshots, including the novel *The Lighthouse Door* and its writing streak, were made up for this README. The companion's replies are real: the review is from Codex, and the rest are from Apple Intelligence.

## Licence

Inklings is released under the [MIT Licence](LICENSE).
