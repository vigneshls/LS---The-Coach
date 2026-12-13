# LS the coach

A cricket coaching game for Android, built with Flutter. You coach a men's national side:
pick the XI and batting order, then make the calls each over (bowler and field when bowling,
how hard to bat when batting) while a ball-by-ball engine plays the match.

What's in it:
- T20I, ODI and Test matches (5 days, follow-on, declarations, rain).
- Series of 1 to 5 matches, and five tournaments with original names and your choice of opponents.
- Auto-save after every over, Continue on the home screen, and 3 named save slots.
- A TV view from behind the bowler (the camera follows big hits) and a top view, switchable during play.
- On-screen fours, sixes, wickets, bowler changes and field changes.
- Full DRS: umpires can be wrong, you choose Review or Accept, 2 unsuccessful reviews per innings (3 in Tests), umpire's call keeps the review.
- One thin control bar: your call, PLAY OVER, and a menu for sim, scorecard, log, declare and save.

Layout:
- `packages/cricket_engine`: the pure Dart match engine and its data (player pack, base rates, calibration).
- `lib/`: the app (screens, ground view painters, logo, sounds, saves).

Run: `flutter pub get`, `flutter test`, then `flutter run` on an Android device or emulator.
Build: `flutter build apk --release`.

Player data: derived from Cricsheet (https://cricsheet.org), licensed under the Open Data
Commons Attribution License (ODC-By 1.0). Afghanistan players are invented. Tournament names
and all art, including the logo, are original.
