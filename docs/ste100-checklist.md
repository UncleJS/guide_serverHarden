# STE100 checklist

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

All text of this repo uses ASD-STE100 Simplified Technical English (STE).
This checklist gives the STE rules that we use most. It does not replace the full ASD-STE100 specification.

STE applies to: docs, README files, `CLAUDE.md`, commit messages, PR text, issue text, script output, error messages and UI text.
STE does not apply to: code, commands, file names, technical names and quoted error text from other programs.

## Table of Contents

- [1. Words](#1-words)
- [2. Words to replace](#2-words-to-replace)
- [3. Sentences](#3-sentences)
- [4. Procedures](#4-procedures)
- [5. Safety text](#5-safety-text)
- [6. Paragraphs](#6-paragraphs)
- [7. Messages](#7-messages)
- [8. Quick test before you commit text](#8-quick-test-before-you-commit-text)

## 1. Words

1. Use only approved words, technical names and technical verbs.
2. Use each word with one meaning only. For example, "test" is "an action to find if a thing operates correctly". Do not use "test" with a different meaning.
3. Use a word only as its approved part of speech. For example, "test" is a noun and a verb. "Stop" is a verb.
4. Technical names are permitted: names of programs, files, commands, parts and functions. Examples: Podman, Quadlet, pod, container, image, volume, secret, unit, branch, commit, PR, runner, port.
5. Technical verbs are permitted for computer processes. Examples: install, build, deploy, commit, push, pull, merge, clone, run, click, log in.

[↑ Back to TOC](#table-of-contents)

## 2. Words to replace

| Do not write | Write |
|--------------|-------|
| ensure, verify | make sure |
| check (verb) | examine, make sure |
| utilize, leverage | use |
| need, require (verb) | must, is necessary |
| should | must (a rule) or can (a possibility) |
| get, obtain | (use an exact verb) receive, find, copy, clone |
| allow, enable (a person) | let |
| via | through, with |
| prior to | before |
| in order to | to |
| once | after, when |
| following (adjective) | this, these, the subsequent step |
| please | (do not use) |
| e.g., i.e., etc. | for example, that is, (give the full list) |
| simply, just, easily | (do not use) |
| a lot of | many, much |
| it is recommended | we recommend, do this |

[↑ Back to TOC](#table-of-contents)

## 3. Sentences

1. Write short sentences.
   - Procedural sentence (an instruction): 20 words or less.
   - Descriptive sentence: 25 words or less.
2. Write one topic in each sentence.
3. Use the active voice. Write "The script removes the volume", not "The volume is removed by the script".
4. Use the past participle only as an adjective (for example "the installed unit"), or in descriptive text if the active voice is not possible.
5. Do not use the "-ing" form of a verb, except in a technical name.
6. Use articles ("the", "a", "this") before nouns where possible.
7. Do not make noun clusters of more than three words. Write "the port of the app container", not "app container port mapping value".
8. Use vertical lists for complex text.

[↑ Back to TOC](#table-of-contents)

## 4. Procedures

1. Write one instruction in each sentence. If two actions occur at the same time, you can put them in one sentence.
2. Start each instruction with a verb in the imperative form: "Run", "Open", "Stop", "Make sure".
3. If a condition applies, write the condition first: "If the deploy fails, read the log."
4. Give the result after the step: "Result: the run passes."
5. Number the steps. Do one action in each step.

[↑ Back to TOC](#table-of-contents)

## 5. Safety text

1. Put a warning or caution before the step it applies to.
2. Use **WARNING** for a risk of loss of data, loss of access or damage to a server. Use **CAUTION** for a risk to the work environment.
3. Start with the instruction. Then give the reason. Example: "Do not close the `root` session. It is the only access if SSH stops."

[↑ Back to TOC](#table-of-contents)

## 6. Paragraphs

1. Write one topic in each paragraph.
2. Write no more than six sentences in a paragraph.
3. Use headings to divide the text.

[↑ Back to TOC](#table-of-contents)

## 7. Messages

1. Commit message: start with a verb in the imperative form. 50 characters or less in the first line. Example: "Add the port registry to the guide".
2. PR text: tell what changed and how it was tested.
3. Script output: start with the time (UTC, ISO 8601, `yyyy-MM-dd HH:mm:ss`). Tell the action or the problem, then the next step. Example: `ERROR: oscap is not installed. Run server/scan.sh first.`

[↑ Back to TOC](#table-of-contents)

## 8. Quick test before you commit text

- [ ] Each instruction starts with a verb.
- [ ] No procedural sentence has more than 20 words.
- [ ] No word from the table in section 2.
- [ ] Active voice.
- [ ] Warnings come before the step.
- [ ] Dates and times use ISO 8601 (`yyyy-MM-dd HH:mm:ss`).

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
