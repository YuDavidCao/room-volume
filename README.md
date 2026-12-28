# Room Volume

An iPhone app that keeps adjusting the system volume to match how noisy the room is, while you use other apps.

**[Download it free on the App Store](https://apps.apple.com/us/app/room-volume-auto-control/id6852318095)** (iPhone, iOS 17 or later)

![Five screens of Room Volume: volume up in a loud room, volume down in a quiet room, the Lock Screen status with a pause button, setting what counts as quiet and loud, and a separate volume range for headphones](docs/screenshots.png)

## Run it

The Xcode project is generated, so it is not in git.

```bash
brew install xcodegen
xcodegen generate
open RoomVolume.xcodeproj
```

Use a real iPhone: the simulator has no system volume.

## How it works

- `NoiseMonitor` measures the mic about ten times a second. Audio is never stored.
- Echo-cancelled input (iOS 18.2, iPhones from 2024 on) removes the phone's own speaker from the mic. Without it the app holds the volume while something is playing, or it would react to its own music and keep getting louder.
- `VolumeTuner` turns noise into a volume. It is pure logic, so this is where most tests are.
- `LiveStatus` and `Widget` show the Lock Screen and Dynamic Island status, with a Pause button.
- `SystemVolume` moves the slider inside Apple's `MPVolumeView`. There is no public API for this, so an iOS update could break it.

## Website

`site/` is the help and privacy page at https://room-volume.vercel.app. The App Store listing and the app link to it. Publish changes with `vercel deploy --prod` from that folder.

## Tests

```bash
xcodebuild test -project RoomVolume.xcodeproj -scheme RoomVolume -destination 'platform=iOS Simulator,name=iPhone 17'
```

On a real iPhone the tests change the system volume for a few seconds. The own-speaker test plays sound, so it only runs with `TEST_RUNNER_PLAY_SOUND=1`.

## License

The code is under the [MIT License](LICENSE). The Room Volume name, icon and App Store images are not included.
