# Barista visual novel with a rhythm game (Godot 4.8)

Customers talk, order, and you brew their coffee in a four-button rhythm game. Press F5 to play the first customer, a tired reaper.

- **Dialogue:** `story/01_reaper.txt`
- **Rhythm chart:** `songs/tired_reaper.gd`
- **Placeholder art and music:** `assets/`

## Download and play

**[Download for Windows](https://github.com/YoussofAmer/Heaven-for-rent-demo./releases/latest/download/Heaven_for_rent_windows.zip)** (64-bit). Unzip it and open `Heaven_for_rent.exe`. You do not need Godot. If Windows warns about an unknown publisher, choose **More info > Run anyway**.

## Controls

| Action | Input |
| --- | --- |
| Advance | Click, Space, Enter, gamepad A |
| Skip (hold) | Ctrl, right shoulder |
| Hide the text box | Right click, H, gamepad Y |
| History | Mouse wheel up, L, left shoulder |
| Save menu, close a menu | Esc, gamepad B |
| Rhythm buttons 1 to 4 | D F J K, or Left Down Up Right. Gamepad: D-pad left, D-pad down, X, B |
| Take a breath | Space, left shoulder |

## Writing a story

Every `.txt` file in `story/` is loaded, and a new game begins at the label `start`. Labels are shared, so files can jump to each other.

| Syntax | What it does |
| --- | --- |
| `# note` | Comment |
| `=== name` | Label to jump to |
| `The rain stops.` | Narration |
| `reaper: Hello!` | Dialogue |
| `reaper [happy]: Hello!` | Dialogue with a new expression |
| `reaper (Customer) [sad]: Hello!` | Dialogue under another name, for a character whose identity is still hidden. The expression is optional |
| `> Note: like this` | Narration that would otherwise look like dialogue |
| `* Go home -> home` | Choice. Consecutive `*` lines form one menu |
| `* Go home {if trust >= 2} -> home` | Choice shown only when the condition is true |
| `@bg cafe 1.0` | Change background, with optional fade seconds. `@bg black` clears it |
| `@show reaper happy left` | Show or move a character. Positions: `far_left`, `left`, `center`, `right`, `far_right` |
| `@hide reaper` | Remove a character |
| `@music calm`, `@music stop` | Crossfade or stop the music |
| `@sfx chime` | Play a sound |
| `@wait 1.5` | Pause for some seconds |
| `@order tired_reaper` | Play the rhythm game with `songs/tired_reaper.gd`. Sets `order_success` (true or false) and `order_accuracy` (0 to 100) |
| `@shake` | Shake the screen |
| `@var trust = 0` | Declare a variable and its starting value |
| `@set trust += 1` | Change a variable (`=`, `+=`, `-=`) |
| `@if trust >= 2 -> label` | Jump when the condition is true |
| `@jump label` | Jump |
| `@end` | Return to the title screen |

Put asterisks around a word or sentence to show it in red: `reaper: Bring me the *old key*.` The asterisks must touch the text. This works in narration, dialogue and choices (`* Take the *key* -> take_key`). The colour is `HIGHLIGHT_COLOR` in `scripts/story_script.gd`.

Text can use BBCode (`[i]`, `[b]`, `[color=red]`) and show variables with `{trust}`.

## The rhythm game

### Charts

A chart has two tracks, each with its own map. Each note is `[beat, button]`, `[beat, button, ACCENT]` or `[beat, button, HOLD, beats to hold]`:

    const FAST_MUSIC := "res://assets/music/tired_reaper.ogg"
    const FAST_BPM := 172.3077
    const FAST_OFFSET := 0.02
    const SLOW_MUSIC := "res://assets/music/calm.ogg"
    const SLOW_BPM := 86.15385
    const SLOW_OFFSET := 2.8

    const FAST_MAP := [
        [4, 1, ACCENT], [5, 3], [6, 2],          # quarter notes
        [68, 1], [68.25, 3], [68.5, 2],          # straight 16th notes
        [72, 4], [72.333, 3], [72.5, 2],         # swung 16th notes
        [76, 4, HOLD, 3], [77, 1],               # hold button 4 for 3 beats, and tap 1 meanwhile
    ]
    const SLOW_MAP := [
        [2, 1, ACCENT], [3, 3], [4, 2],
    ]

Beats become seconds with `OFFSET + beat * 60 / BPM`, counted from the start of that map's own track. The two tracks can differ in length and tempo, but the slow one must last at least 15 seconds.

### Using your own track

1. Put both tracks in `assets/music/`, with looping turned off in its import settings.
2. Copy `songs/tired_reaper.gd`, then set the music, BPM and offset (seconds of audio before the first beat) of each track.
3. Rewrite both maps, and start it from the story with `@order <file name>`.

### Rules

- A `HOLD` note has a trail. Press it on the beat and keep the button down until the trail runs out. The press and the hold are worth one point each. Letting go more than 0.15 seconds early loses the hold and the combo; letting go late is fine. A breath cuts holds short so they never cross into the other track.
- `take_a_breath()` swaps to the slow track and map for about 15 seconds, then returns to the fast ones. The slow track starts on the first beat after the notes already on screen have been played, 1 to 2 seconds after the button press, and the fast one returns on a beat too. The two tracks fade into each other: from the button press to that first beat, and over the last 1.2 seconds of the breath. For the first fade to start right away, give the slow track about 2 seconds of music before beat 0 and set `SLOW_OFFSET` to match. The fast track keeps running silently, so a breath skips that part of it and never makes the level longer: it always ends with the fast track. Each breath continues the slow track where the last one stopped, and restarts it when less than 15 seconds are left. Calling it during a breath, or just before the song ends, does nothing.
- The order succeeds at 60% accuracy. Change **Success Accuracy** and **Approach Time** on the `RhythmManager` node in `scenes/rhythm_game.tscn`; the timing windows are constants in its script.

## Adding content

Assets are found by file name, with no registration needed.

- **Background:** `assets/backgrounds/<name>.png` (or webp, jpg, svg), 1920x1080. For an animated one, save an `AnimatedTexture` as `<name>.tres` (see `cafe.tres`); Godot cannot import GIFs
- **Music and sounds:** `assets/music/<name>.ogg`, `assets/sfx/<name>.wav` (or ogg, mp3, wav)
- **Character:** duplicate `characters/reaper.tres` as `characters/<id>.tres`, set the name and colour, then add portraits as `assets/characters/<id>/<expression>.png`. `@show` uses `neutral` when no expression is given.
- **Look of the UI:** `theme/vn_theme.tres`
- **Title:** the project name in Project Settings

## Testing

Story mistakes, such as a missing label or image, appear as errors in the Debugger with the file and line. To check everything at once, open `tests/test_story.tscn` and press F6, or run:

    godot --headless --path . res://tests/test_story.tscn

`tests/test_rhythm.tscn` checks the timing, the breath and the result. It takes about 30 seconds.

## Frame rate

V-Sync is off by default, and the frame rate is capped at 240 (**Application > Run > Max FPS** in Project Settings). Players can turn V-Sync on in the settings menu to remove tearing, which limits the game to their screen's refresh rate or lower. The default is `vsync` in `autoload/game_state.gd`; keep **Display > Window > V-Sync Mode** in Project Settings the same.

## Exporting

Godot does not export `.txt` files by default. The included Windows preset already adds them. For any other platform, put `story/*.txt` in the preset's **Resources > Filters to export non-resource files**.
