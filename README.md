# Jarvis

A personal voice assistant for Mac. Say **"Jarvis, open Safari"** and it does it. It can see your screen, use your apps, and work in Finder, the web, mail and calendar the way you would, with clicks and typing.

Coded by Chris Esquivel. Built on [Freefall](https://github.com/walidboulanouar/freefall) (MIT, see `LICENSE`).

## Install
1. Download `Jarvis.dmg` from Releases and drag Jarvis to Applications (macOS 14+, Apple silicon).
2. Open it. macOS blocks it the first time: System Settings > Privacy & Security > **Open Anyway**.
3. Follow the setup: pick a model, paste your API key (it is saved in your Mac's Keychain), and allow Screen Recording, Accessibility, Microphone and Speech Recognition.

## Use
- "Jarvis" + what you want in one breath, or "Jarvis", wait for "Yes, sir", then ask. "Hey Jarvis" works too, and Settings > Voice can require it.
- No AI credits needed: open apps and websites, search popular sites, check the weather, and in a browser "close the Walmart tab", "switch to the Reddit tab", "next tab", "reopen the last tab", "scroll down", "go back", "refresh" and "zoom in".
- "Jarvis, stop", or Esc twice, stops everything.
- Click the menu-bar icon to type. Right-click it to turn listening off.
- Language: Settings > Voice. It listens in one language at a time.

## Privacy
Your Mac does the listening for "Jarvis" itself; that sound is not saved or sent. While Jarvis is connected, your screen, the text of the app in use and the words of your request go to the AI company you picked. It asks before sending, deleting, paying or entering a password.

Jarvis keeps a small text log of what it heard and opened, on your Mac only: `~/Library/Logs/Freefall/jarvis.log` (the last 300 lines).
