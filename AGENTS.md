This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).

### mandatory language and dependencies
No Python anywhere in this project.
Choose tools in this order:
1. Blood packages, Blood tools, and custom Blood code.
2. Small C or C++ helpers that this project can build, with no extra runtime, on Windows, Linux, and Mac.
3. Compiled binary tools only when they support Windows, Linux, and Mac.
Do not add, keep, or call Python, Vim, Pillow, `textutil`, or any helper that needs an external runtime.

### UI TESTING
for UI testing I will test manually, you please ask me once done with the testing steps 

### feature files
keep updating newer features into the matching list:
- basic terminal features: `docs/features-basic.md`
- advanced Next features: `docs/features-advanced.md`
`docs/features.md` is the index for those two files. Number new items in the list you update.

### shortcuts
Before adding or changing a keyboard shortcut or mouse action, check `docs/shortcuts.md` for clashes in that view and in the window-wide shortcuts. Update `docs/shortcuts.md` in the same change, including which view the shortcut is active in.
### thinking 
do not always agree to me what i am asking for, you can sometimes when it is logical but suggest me options and recommendations 
