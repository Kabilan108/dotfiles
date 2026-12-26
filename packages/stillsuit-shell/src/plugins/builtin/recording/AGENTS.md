# Recording plugin notes

- Keep the cube in `_levelFromPeak` in `Service.qml`. Quickshell's PwNodePeakMonitor reports the cube root of the sample peak, so the value is cubed before the dB conversion. Drop the cube if Quickshell changes the monitor to report the raw peak.
- Test panel behaviour in `src/tests/capture-panel`, which runs the real `CaptureService` against a scripted socket and checks the commands sent. `src/tests/recording-meetings` covers meetings and the bar widget with a stub.
- Never carry `all` key display over to the next recording (`rememberedKeys` in `Recording.js`). It puts typed passwords in the video, so it is a choice for one recording.
- Keep the recording dot in `RecordingWidget.qml` a fixed-size circle that scales about its centre. Resizing a small circle snaps its position to whole pixels, so it would not grow evenly on every side.
