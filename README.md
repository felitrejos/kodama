<p align="center">
  <img src="assets/icon.png" alt="Kodama's app icon: a small wooden spirit with a red rope around it, in a dark forest" width="160">
</p>

<h1 align="center">Kodama</h1>

<p align="center">
  <b>Every speaker, one voice.</b><br>
  Play your Mac through several speakers at once, in sync, and give every app its own volume.
</p>

<p align="center">
  <a href="https://github.com/felitrejos/kodama/releases/latest"><b>Download for macOS</b></a>
</p>

<p align="center">
  <a href="https://github.com/felitrejos/kodama/actions/workflows/ci.yml"><img src="https://github.com/felitrejos/kodama/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black" alt="macOS 26+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/menu-sync-dark.png">
    <img src="assets/screenshots/menu-sync-light.png" alt="Kodama's panel: the MacBook speakers and a Bluetooth speaker awake in a forest clearing, with a volume for each, and Apps below" width="307">
  </picture>
</p>

Kodama lives in your menu bar. Click it, and each of your speakers is a wooden
spirit in a clearing: awake if it's playing, asleep if it isn't.

## Features

- **Wake the speakers you want.** One plays like any Mac output. Wake more and
  they play together, lined up, and the volume keys move them all. Option-click
  a speaker to play only there.
- **Every setup comes back on its own.** Kodama remembers who plays, and how
  loud, for the speakers you have connected. Sit down at your desk, and your
  desk speakers are playing.
- **Make each one yours.** Name a speaker and dress its spirit in Settings: five
  woods, five ropes, and an acorn cap or a little snow to wear.
- **They're alive.** Spirits dance to what Apple Music or Spotify plays, with
  notes in the colors of the album, and drop in from the top of the forest when
  their speaker connects. The forest has morning light, fireflies at night, and
  snow in December.
- **They line up on their own.** Kodama listens to your music with your Mac's
  microphone and lines the speakers up. Click Align to do it right away, with a
  short chirp from each one. The button says In sync once they are.
- **A volume for every app.** Turn an app down, mute it, or send it to other
  speakers, like a call on your AirPods. Hide the ones you never change; they
  wait at the end of the list.
- **A volume for your monitor**, even on HDMI or DisplayPort, where macOS has
  none.
- **Apple Music on your AirPlay speakers.** Turn it on in Settings, and your
  HomePods and TVs stand in the clearing while Music is open. Wake one and Music
  plays there too, kept in step by macOS itself. When several speakers play
  through your Mac, its side can come a little later than the HomePod.
- **Works with the Sound menu.** Pick a speaker there and Kodama plays it alone.
  Add Kodama to the list, and picking it brings back the speakers you last
  played together.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/apps-dark.png">
    <img src="assets/screenshots/apps-light.png" alt="Kodama's Apps page, with a volume for each app" width="307">
  </picture>
</p>

## Install

1. Download `Kodama-<version>.dmg` from the
   [latest release](https://github.com/felitrejos/kodama/releases/latest) and
   drag Kodama into Applications.
2. Open Kodama. The first time, macOS stops it: go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
3. Allow Kodama to record system audio when macOS asks.

Kodama needs macOS 26 or later.

## Questions

**Do I have to align?** No. Once Kodama may use the microphone, it lines new
speakers up while your music plays. Aligning is quicker.

**Why does Kodama record system audio?** To play what your apps play on each
speaker at the right volume and moment, and to find the beat for the spirits to dance
to. Nothing is saved or sent anywhere.

**Why the microphone?** To hear your speakers when you align them, soon after they
start playing together or one cuts out, and now and then after that. While
they stay in step it listens less and less, down to every 20 minutes, and not at
all once speakers that are all wired have been heard in step. To hear one
speaker, it turns the others down for a few seconds. Kodama never keeps what it
hears, and you can turn the listening off in Settings.

**Why isn't it In sync yet?** A Bluetooth speaker drifts for a minute or so after it
starts. The first time, Kodama follows it by ear until it settles. Then it knows how
that speaker settles, and makes up for it from the start. It needs music playing loud
enough for your Mac to hear every speaker. It can't hear headphones, so it doesn't
listen while AirPods or wired headphones play along. If three tries never hear one of
the speakers, it leaves them be until they start again, one cuts out or you click
Align. While one is muted, it doesn't listen either.

**Why do my key clicks or a game sound late?** Speakers playing together wait for the
slowest one. Send that app to your Mac's own speakers under Apps, and it plays there
right away.

**Why do AirPlay speakers only play Apple Music?** Music sends to them itself and lets
Kodama choose which. macOS gives other apps no way to do that, so they use their own
AirPlay button. Kodama asks for permission to control Music the first time it looks
for them. While Music plays over AirPlay, its volume under Apps doesn't apply; use the
volume beside each speaker.

**Why does Kodama want to control Music or Spotify?** To see which song plays and the
colors of its cover, for the spirits to dance to. It asks only while the panel is open.
Spotify's covers come from Spotify's own servers.

**Does it add delay?** Speakers playing together wait for the slowest one,
usually a Bluetooth speaker at about a quarter of a second. That's fine for
music, but video can look slightly out of sync while a Bluetooth speaker plays
with the others.

**What happens when I quit Kodama?** Your Mac's audio goes back to normal. If it
was playing to Kodama, it moves to one of your speakers.

**Why does adding Kodama to the Sound menu ask for my password?** It installs a
small audio driver in a system folder. Add or remove it from the Settings; Kodama
restarts afterwards.

## The name

木霊 (*kodama*) are the spirits said to live in old trees, and the word for an
echo, which was thought to be them answering. Speakers out of step are an echo.
Kodama makes them one voice. It used to be called Kodo.

## Contributing

Bug reports and pull requests against `dev` are welcome. What's planned is in the
[roadmap](ROADMAP.md).

## License

[MIT](LICENSE)
