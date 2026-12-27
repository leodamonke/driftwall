# Driftwall

Free moving backgrounds for the Mac desktop, lock screen and screensaver. Needs macOS 26 or later.

**Install:** download `Driftwall.dmg` from Releases, open it, and drag Driftwall into Applications.
Driftwall isn't notarized by Apple yet, so the first time you open it macOS will stop it. Go to System Settings › Privacy & Security, scroll down and click **Open Anyway**.

- 49 original backgrounds, calm, lively and AI-themed, sorted into simple categories. Ten come with the app and the others download when you click them. Remove any you don't want with a right-click. All of them loop without a jump. Ridgeline, Tide, Cloudline and Snowfall follow the time of day.
- The window is a piece of clear glass: it shows exactly what your desktop shows behind it, also while you move it.
- Your own videos and pictures: MP4, MOV, PNG, JPEG, HEIC, GIF and more. AVI, MKV and WebM files that macOS can't read are converted if [ffmpeg](https://ffmpeg.org) is installed.
- A weather bubble in °C or °F, and a bubble that shows how much of your Claude and ChatGPT limits you have used. Drag them where you like: they snap into place, or hold Shift to place them freely.

**Privacy:** nothing is collected. Weather sends your city's rough coordinates to MET Norway. Backgrounds are downloaded from this GitHub page. AI usage is read through the official `claude` and `codex` tools on your Mac, so Driftwall never sees your sign-in.

**Remove:** switch off Lock Screen and Screensaver in Driftwall to get your own wallpaper back, then drag the app to the Trash.

## Build

Needs only the Xcode Command Line Tools. Drawing the videos also needs ffmpeg, Node.js and Google Chrome.

    (cd tools/web && npm install && ln -sfn node_modules/three three)
    tools/render-all.sh   # draws the background videos, several hours
    ./build.sh            # makes build/Driftwall.dmg

The finished videos are also in the `backgrounds-1` release. `backgrounds/` holds their small pictures and checksums.

macOS has no public way to add lock screen video. `Extension/` uses Apple's private wallpaper interface, so a macOS update can break it.

Driftwall is not affiliated with Anthropic, OpenAI or Google. Other people's work is credited in `LICENSES.txt`.
