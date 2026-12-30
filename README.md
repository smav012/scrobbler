# Scrobbler

A Mac menu bar app that sends what you play on Apple Music to Last.fm, from your Mac and your phone.

![The Scrobbler window in dark and light](window.jpg)

A song counts after 40% of it, or 4 minutes. The window shows what was sent, what you skipped, and what it wasn't sure about.

**Needs** a Mac with Apple silicon and macOS 15 or newer. This is an early test version.

**Download** the `.dmg` from [Releases](../../releases), drag Scrobbler into Applications and open it. The first time, your Mac will say it can't check the app: go to System Settings > Privacy & Security and click Open Anyway.

**Or build it** with Xcode's command line tools and [Node](https://nodejs.org) 24 or newer. This puts it in your Applications folder:

```bash
mac/build.sh
```

**Sign in** from Settings. Last.fm needs your own free API key, and the app shows you where to get one. Apple Music is only needed for songs played on your phone. It isn't officially supported by Apple and could stop working. Sign-ins are saved only on your Mac.

**Good to know:** songs played on your phone while your Mac is off or asleep are listed under "Not sure" and aren't sent.

MIT license. Made by [Seena](https://www.seena.design). Not affiliated with Apple or Last.fm.
