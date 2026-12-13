# cricket_engine

Ball-by-ball match engine for the cricket coach game, in pure Dart (no Flutter).
It is a port of the Python reference engine in `engine_py/`, which is where the
numbers are calibrated against real matches.

- `assets/player_pack.json`: player numbers and ratings, built from Cricsheet
  (cricsheet.org) data, Open Data Commons Attribution License 1.0. Afghanistan
  players are invented and marked `fictional`.
- `assets/base_rates.json`: real ball outcome rates by phase and game state.
- `assets/calibration.json`: engine scales and game-state multipliers.

Run the tests: `dart test`. Compare scoring with real matches:
`dart run bin/simulate.dart T20I 2000`.
