# CLAUDE.md

## Token rules
- Missing goal, file, error or done condition: ask once, max 3 questions, before starting
- Reuse first: this repo > my other repos > online. Max 3 searches; skip for edits under ~20 lines
- From scratch only if nothing fits; say why in one line
- Multi-file work: plan of 5 lines or fewer, then wait for OK
- Search within files; read only needed ranges
- Output diffs/edits only; no full-file reprints, no recap
- Run only tests covering the change
- Stop after 2 failed fixes; report findings
- No subagents unless asked

## Before and after
- Every change you can see gets the same view (or the same moves, as a clip) before and after, in `progress/` and in the pull request
- Other scenes and camera options: top of `demo/main.gd`
- Only real captures: never edit, redo or restage an old one. If nothing can be captured, say so in the pull request

```bash
tools/progress.sh origin/main tavern 'godot --headless --import . >/dev/null 2>&1; xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --rendering-method gl_compatibility --audio-driver Dummy -- "--capture=$OUT" --scene=tavern'
```
