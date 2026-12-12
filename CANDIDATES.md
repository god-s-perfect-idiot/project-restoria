# Conversion candidates

Ten small, permissively licensed Android apps to convert, in the order to try them. Each is already cloned to `sources/<slug>/` at the commit below (`sources/` is git-ignored).

Converted output goes **outside this repo**, one git repository per app:

```text
projects/restoria/                      this repo (toolchain, bridge, rules)
projects/restoria-conversions/<slug>/   output of New-Conversion.ps1, `git init` already run
```

Set `RESTORIA_CONVERSIONS` to move the parent folder. Nothing in `restoria-conversions/` is ever committed here.

These are scouting notes, not recon. The verdicts are expectations. Each app still needs its own `recon.json` and `Test-Recon.ps1` / `Test-License.ps1` run before scaffolding. Licenses were read from the license file in each clone; the two API endpoints were fetched live on 2026-12-12 (HTTP 200).

## The list

| # | slug | Upstream | Lang | Commit | License | Bridge needs | Expected verdict |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `kanye-quotes` | [NandanSatheesh/Random-Kanye-Quotes](https://github.com/NandanSatheesh/Random-Kanye-Quotes) | Java | `d03b4d3` | MIT | `Http` (https) | `port-xap` |
| 2 | `dice-roller` | [AstroAnasTariq/diceRoller](https://github.com/AstroAnasTariq/diceRoller) | Kotlin | `4e13d82` | MIT | none | `port-xap` |
| 3 | `bmi-calculator` | [NINadjem/BMI-Calculator](https://github.com/NINadjem/BMI-Calculator) | Kotlin | `32621dc` | MIT | none | `port-xap` |
| 4 | `tic-tac-toe-game` | [nisaefendioglu/Tic-Tac-Toe-Game](https://github.com/nisaefendioglu/Tic-Tac-Toe-Game) | Java | `9a82032` | MIT | none | `port-xap` |
| 5 | `ph2note` | [pH-7/Android-pH2Note-App](https://github.com/pH-7/Android-pH2Note-App) | Java | `3c94a58` | Apache-2.0 | `LocalStore` (replaces SQLite) | `port-xap` |
| 6 | `calculator-app` | [anubhavshrimal/CalculatorApp](https://github.com/anubhavshrimal/CalculatorApp) | Java | `b36c1cc` | MIT | `LocalStore` (replaces SQLite history) | `port-xap` |
| 7 | `mynotes` | [akshatbhuhagal/MyNotes](https://github.com/akshatbhuhagal/MyNotes) | Kotlin | `4f14f6d` | MIT | `LocalStore` (replaces Room) | `port-xap` |
| 8 | `stopwatch` | [macdipu/Stopwatch-Android-Java-Application](https://github.com/macdipu/Stopwatch-Android-Java-Application) | Java | `e2345eb` | MIT | none (timer in XAML) | `port-xap`, services and sound in `notNow` |
| 9 | `minimal-todo` | [avjinder/Minimal-Todo](https://github.com/avjinder/Minimal-Todo) | Java | `83bf4c6` | MIT | `LocalStore` (replaces JSON file and prefs) | `port-xap`, reminders in `notNow` |
| 10 | `pseudodata` | [shahrukhamd/PseudoData](https://github.com/shahrukhamd/PseudoData) | Java | `5539217` | MIT | `Http` (https), list and detail | `port-xap` (roadmap phase 5 shape) |

## What each app is and what to port

| slug | Screens in the source | `portNow` (suggested) | `notNow` (suggested) |
| --- | --- | --- | --- |
| `kanye-quotes` | `LandingActivity`, one `GET https://api.kanye.rest` via Retrofit | Landing screen, fetch a quote, show it, show the error text when the request fails | Share, animations |
| `dice-roller` | `MainActivity` (30 lines) | Roll button, show the result | none |
| `bmi-calculator` | `MainActivity`, `ResultActivity` | Height and weight input, result page with category | none |
| `tic-tac-toe-game` | `MainActivity`, 3x3 grid (228 lines) | Grid, turns, win and draw detection, restart | none |
| `ph2note` | `MainActivity`, SQLite notes (`DBOpenHelper`) | List, add, delete notes | Anything SQLite-specific beyond list and delete |
| `calculator-app` | `MainActivity`, SQLite history (`DBHelper`), 18 layouts | Keypad, arithmetic, history list | Layout variants for other screen sizes |
| `mynotes` | Home list, create note, bottom sheet (Room, Hilt) | Notes list, create, edit, delete | Splash, color picker, image attachments if present |
| `stopwatch` | `MainActivity`, `StopwatchService`, `CountdownService` | Stopwatch start, stop, reset, lap if present | Foreground services, wake lock, sound |
| `minimal-todo` | Main list, add, reminder, settings, about | List, add, edit, delete, persist | Alarm reminders, notifications, sound, theme settings |
| `pseudodata` | Posts, Photos, Todos tabs over `jsonplaceholder.typicode.com` (Retrofit, Dagger) | Posts list, detail, Todos list | Photos grid if image loading needs more than `Http` |

## Order and why

- **Start with `kanye-quotes`.** Roadmap phase 1 needs one app on `Http`, and phase 2 needs an https URL from that app. This app is one call to one https endpoint, so it feeds both.
- **`dice-roller`, `bmi-calculator`, `tic-tac-toe-game`** need no bridge calls. They prove the scaffold, build, install, and coverage loop on the phone at low risk.
- **`ph2note`, `calculator-app`, `mynotes`, `minimal-todo`** each replace an Android database or file with `LocalStore`. Do `ph2note` first because it has 138 lines of Java.
- **`stopwatch`** is the first app where `notNow` is large (services, wake lock, `MediaPlayer`). Port only the on-screen timer.
- **`pseudodata`** is the closest match to roadmap phase 5 (list, detail, HTTP). Convert it only after phases 1-2 pass.

## Checked and set aside

| Upstream | License | Why not now |
| --- | --- | --- |
| [dawidd6/AndTTT](https://github.com/dawidd6/AndTTT) | MIT | 115 source files, 23k lines. Not simple. |
| [willliam99/UnitConverter](https://github.com/willliam99/UnitConverter) | MIT | 32k lines in 32 source files. Not simple. |
| [tpcstld/2048](https://github.com/tpcstld/2048) | MIT | Custom-drawn canvas game, no layouts. Needs a renderer the bridge lacks. |
| [JoshLudahl/tipuous](https://github.com/JoshLudahl/tipuous) | MIT | Jetpack Compose, camera permission. |
| [powercomp750/Simple-Counter](https://github.com/powercomp750/Simple-Counter) | MIT | Jetpack Compose, vibration. Good later, once a vibration gap is a coverage row. |
| [IDouble/BMI-Calculator-Android-Java-App](https://github.com/IDouble/BMI-Calculator-Android-Java-App) | MIT | Duplicate of `bmi-calculator`; 5.6 MB of assets. |

## Start one

```powershell
cd C:\Users\samar\projects\restoria
git -C sources\kanye-quotes rev-parse HEAD   # full commit for recon.json
# write recon.json, then:
.\tools\Test-Recon.ps1 -Path recon.json
.\tools\New-Conversion.ps1 -ReconPath recon.json   # -> ..\restoria-conversions\kanye-quotes
```
