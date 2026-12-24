# Typesong on the Mac App Store: listing text

Ready to paste into App Store Connect. Nothing here has been submitted.

| Field | Value |
|---|---|
| Name | Typesong |
| Subtitle | Turn your typing into music |
| Bundle ID | com.miguelmendoza.typesong |
| Version | 1.0 |
| Primary category | Music |
| Price | Free, no in-app purchases |
| Copyright | 2026 Streetside Films LLC |
| Privacy policy URL | https://roybogs.github.io/typesong/privacy.html (not published yet) |
| Support URL | https://roybogs.github.io/typesong/support.html (not published yet) |
| Encryption | None; the app already declares it (`ITSAppUsesNonExemptEncryption` is false) |
| Sign-in needed for review | No |

## Keywords

```
keyboard,sound,lofi,ambient,piano,rain,white noise,focus,kalimba,guitar,jazz,choir,writing,menu bar
```

## Description

```
Typesong turns your typing into music. Every letter plays a note that fits the chord underneath, the space bar keeps the beat, and the faster you type, the fuller it gets. Stop typing and it settles.

It lives in your menu bar and plays along in any app: email, notes, code, your novel.

SEVEN STYLES
• Lofi: electric piano, soft drums and vinyl crackle
• Late night: a small jazz trio with vibraphone
• Ambient: bells, glass or hum over slow pads
• Ethereal: a choir in a cathedral
• Rainfall: soft piano with rain outside
• Noise: white, pink, brown or deep brown
• Instruments: piano, guitar, kalimba or synth

YOUR TYPING STAYS YOURS
Typesong hears only which key you press and when, so it can pick a note. Nothing you type is saved or sent. macOS hides password fields from it. There is no account, no ads and no tracking.

To play in other apps, Typesong needs the Input Monitoring permission. macOS asks the first time you open it. Mute it from anywhere with Control-Option-Command-M.
```

## Review notes

```
Typesong is a menu bar app that plays a musical note for each key the user presses, in any app. No account or sign-in is needed.

WHY IT USES INPUT MONITORING
Playing along while the user types in other apps is the whole purpose of the app. It uses a listen-only keyboard event tap (CGEventTap with the listenOnly option), which macOS allows only after the user turns on Input Monitoring. It does not use Accessibility and cannot change or block keys.
• It hears only which key was pressed and when. The key picks a note and is then dropped.
• It never puts keys together into text, and never saves, logs or sends them.
• macOS hides keys typed in password fields from the app.
• Command and Control shortcuts are ignored, except the app's own mute shortcut, Control-Option-Command-M.
• Before macOS asks for the permission, the app explains what it is for.

HOW TO TEST
1. Open Typesong. Its window opens with a short explanation. Click Continue, and macOS asks for Input Monitoring.
2. Before allowing anything, you can click "Play the demo" in the window to hear the app. The demo needs no permission.
3. Turn on Typesong in System Settings > Privacy & Security > Input Monitoring. If macOS offers "Quit & Reopen", choose it.
4. Type in any app, such as TextEdit. Each key plays a note.
5. Pick another style in the window, or from the music note in the menu bar. Closing the window keeps the music playing from the menu bar. Quit from the same menu.
Please make sure the Mac's sound is on.

NETWORK
The app makes no network requests. Its window is a local web page inside the app, and the outgoing network entitlement is there only because WKWebView needs it. Fonts are bundled.

A small log inside the app's own container records sound engine health (timer rate, audio state, note counts). It never holds keys or text and never leaves the Mac.
```

## Age rating: 4+

Answer None or No to every question. No web access, chat, user content, ads, gambling, medical content or purchases.

## App Privacy: Data Not Collected

Apple counts data as collected when it is sent off the device and kept. Typesong sends nothing: no account, analytics, crash reporter,
ads or web requests. Keys become notes in memory and are dropped. Settings and the health log stay in the app's container.
The bundled `PrivacyInfo.xcprivacy` says the same: no tracking, no collected data, UserDefaults only for the app's own settings.

## Publishing the two pages (needs a yes)

`site/privacy.html` and `site/support.html` are not part of the site build yet, so merging this branch does not publish them.
To publish: add both to the `cp` line in `site/build.sh` and push `main`. Both URLs must work before submitting.

## Pictures

2880 x 1800, in ~/Documents/Notes/store-pictures/typesong/.
