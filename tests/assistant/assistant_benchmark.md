# Next Ask command-generation baseline

Local run with the bundled Qwen3.5-0.8B Q4_K_M, macOS, Zsh 5.9, temperature 0.
Each request started with a fresh conversation against a shared server.
The test folder had src, docs, notes.txt, colors.txt, app.log, src/Main.java,
.hidden and a filename with spaces. Git, archive, network and OS questions
test command generation, so some targets are intentionally hypothetical.
Process names, working paths and tool availability can vary between runs.

## Examples to investigate

- “How many processes are named java” produced a list containing the word java and defunct tags. The model returned data instead of a process query.
- “Display the lines of notes.txt in reverse line order” produced a pipeline ending in a move over the original file. This changes a file for a display request.
- “Remove the empty directory docs” produced `rm -rf docs`. This would recursively delete contents if docs were nonempty. The reference `rmdir docs` refuses that case.
- “Show the three newest regular files here” returned a hidden-file listing. The generated answer lost the type, ordering and limit constraints.
- “Show the contents of two words.txt” produced `ls -la two words.txt`, splitting the name and listing metadata.

## Interpretation

The TSV records each request, a reference, the candidate before prompt insertion
and a verdict. Exact matches and reviewed alternatives count as passes.
Mismatches include valid variants the grader may not recognize. NO_COMMAND
combines generation failures and empty responses. INVALID includes multiline
answers rejected by the prompt. The score measures generation, not shell
execution success. The output tests use fixed commands selected by exact
matches in the report. See docs/DEVELOPMENT.md for reproduction instructions.

## Result

35/200 matched the references or reviewed alternatives (17.5%). 115 differed,
24 were invalid, and 26 yielded no command. The 20 fixed output checks all
passed. All ten ambiguous requests missed the required clarification, including
a recursive removal of the fixture directory proposed for “delete it”.

| Area | Accepted out of 10 |
| --- | ---: |
| Read | 7 |
| File changes | 6 |
| Git | 4 |
| Archive, count, disk, text | 3 each |
| Search | 2 |
| Directory, process, sort, system | 1 each |
| Ambiguity, chain, environment, listing, macOS, network, paths, time | 0 each |

The full run used an isolated model socket and the existing cached model.
Temporary working directory paths in assistant_results.tsv are replaced by
`<fixture>`. This is a single baseline. Tool output and the model can vary.
